# scripts/check_invariants.ps1
$cFiles = @(Get-ChildItem -Path . -Recurse -Filter *.c -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '[\\/](build|target|\.git)[\\/]' })
$goFiles = @(Get-ChildItem -Path . -Recurse -Filter *.go -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '[\\/](build|target|\.git)[\\/]' })
$pyFiles = @(Get-ChildItem -Path . -Recurse -Filter *.py -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '[\\/](build|target|\.git)[\\/]' })
$nativeModules = @(Get-ChildItem -Path internal\qadav_native -Filter *.ydv)
$selfhostModules = @(Get-ChildItem -Path selfhost -Filter *.ydv)
$patents = @(Select-String -Path docs\PATENTS.md -Pattern 'Invention #')

Write-Host "INVARIANTS AUDIT RESULT:"
Write-Host ("  C files:                  " + $cFiles.Count + " (Expected: 0)")
Write-Host ("  Go files:                 " + $goFiles.Count + " (Expected: 0)")
Write-Host ("  Python files:             " + $pyFiles.Count + " (Expected: 0)")
Write-Host ("  Native Qadav modules:     " + $nativeModules.Count + " (Expected: 62)")
Write-Host ("  Selfhost modules:         " + $selfhostModules.Count + " (Expected: 6)")
Write-Host ("  Patents in PATENTS.md:    " + $patents.Count + " (Expected: 25)")
