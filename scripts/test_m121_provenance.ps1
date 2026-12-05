$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$Stdlib = Join-Path $Root "stdlib"
$Tmp = Join-Path $Root "TMP\m121_provenance"
if (Test-Path $Tmp) { Remove-Item $Tmp -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

$passed = 0
$failed = 0

function Run-Prov {
    param([string]$Name, [string]$Code, [string[]]$ExtraFlags = @())
    $ydv = Join-Path $Tmp "$Name.ydv"
    $exe = Join-Path $Tmp "$Name.exe"
    [System.IO.File]::WriteAllText($ydv, $Code, [System.Text.Encoding]::UTF8)
    $ErrorActionPreference = "Continue"
    $argsList = @($ydv, "-I", $Stdlib, "--ir-backend") + $ExtraFlags + @("-o", $exe)
    $out = & $Compiler @argsList 2>&1
    $rc = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    if ($rc -ne 0) {
        Write-Host "[FAIL] $Name compile rc=$rc : $out" -ForegroundColor Red
        $script:failed++
        return
    }
    $ErrorActionPreference = "Continue"
    $run = & $exe 2>&1
    $rrc = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    if ($rrc -ne 0) {
        Write-Host "[FAIL] $Name run rc=$rrc : $($run | Out-String)" -ForegroundColor Red
        $script:failed++
        return
    }
    Write-Host "[PASS] $Name (rc=$rrc) $($run | Out-String)".Trim() -ForegroundColor Green
    $script:passed++
}

# PROV_01: Provenance propagation through locals, copies, offsets, nested calls, returns, records, and arrays
Run-Prov -Name "PROV_01_Propagation_Calls_Records_Arrays" -Code @'
import memory;

record Holder {
    ptr_field = ProvPtr;
}

process step_offset(ProvPtr p, int64 d) -> ProvPtr {
    yield mem_ptr_offset(p, d);
}

process nested_write(MemTracker t, ProvPtr p, int64 val) -> int64 {
    ProvPtr shifted = step_offset(p, 8);
    yield mem_ptr_write_u64(t, shifted, val);
}

process main() -> int64 {
    MemTracker t = mem_tracker_new(64);
    ProvPtr p = mem_alloc_prov(t, 32, 16);

    // Local copy / alias
    ProvPtr alias = p;
    when nested_write(t, alias, 555) != 0 { yield 1; }
    ProvPtr check_p = step_offset(p, 8);
    when mem_ptr_read_u64(t, check_p) != 555 { yield 2; }

    // Record field provenance
    Holder h = record_init Holder { ptr_field = step_offset(p, 16) };
    when mem_ptr_write_u64(t, h.ptr_field, 888) != 0 { yield 3; }
    when mem_ptr_read_u64(t, h.ptr_field) != 888 { yield 4; }

    // Array of ProvPtr
    array<ProvPtr> arr = [p, check_p];
    ProvPtr from_arr = arr[1];
    when mem_ptr_read_u64(t, from_arr) != 555 { yield 5; }

    // Free original p -> alias, record field, and array element all detect UAF (-3)
    when mem_ptr_free(t, p) != 0 { yield 6; }
    when mem_ptr_read_u64(t, alias) != (0 - 3) { yield 7; }
    when mem_ptr_read_u64(t, h.ptr_field) != (0 - 3) { yield 8; }
    when mem_ptr_read_u64(t, from_arr) != (0 - 3) { yield 9; }

    mem_tracker_destroy(t);
    emit "PROV_01_OK";
    yield 0;
}
'@

# PROV_02: Same provenance test compiled under --mem-debug
Run-Prov -Name "PROV_02_Propagation_Under_MemDebug" -ExtraFlags @("--mem-debug") -Code @'
import memory;
process hop(MemTracker t, ProvPtr p) -> int64 {
    ProvPtr q = mem_ptr_offset(p, 24);
    when mem_ptr_write_u64(t, q, 1234) != 0 { yield 1; }
    when mem_ptr_read_u64(t, q) != 1234 { yield 2; }
    ProvPtr oob = mem_ptr_offset(p, 28);
    when mem_ptr_read_u64(t, oob) != (0 - 6) { yield 3; }
    yield 0;
}
process main() -> int64 {
    MemTracker t = mem_tracker_new(64);
    ProvPtr p = mem_alloc_prov(t, 32, 16);
    when hop(t, p) != 0 { yield 4; }
    when mem_ptr_free(t, p) != 0 { yield 5; }
    mem_tracker_destroy(t);
    emit "PROV_02_MEMDEBUG_OK";
    yield 0;
}
'@

Write-Host ""
Write-Host "M121 Provenance Summary: PASSED=$passed FAILED=$failed TOTAL=$($passed + $failed)"
if ($failed -ne 0) { exit 1 }
exit 0
