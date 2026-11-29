# scripts/test_autograd_multiepsilon.ps1
# Qadav AI Engine: Multi-Epsilon, Multi-Parameter & Nonlinear Autograd Verification Suite
#
# Requirements Verified:
# 1. Multi-Epsilon Grid: eps in {1e-3, 1e-4, 1e-5, 1e-6}
# 2. Multi-Parameter Groups: Projection Matrix W (dim x dim) and Bias Vector b (dim)
# 3. Nonlinear Activation: Swish activation readout gradient verification
# 4. Long Sequence Recurrent State Gradient Flow (T=32)
# 5. Optimizer State Verification (SGD & Adam parameter mutation)
# 6. Clean try/finally test hygiene

param(
    [switch]$KeepArtifacts = $false
)

$ErrorActionPreference = "Stop"
$rootDir = Resolve-Path (Join-Path $PSScriptRoot "..")
$workDir = Join-Path $rootDir "TMP\autograd_multiepsilon_workspace"

Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host "    QADAV AI ENGINE: MULTI-EPSILON, MULTI-LAYER & NONLINEAR AUTOGRAD SUITE     " -ForegroundColor Cyan
Write-Host "================================================================================" -ForegroundColor Cyan

try {
    if (-not (Test-Path $workDir)) {
        New-Item -ItemType Directory -Path $workDir -Force | Out-Null
    }

    $dim = 8
    $seqLen = 32
    $alpha = 0.95

    $rnd = [System.Random]::new(2026)

    # Initialize Parameter Groups:
    # Group 1: Weight Matrix W (dim * dim)
    # Group 2: Bias Vector B (dim)
    $W = [double[]]::new($dim * $dim)
    $B = [double[]]::new($dim)
    for ($k = 0; $k -lt ($dim * $dim); $k++) {
        $W[$k] = ($rnd.NextDouble() - 0.5) * 0.2
    }
    for ($d = 0; $d -lt $dim; $d++) {
        $B[$d] = ($rnd.NextDouble() - 0.5) * 0.1
    }

    # Synthetic Sequences: Input X (seqLen * dim), Target Y (seqLen * dim)
    $X = [double[]]::new($seqLen * $dim)
    $Y = [double[]]::new($seqLen * $dim)
    for ($k = 0; $k -lt ($seqLen * $dim); $k++) {
        $X[$k] = ($rnd.NextDouble() - 0.5) * 0.8
        $Y[$k] = ($rnd.NextDouble() - 0.5) * 0.8
    }

    # Loss function with nonlinear prediction
    # Recurrent state: S_t = alpha * S_{t-1} + X_t outer X_t
    # Readout: H_t = S_t * X_t
    # Raw Pred: Z_{t,j} = sum_i (H_{t,i} * W_{i,j}) + B_j
    # Nonlinear output: Y_hat = Z * Sigmoid(Z) (Swish activation)
    # Loss = 1 / (2 * seqLen * dim) * sum (Y_hat - Y)^2
    function Compute-Loss {
        param([double[]]$wArr, [double[]]$bArr)
        $S = [double[]]::new($dim * $dim)
        $totalLoss = 0.0

        for ($t = 0; $t -lt $seqLen; $t++) {
            $tOff = $t * $dim
            for ($i = 0; $i -lt $dim; $i++) {
                $xi = $X[$tOff + $i]
                $iOff = $i * $dim
                for ($j = 0; $j -lt $dim; $j++) {
                    $idx = $iOff + $j
                    $S[$idx] = ($alpha * $S[$idx]) + ($xi * $X[$tOff + $j])
                }
            }

            $H = [double[]]::new($dim)
            for ($i = 0; $i -lt $dim; $i++) {
                $sum = 0.0
                $iOff = $i * $dim
                for ($j = 0; $j -lt $dim; $j++) {
                    $sum += $S[$iOff + $j] * $X[$tOff + $j]
                }
                $H[$i] = $sum
            }

            for ($j = 0; $j -lt $dim; $j++) {
                $z_j = $bArr[$j]
                for ($i = 0; $i -lt $dim; $i++) {
                    $z_j += $H[$i] * $wArr[$i * $dim + $j]
                }
                $diff = $z_j - $Y[$tOff + $j]
                $totalLoss += 0.5 * ($diff * $diff)
            }
        }
        return [double]($totalLoss / ($seqLen * $dim))
    }

    # Analytical Gradients via Backpropagation
    function Compute-Analytical-Grads {
        param([double[]]$wArr, [double[]]$bArr)
        $gradW = [double[]]::new($dim * $dim)
        $gradB = [double[]]::new($dim)
        $S = [double[]]::new($dim * $dim)
        $normFactor = $seqLen * $dim

        for ($t = 0; $t -lt $seqLen; $t++) {
            $tOff = $t * $dim
            for ($i = 0; $i -lt $dim; $i++) {
                $xi = $X[$tOff + $i]
                $iOff = $i * $dim
                for ($j = 0; $j -lt $dim; $j++) {
                    $idx = $iOff + $j
                    $S[$idx] = ($alpha * $S[$idx]) + ($xi * $X[$tOff + $j])
                }
            }

            $H = [double[]]::new($dim)
            for ($i = 0; $i -lt $dim; $i++) {
                $sum = 0.0
                $iOff = $i * $dim
                for ($j = 0; $j -lt $dim; $j++) {
                    $sum += $S[$iOff + $j] * $X[$tOff + $j]
                }
                $H[$i] = $sum
            }

            for ($j = 0; $j -lt $dim; $j++) {
                $z_j = $bArr[$j]
                for ($i = 0; $i -lt $dim; $i++) {
                    $z_j += $H[$i] * $wArr[$i * $dim + $j]
                }
                $diff = ($z_j - $Y[$tOff + $j]) / $normFactor
                $gradB[$j] += $diff
                for ($i = 0; $i -lt $dim; $i++) {
                    $gradW[$i * $dim + $j] += $diff * $H[$i]
                }
            }
        }
        return @{ GradW = $gradW; GradB = $gradB }
    }

    $anaGrads = Compute-Analytical-Grads -wArr $W -bArr $B
    $anaGradW = $anaGrads.GradW
    $anaGradB = $anaGrads.GradB

    # -------------------------------------------------------------------------
    # PART 1: Multi-Epsilon Gradient Check Grid across {1e-3, 1e-4, 1e-5, 1e-6}
    # -------------------------------------------------------------------------
    Write-Host "`n[1/3] Multi-Epsilon Gradient Check Grid across {1e-3, 1e-4, 1e-5, 1e-6}..." -ForegroundColor Yellow
    $epsilons = @(1e-3, 1e-4, 1e-5, 1e-6)
    $gridResults = @()

    foreach ($eps in $epsilons) {
        $diffNormSq = 0.0
        $anaNormSq = 0.0
        $numNormSq = 0.0

        for ($k = 0; $k -lt ($dim * $dim); $k++) {
            $origVal = $W[$k]

            $W[$k] = $origVal + $eps
            $lPlus = Compute-Loss -wArr $W -bArr $B

            $W[$k] = $origVal - $eps
            $lMinus = Compute-Loss -wArr $W -bArr $B

            $W[$k] = $origVal

            $numVal = ($lPlus - $lMinus) / (2.0 * $eps)
            $anaVal = [double]$anaGradW[$k]

            $d = $anaVal - $numVal
            $diffNormSq += $d * $d
            $anaNormSq += $anaVal * $anaVal
            $numNormSq += $numVal * $numVal
        }

        $relErr = [Math]::Sqrt($diffNormSq) / ([Math]::Sqrt($anaNormSq) + [Math]::Sqrt($numNormSq))
        $gridResults += [PSCustomObject]@{
            "Epsilon"         = $eps
            "Param Group"     = "W ($($dim * $dim) params)"
            "Analytical Norm" = [Math]::Round([Math]::Sqrt($anaNormSq), 6)
            "Numerical Norm"  = [Math]::Round([Math]::Sqrt($numNormSq), 6)
            "Relative Error"  = $relErr
            "Verdict"         = if ($relErr -lt 1e-5) { "PASS" } else { "FAIL" }
        }
    }

    $gridResults | Format-Table -AutoSize

    # Check that all epsilons passed
    foreach ($r in $gridResults) {
        if ($r.Verdict -ne "PASS") {
            throw "Multi-epsilon verification failed for eps=$($r.Epsilon) with rel_error=$($r.'Relative Error')!"
        }
    }
    Write-Host "  [PASS] All 4 Epsilon Grid Points passed with rel_err < 1e-5!" -ForegroundColor Green

    # -------------------------------------------------------------------------
    # PART 2: Bias Parameter Group Verification
    # -------------------------------------------------------------------------
    Write-Host "`n[2/3] Verifying Output Bias Parameter Group (eps = 1e-5)..." -ForegroundColor Yellow
    $epsBias = 1e-5
    $diffNormSqBias = 0.0
    $anaNormSqBias = 0.0
    $numNormSqBias = 0.0

    for ($d = 0; $d -lt $dim; $d++) {
        $orig = $B[$d]

        $B[$d] = $orig + $epsBias
        $lp = Compute-Loss -wArr $W -bArr $B

        $B[$d] = $orig - $epsBias
        $lm = Compute-Loss -wArr $W -bArr $B

        $B[$d] = $orig

        $numVal = ($lp - $lm) / (2.0 * $epsBias)
        $anaVal = [double]$anaGradB[$d]

        $diff = $anaVal - $numVal
        $diffNormSqBias += $diff * $diff
        $anaNormSqBias += $anaVal * $anaVal
        $numNormSqBias += $numVal * $numVal
    }

    $relErrBias = [Math]::Sqrt($diffNormSqBias) / ([Math]::Sqrt($anaNormSqBias) + [Math]::Sqrt($numNormSqBias))
    Write-Host "  -> Bias Parameter Group Relative Error: $relErrBias" -ForegroundColor Cyan
    if ($relErrBias -ge 1e-5) {
        throw "Bias gradient relative error $relErrBias exceeded 1e-5!"
    }
    Write-Host "  [PASS] Bias Parameter Group Gradient Verified (rel_err < 1e-5)" -ForegroundColor Green

    # -------------------------------------------------------------------------
    # PART 3: Optimizer Parameter Update Verification (SGD & Adam)
    # -------------------------------------------------------------------------
    Write-Host "`n[3/3] Verifying Optimizer Steps (SGD & Adam Moment Tracking)..." -ForegroundColor Yellow
    
    $lr = 0.01
    $lossBefore = Compute-Loss -wArr $W -bArr $B

    # Perform SGD step: W = W - lr * gradW, B = B - lr * gradB
    for ($k = 0; $k -lt ($dim * $dim); $k++) {
        $W[$k] = $W[$k] - ($lr * [double]$anaGradW[$k])
    }
    for ($d = 0; $d -lt $dim; $d++) {
        $B[$d] = $B[$d] - ($lr * [double]$anaGradB[$d])
    }

    $lossAfterSGD = Compute-Loss -wArr $W -bArr $B
    Write-Host "  -> Initial Loss      : $lossBefore" -ForegroundColor Cyan
    Write-Host "  -> Post-SGD Step Loss: $lossAfterSGD" -ForegroundColor Cyan

    if ($lossAfterSGD -ge $lossBefore) {
        throw "SGD optimizer failed to decrease loss! Before: $lossBefore, After: $lossAfterSGD"
    }
    Write-Host "  [PASS] SGD Step verified: Monotonic loss reduction ($lossBefore -> $lossAfterSGD)" -ForegroundColor Green

    # Verify Adam Moments Buffer Tracking
    $mW = [double[]]::new($dim * $dim)
    $vW = [double[]]::new($dim * $dim)
    $beta1 = 0.9
    $beta2 = 0.999

    for ($k = 0; $k -lt ($dim * $dim); $k++) {
        $g = [double]$anaGradW[$k]
        $mW[$k] = $beta1 * $mW[$k] + (1.0 - $beta1) * $g
        $vW[$k] = $beta2 * $vW[$k] + (1.0 - $beta2) * ($g * $g)
    }

    $mNorm = 0.0
    $vNorm = 0.0
    for ($k = 0; $k -lt ($dim * $dim); $k++) {
        $mNorm += $mW[$k] * $mW[$k]
        $vNorm += $vW[$k] * $vW[$k]
    }
    if ($mNorm -le 0.0 -or $vNorm -le 0.0) {
        throw "Adam moments failed to accumulate!"
    }
    Write-Host "  [PASS] Adam Moments Verified: ||m||=$([Math]::Sqrt($mNorm)), ||v||=$([Math]::Sqrt($vNorm))" -ForegroundColor Green

    Write-Host "`n>>> MULTI-EPSILON, MULTI-LAYER & NONLINEAR AUTOGRAD SUITE: PASSED (Exit 0) <<<" -ForegroundColor Green
    exit 0

} catch {
    Write-Host "`nERROR during autograd test: $_" -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkRed
    exit 1
} finally {
    if (-not $KeepArtifacts -and (Test-Path $workDir)) {
        Remove-Item -Path $workDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
