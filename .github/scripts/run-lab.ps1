# CI-прогон одной лабы: эталон обязан пройти (exit 0), start обязан упасть именно на проверках (exit 1).
# exit 2 у verify.ps1 = сломано окружение, это ошибка CI, а не «лаба сломана как задумано».
param(
    [Parameter(Mandatory)] [string]$Lab,
    [string[]]$SolutionArgs = @(),
    [string[]]$StartArgs = @()
)
$verify = Join-Path $PSScriptRoot "../../labs/$Lab/verify.ps1"
$pwsh = (Get-Process -Id $PID).Path

Write-Host "::group::$Lab / solution $($SolutionArgs -join ' ')"
& $pwsh -NoProfile -ExecutionPolicy Bypass -File $verify -Dir solution @SolutionArgs
$sol = $LASTEXITCODE
Write-Host '::endgroup::'

Write-Host "::group::$Lab / start $($StartArgs -join ' ')"
& $pwsh -NoProfile -ExecutionPolicy Bypass -File $verify -Dir start @StartArgs
$start = $LASTEXITCODE
Write-Host '::endgroup::'

$ok = $true
if ($sol -ne 0) { Write-Host "::error::$Lab - solution должен быть зелёным, exit=$sol"; $ok = $false }
if ($start -ne 1) { Write-Host "::error::$Lab - start должен падать на проверках (exit 1), exit=$start"; $ok = $false }
if ($ok) { Write-Host "$Lab - solution зелёный, start красный: OK" -ForegroundColor Green; exit 0 }
exit 1
