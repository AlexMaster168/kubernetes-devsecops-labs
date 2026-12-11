param([ValidateSet('start', 'solution')] [string]$Dir = 'start')
. "$PSScriptRoot/../_lib.ps1"
Set-Location "$PSScriptRoot/$Dir"
$ns = 'lab02'

Write-Step "Trivy: мисконфиги манифестов ($Dir), HIGH/CRITICAL"
Invoke-Trivy config --severity 'HIGH,CRITICAL' --exit-code 1 --quiet .
if ($LASTEXITCODE -eq 0) { Pass 'манифесты чистые' } else { Fail 'есть HIGH/CRITICAL мисконфиги' }

Write-Step 'Секреты открытым текстом в env'
Test-Cluster   # kubectl парсит манифест через discovery API
$objs = (kubectl apply --dry-run=client -o json -f deployment.yaml | ConvertFrom-Json)
$items = if ($objs.items) { $objs.items } else { @($objs) }
$leaks = foreach ($o in $items | Where-Object kind -eq 'Deployment') {
    foreach ($c in $o.spec.template.spec.containers) {
        $c.env | Where-Object { $_.name -match 'PASS|SECRET|TOKEN|KEY' -and $_.value } | ForEach-Object { "$($c.name)/$($_.name)" }
    }
}
if ($leaks) { Fail "пароль прямо в манифесте: $($leaks -join ', ')" } else { Pass 'секреты берутся из Secret' }

Write-Step 'Деплой в кластер и проверка, что оно реально работает'
kubectl create namespace $ns --dry-run=client -o yaml | kubectl apply -f - | Out-Null
kubectl -n $ns delete deployment web --ignore-not-found --wait | Out-Null
kubectl -n $ns apply -f deployment.yaml | Out-Null
kubectl -n $ns rollout status deployment/web --timeout=120s
if ($LASTEXITCODE -eq 0) { Pass 'deployment поднялся' } else { Fail 'deployment не поднялся'; kubectl -n $ns get pods; kubectl -n $ns logs deploy/web --tail=20 }

Complete-Lab 'Lab 02'
