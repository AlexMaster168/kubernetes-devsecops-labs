param([ValidateSet('start', 'solution')] [string]$Dir = 'start', [switch]$SkipPipeline)
. "$PSScriptRoot/../_lib.ps1"
Set-Location $PSScriptRoot
$wf = Get-Content "$Dir/ci.yml" -Raw
$lines = Get-Content "$Dir/ci.yml"

Write-Step "Аудит $Dir/ci.yml"
function Check([bool]$Ok, [string]$PassMsg, [string]$FailMsg) { if ($Ok) { Pass $PassMsg } else { Fail $FailMsg } }

Check ($wf -notmatch '(?m)^\s*pull_request_target') `
    'нет pull_request_target' 'pull_request_target + checkout кода PR = секреты и write-токен у любого форка ("pwn request")'
Check ($wf -match '(?m)^permissions:' -and $wf -notmatch 'write-all') `
    'top-level permissions минимальные' 'нет top-level permissions или write-all'
$unpinned = $lines | Where-Object { $_ -match '^\s*-?\s*uses:\s*(\S+)' -and $Matches[1] -notmatch '@[0-9a-f]{40}$' } | ForEach-Object { $_.Trim() }
Check (-not $unpinned) 'все actions запинены на SHA' "actions по тегу/ветке (тег можно перевесить): $($unpinned -join '; ')"
Check ($wf -notmatch 'continue-on-error:\s*true') 'нет continue-on-error' 'continue-on-error: true выключает гейт'
Check ($wf -notmatch "exit-code:\s*'?0'?" -and $wf -match "exit-code:\s*'?1'?") 'сканы роняют билд (exit-code 1)' 'сканер не роняет билд'
Check ($wf -notmatch 'github\.event\.pull_request\.(title|body|head\.ref)|github\.head_ref') `
    'нет script injection из PR' 'title/body/branch PR подставляются в run: - это script injection'
Check ($wf -notmatch ':latest') 'нет :latest' ':latest в пайплайне'
Check ($wf -notmatch 'secrets\.(GHCR_TOKEN|PAT|.*_PAT)') 'нет долгоживущих PAT' 'используй GITHUB_TOKEN вместо личного PAT'
Check ($wf -match 'scanners:\s*secret') 'есть secret scan' 'нет secret scan'
Check ($wf -match 'scan-type:\s*config') 'есть IaC scan' 'нет IaC scan (trivy config)'
Check ($wf -match 'kyverno') 'есть проверка политик Kyverno' 'нет проверки манифестов политиками'
Check ($wf -match 'cyclonedx|spdx') 'есть SBOM' 'нет SBOM'
Check ($wf -match 'cosign sign') 'образ подписывается' 'нет подписи cosign'
Check ($wf -match 'id-token:\s*write') 'keyless (OIDC) подпись' 'нет id-token: write для keyless cosign'
Check ($wf -match 'persist-credentials:\s*false') 'checkout без persist-credentials' 'checkout оставляет токен в .git/config'

if ($SkipPipeline) { Complete-Lab 'Lab 09 (без локального пайплайна)' }

Write-Step 'Локальный пайплайн на хорошем приложении (app/) - должен пройти'
& $script:PwshExe -NoProfile -ExecutionPolicy Bypass -File ./run-pipeline.ps1 | Out-Null
Check ($LASTEXITCODE -eq 0) 'пайплайн зелёный' 'пайплайн упал на app/ (запусти ./run-pipeline.ps1 и посмотри)'

Write-Step 'Локальный пайплайн на дырявом приложении (лаба 01 start) - гейт должен остановить'
& $script:PwshExe -NoProfile -ExecutionPolicy Bypass -File ./run-pipeline.ps1 -AppDir ../01-image-scan/start -Tag lab09-bad:ci | Out-Null
Check ($LASTEXITCODE -ne 0) 'гейт остановил плохой билд' 'плохой билд прошёл гейт!'

Complete-Lab 'Lab 09'
