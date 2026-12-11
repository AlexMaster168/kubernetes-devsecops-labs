# Общие хелперы для verify-скриптов. Подключается через: . "$PSScriptRoot/../_lib.ps1"

$ErrorActionPreference = 'Continue'
$script:Failures = 0

function Write-Step([string]$Text) { Write-Host "`n== $Text" -ForegroundColor Cyan }
function Pass([string]$Text) { Write-Host "  [PASS] $Text" -ForegroundColor Green }
function Fail([string]$Text) { Write-Host "  [FAIL] $Text" -ForegroundColor Red; $script:Failures++ }
function Info([string]$Text) { Write-Host "  [INFO] $Text" -ForegroundColor DarkGray }

function Complete-Lab([string]$Name) {
    Write-Host ''
    if ($script:Failures -eq 0) {
        Write-Host "*** $Name - ВСЁ ЗЕЛЁНОЕ ***" -ForegroundColor Green
        exit 0
    }
    Write-Host "*** $Name - провалов: $script:Failures ***" -ForegroundColor Red
    exit 1
}

# Версии инструментов закреплены (pinning - тоже часть supply chain security).
$script:TrivyImage   = 'aquasec/trivy:0.58.1'
$script:CosignImage  = 'gcr.io/projectsigstore/cosign:v2.4.1'
$script:KyvernoCli   = 'ghcr.io/kyverno/kyverno-cli:v1.20.0'

# Текущий интерпретатор (powershell.exe на Windows, pwsh на Linux/CI) - для вложенных вызовов.
$script:PwshExe = (Get-Process -Id $PID).Path

# Trivy в контейнере: кеш БД в volume, доступ к docker.sock для скана локальных образов.
function Invoke-Trivy {
    param([Parameter(ValueFromRemainingArguments)] [string[]]$TrivyArgs)
    docker run --rm `
        -v trivy-cache:/root/.cache/ `
        -v /var/run/docker.sock:/var/run/docker.sock `
        -v "${PWD}:/work" -w /work `
        $script:TrivyImage @TrivyArgs
}

# Linux: контейнер пишет в bind-mount от своего uid (cosign - nonroot 65532) и получает permission denied.
# Запускаем от uid текущего пользователя. Docker Desktop (Windows) права на mount не проверяет.
function Get-DockerUserArgs {
    if ($IsLinux) { return @('--user', "$(id -u):$(id -g)", '-e', 'HOME=/tmp') }
    return @()
}

# Ожидание без зависаний: проверяем условие раз в 3 секунды.
function Wait-Until([scriptblock]$Condition, [int]$TimeoutSec = 120, [string]$What = 'condition') {
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        if (& $Condition) { return $true }
        Start-Sleep -Seconds 3
    }
    Info "Timeout waiting for: $What"
    return $false
}

function Test-Cluster {
    kubectl get nodes *> $null
    if (-not $?) {
        Write-Host 'Кластер недоступен. Включи Kubernetes в Docker Desktop (см. README в корне).' -ForegroundColor Red
        exit 2
    }
}

# kubectl apply --dry-run=server: прогоняет объект через admission (PSA, Kyverno), ничего не создавая.
function Test-Admission([string]$File, [string]$Namespace) {
    $nsArgs = @(); if ($Namespace) { $nsArgs = @('-n', $Namespace) }
    $out = kubectl apply --dry-run=server -f $File @nsArgs 2>&1 | Out-String
    return [pscustomobject]@{ Allowed = $LASTEXITCODE -eq 0; Output = $out.Trim() }
}
