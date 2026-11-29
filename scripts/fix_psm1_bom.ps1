# scripts/fix_psm1_bom.ps1
$files = @(Get-ChildItem -Path compiler -Filter *.psm1) + @(Get-ChildItem -Path scripts -Filter *.ps1) + @(Get-ChildItem -Path stdlib -Filter *.ydv)
$utf8Bom = [System.Text.UTF8Encoding]::new($true)
foreach ($f in $files) {
    $text = [System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8)
    [System.IO.File]::WriteAllText($f.FullName, $text, $utf8Bom)
    Write-Host ("Added UTF8 BOM to: " + $f.Name)
}
