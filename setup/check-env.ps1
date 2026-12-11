. "$PSScriptRoot/../labs/_lib.ps1"

Write-Step 'Инструменты'
foreach ($t in 'docker', 'kubectl', 'helm') {
    if (Get-Command $t -ErrorAction SilentlyContinue) { Pass $t } else { Fail "$t не найден" }
}

Write-Step 'Docker'
$ver = docker info --format '{{.ServerVersion}} / {{.NCPU}} CPU / {{.MemTotal}}' 2>$null
if ($ver) { Pass "daemon: $ver" } else { Fail 'Docker daemon не запущен (запусти Docker Desktop)' }
$mem = [long](docker info --format '{{.MemTotal}}' 2>$null)
if ($mem -and $mem -lt 5GB) { Info 'RAM у Docker < 5GB: Kyverno + Falco могут не влезть' }

Write-Step 'Kubernetes'
$ctx = kubectl config current-context 2>$null
if ($ctx) { Pass "context: $ctx" } else { Fail 'нет kube-context: включи Kubernetes в Docker Desktop' }
kubectl get nodes *> $null
if ($?) {
    Pass "nodes: $((kubectl get nodes -o name | Measure-Object).Count)"
    Info "версия: $((kubectl version -o json | ConvertFrom-Json).serverVersion.gitVersion)"
} else { Fail 'API сервер недоступен' }

Complete-Lab 'Окружение'
