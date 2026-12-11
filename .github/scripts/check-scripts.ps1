# Статическая проверка всех .ps1: парсятся ли в текущем PowerShell (5.1 или 7)
# и есть ли BOM у файлов с кириллицей (без BOM Windows PowerShell 5.1 читает их в ANSI и ломается).
$root = Resolve-Path "$PSScriptRoot/../.."
$bad = 0
Write-Host "PowerShell $($PSVersionTable.PSVersion) ($($PSVersionTable.PSEdition))"

foreach ($f in Get-ChildItem $root -Recurse -Filter *.ps1 -File) {
    $rel = $f.FullName.Substring($root.Path.Length + 1)
    $bytes = [System.IO.File]::ReadAllBytes($f.FullName)
    $hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $nonAscii = @($bytes | Where-Object { $_ -gt 127 }).Count -gt 0
    if ($nonAscii -and -not $hasBom) { Write-Host "  [FAIL] $rel - не-ASCII без UTF-8 BOM" -ForegroundColor Red; $bad++; continue }

    $tokens = $null; $errors = $null
    [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errors) | Out-Null
    if ($errors) {
        $bad++
        foreach ($e in $errors) { Write-Host "  [FAIL] ${rel}:$($e.Extent.StartLineNumber) $($e.Message)" -ForegroundColor Red }
    } else { Write-Host "  [PASS] $rel" -ForegroundColor Green }
}
if ($bad) { Write-Host "Проблемных файлов: $bad" -ForegroundColor Red; exit 1 }
Write-Host 'Все скрипты в порядке' -ForegroundColor Green
