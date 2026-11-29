using module .\qadav_backend_engine.psm1
using module .\x86_instruction_encoder.psm1
using module .\pe_serializer.psm1
using module .\qadav_module_resolver.psm1

# compiler/qyn_native.ps1
# Qadav Native Compiler CLI Driver (Direct Native Machine Code Backend)
# Compiles .ydv source programs directly into standalone PE32+ binaries WITHOUT LLVM, Clang, or LLD!
# Supports single-file and multi-module programs with automatic import & namespace resolution.

param (
    [string]$Command = "compile",
    [string]$SourceFile = "",
    [string]$Target = "x86_64-windows",
    [string]$Backend = "native",
    [string]$OutputFile = "",
    [string[]]$IncludeDirs = @(),
    [switch]$VerboseOutput
)

$ErrorActionPreference = "Stop"

if ($args.Count -gt 0) {
    # Parse positional and flagged arguments
    for ($i = 0; $i -lt $args.Count; $i++) {
        $arg = $args[$i]
        if ($arg -eq "compile" -or $arg -eq "build") {
            $Command = "compile"
        } elseif ($arg -eq "-o" -and ($i + 1) -lt $args.Count) {
            $OutputFile = $args[++$i]
        } elseif ($arg -eq "--target" -and ($i + 1) -lt $args.Count) {
            $Target = $args[++$i]
        } elseif ($arg -eq "--backend" -and ($i + 1) -lt $args.Count) {
            $Backend = $args[++$i]
        } elseif ($arg -eq "-I" -or $arg -eq "--include" -and ($i + 1) -lt $args.Count) {
            $IncludeDirs += $args[++$i]
        } elseif ($arg.EndsWith(".ydv")) {
            $SourceFile = $arg
        }
    }
}

if (-not $SourceFile -or -not (Test-Path $SourceFile)) {
    Write-Host "Qadav Direct Native Compiler (x86_64-windows-native) v1.0.0" -ForegroundColor Cyan
    Write-Host "Usage: qyn_native compile <file.ydv> -o <output.exe> [--backend native] [-I <include_dir>]"
    exit 1
}

if (-not $OutputFile) {
    $OutputFile = [System.IO.Path]::ChangeExtension($SourceFile, ".exe")
}

Write-Host "Qadav Native Backend: Compiling '$SourceFile' -> '$OutputFile' (Target: $Target, Backend: $Backend)" -ForegroundColor Cyan
$sw = [System.Diagnostics.Stopwatch]::StartNew()

try {
    $srcDir = [System.IO.Path]::GetDirectoryName((Resolve-Path $SourceFile))
    $allSearchDirs = @($srcDir) + $IncludeDirs

    $sourceContent = [System.IO.File]::ReadAllText((Resolve-Path $SourceFile), [System.Text.Encoding]::UTF8)
    
    # Check if file has module imports
    if ($sourceContent -match '(?m)^\s*import\s+') {
        Write-Host "  Resolving multi-module dependencies..." -ForegroundColor DarkGray
        $resolver = [QadavModuleResolver]::new()
        $resolver.AddModule((Resolve-Path $SourceFile))

        # Discover imported modules in search directories
        $entryMod = $resolver.ParseModule((Resolve-Path $SourceFile))
        foreach ($dep in $entryMod.Dependencies) {
            $found = $false
            foreach ($dir in $allSearchDirs) {
                $candidate = Join-Path $dir ($dep + ".ydv")
                if (Test-Path $candidate) {
                    $resolver.AddModule((Resolve-Path $candidate))
                    $found = $true
                    break
                }
            }
            if (-not $found) {
                throw "Compiler Error: Cannot find imported module '$dep' in search paths: $($allSearchDirs -join ', ')"
            }
        }

        $entryName = $entryMod.Name
        $sourceContent = $resolver.BundleCompilationUnit($entryName)
        Write-Host "  Modules resolved and bundled: $($resolver.TopologicalOrder -join ' -> ')" -ForegroundColor DarkGray
    }

    $compiler = [QadavNativeCompiler]::new()
    $machineCode = $compiler.CompileSource($sourceContent)
    [PESerializer]::SerializeStandalonePE($OutputFile, $machineCode)
    $sw.Stop()

    $fileInfo = Get-Item $OutputFile
    Write-Host "  [SUCCESS] Native Standalone Binary Generated: $($fileInfo.FullName)" -ForegroundColor Green
    Write-Host "  File Size: $($fileInfo.Length) bytes | Compilation Latency: $($sw.ElapsedMilliseconds) ms"
    exit 0
} catch {
    $sw.Stop()
    Write-Host "  [COMPILER ERROR] Compilation failed: $($_.Exception.Message)" -ForegroundColor Red
    exit 2
}
