param([ValidateSet('start', 'solution')] [string]$Dir = 'start')
. "$PSScriptRoot/../_lib.ps1"
Set-Location $PSScriptRoot
Test-Cluster

# Может ли $From (deploy/xxx или pod/xxx в $FromNs) достучаться до $Url
function Test-Conn([string]$FromNs, [string]$From, [string]$Url) {
    kubectl -n $FromNs exec $From -- wget -q -O /dev/null -T 3 $Url *> $null
    return $LASTEXITCODE -eq 0
}

Write-Step 'Preflight: применяет ли CNI NetworkPolicy вообще?'
# probe-ns от прошлого прогона может ещё удаляться (Terminating) - ждём, иначе поды не создадутся
kubectl delete ns lab07-probe --ignore-not-found --wait --timeout=120s | Out-Null
kubectl create ns lab07-probe | Out-Null
kubectl -n lab07-probe run srv --image=busybox:1.37 --labels=app=srv --restart=Never -- sh -c 'mkdir /w; echo ok > /w/index.html; exec httpd -f -p 8080 -h /w' 2>$null | Out-Null
kubectl -n lab07-probe run cli --image=busybox:1.37 --restart=Never -- sleep infinity 2>$null | Out-Null
kubectl -n lab07-probe wait --for=condition=Ready pod/srv pod/cli --timeout=90s | Out-Null
$srvIp = kubectl -n lab07-probe get pod srv -o jsonpath='{.status.podIP}'
$before = Test-Conn lab07-probe pod/cli "http://${srvIp}:8080"
@'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: deny, namespace: lab07-probe}
spec: {podSelector: {matchLabels: {app: srv}}, policyTypes: [Ingress]}
'@ | kubectl apply -f - | Out-Null
$blocked = Wait-Until { -not (Test-Conn lab07-probe pod/cli "http://${srvIp}:8080") } 20 'deny takes effect'
kubectl delete ns lab07-probe --wait=false | Out-Null
if (-not $before) { Fail 'даже без политик трафик не ходит - что-то с кластером'; Complete-Lab 'Lab 07' }
if (-not $blocked) {
    Write-Host @'
  [STOP] CNI твоего кластера НЕ применяет NetworkPolicy: политики создаются, но ничего не режут.
         В Docker Desktop: Settings -> Kubernetes -> provisioning method "kind" (kindnet умеет политики),
         либо отдельный кластер с Calico/Cilium.
'@ -ForegroundColor Yellow
    exit 2
}
Pass 'CNI применяет политики'

Write-Step 'Деплоим приложение'
kubectl apply -f app.yaml | Out-Null
kubectl -n lab07 delete networkpolicy --all | Out-Null
kubectl -n lab07 rollout status deploy/frontend deploy/backend deploy/db --timeout=120s | Out-Null
kubectl -n lab07-attacker wait --for=condition=Ready pod/attacker --timeout=60s | Out-Null

Write-Step "Применяем $Dir/netpol.yaml"
kubectl apply -f "$Dir/netpol.yaml" 2>&1 | Out-Null
$count = (kubectl -n lab07 get networkpolicy -o name | Measure-Object).Count
Info "политик в lab07: $count"
Start-Sleep -Seconds 3   # даём CNI применить правила

$svc = { param($n) "http://$n.lab07.svc.cluster.local:8080" }
$cases = @(
    @('lab07', 'deploy/frontend', 'backend', $true),
    @('lab07', 'deploy/backend', 'db', $true),
    @('lab07', 'deploy/frontend', 'db', $false),
    @('lab07', 'deploy/db', 'backend', $false),
    @('lab07', 'deploy/backend', 'frontend', $false),
    @('lab07-attacker', 'pod/attacker', 'frontend', $true),
    @('lab07-attacker', 'pod/attacker', 'backend', $false),
    @('lab07-attacker', 'pod/attacker', 'db', $false)
)
Write-Step 'Матрица связности'
foreach ($c in $cases) {
    $ns, $from, $to, $want = $c
    $got = Test-Conn $ns $from (& $svc $to)
    $label = "{0,-28} -> {1,-9}" -f "$ns/$from", $to
    if ($got -eq $want) { Pass "$label $(if ($got) {'OK'} else {'blocked'})" }
    else { Fail "$label $(if ($got) {'проходит, а не должен'} else {'заблокирован, а должен ходить'})" }
}

Write-Step 'Egress наружу закрыт (утечка данных / reverse shell)'
if (Test-Conn lab07 deploy/backend 'http://1.1.1.1') { Fail 'backend ходит в интернет' } else { Pass 'backend не ходит в интернет' }

Write-Step 'DNS работает (иначе сервисы по имени не найти)'
kubectl -n lab07 exec deploy/db -- nslookup backend.lab07.svc.cluster.local *> $null
if ($LASTEXITCODE -eq 0) { Pass 'nslookup из db работает' } else { Fail 'DNS заблокирован' }

Complete-Lab 'Lab 07'
