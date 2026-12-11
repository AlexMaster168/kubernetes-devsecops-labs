param([ValidateSet('start', 'solution')] [string]$Dir = 'start', [switch]$SkipCluster)
. "$PSScriptRoot/../_lib.ps1"
Set-Location $PSScriptRoot
$net = 'lab05'; $reg = 'lab05-registry'
function Invoke-Cosign { $u = Get-DockerUserArgs; docker run --rm @u --network $net -e COSIGN_PASSWORD='' -v "${PWD}:/keys" -w /keys $script:CosignImage @args 2>&1 }

# ---------------- Часть A: cosign (только Docker) ----------------
Write-Step 'Registry и образ'
if (docker ps -q -f "name=^$reg$") { Pass "$reg запущен" } else { Fail "$reg не запущен (сеть $net, порт 5001)"; Complete-Lab 'Lab 05' }
$repoDigest = docker inspect -f '{{index .RepoDigests 0}}' localhost:5001/lab05-app:1.0 2>$null
if ($repoDigest) { Pass "localhost:5001/lab05-app:1.0 запушен" } else { Fail 'образ localhost:5001/lab05-app:1.0 не запушен'; Complete-Lab 'Lab 05' }
$ref = "${reg}:5000/lab05-app@" + ($repoDigest -replace '^.*@', '')

Write-Step 'Ключи'
if (Test-Path cosign.pub) { Pass 'cosign.pub есть' } else { Fail 'нет cosign.pub' }
if ((Get-Content .gitignore -ErrorAction SilentlyContinue) -contains 'cosign.key') { Pass 'cosign.key в .gitignore' } else { Fail 'cosign.key не в .gitignore' }

Write-Step 'Подпись валидна'
Invoke-Cosign verify --key cosign.pub --insecure-ignore-tlog --allow-http-registry --allow-insecure-registry $ref | Out-Null
if ($LASTEXITCODE -eq 0) { Pass "подпись $ref проверена" } else { Fail 'cosign verify не прошёл' }

Write-Step 'Атака: подменяем образ под тем же тегом'
docker pull -q busybox:1.37 | Out-Null
docker tag busybox:1.37 localhost:5001/lab05-app:evil
docker push -q localhost:5001/lab05-app:evil | Out-Null
Invoke-Cosign verify --key cosign.pub --insecure-ignore-tlog --allow-http-registry --allow-insecure-registry "${reg}:5000/lab05-app:evil" | Out-Null
if ($LASTEXITCODE -ne 0) { Pass 'неподписанный образ НЕ прошёл проверку' } else { Fail 'неподписанный образ прошёл проверку?!' }

# ---------------- Часть B: Kyverno ImageValidatingPolicy в кластере ----------------
if ($SkipCluster) { Complete-Lab 'Lab 05 (без кластера)' }
Write-Step "Kyverno ImageValidatingPolicy ($Dir/verify-images.yaml)"
Test-Cluster
kubectl get crd imagevalidatingpolicies.policies.kyverno.io *> $null
if (-not $?) { Write-Host 'Нужен Kyverno: ../04-kyverno-policies\install-kyverno.ps1' -ForegroundColor Red; exit 2 }
kubectl create namespace lab05 --dry-run=client -o yaml | kubectl apply -f - | Out-Null
kubectl delete imagevalidatingpolicy verify-image-signature --ignore-not-found | Out-Null
kubectl apply -f "$Dir/verify-images.yaml" | Out-Null
Wait-Until { (kubectl get imagevalidatingpolicy verify-image-signature -o jsonpath='{.status.conditionStatus.ready}' 2>$null) -eq 'true' } 60 'policy ready' | Out-Null

$signed = Test-Admission tests/signed-pod.yaml lab05
if ($signed.Allowed) { Pass 'подписанный образ пропущен' } else { Fail "подписанный образ отклонён: $($signed.Output)" }
$unsigned = Test-Admission tests/unsigned-pod.yaml lab05
if (-not $unsigned.Allowed) { Pass 'неподписанный образ отклонён' } else { Fail 'неподписанный образ пропущен' }

$img = kubectl apply --dry-run=server -n lab05 -f tests/signed-pod.yaml -o jsonpath='{.spec.containers[0].image}' 2>$null
if ($img -match '@sha256:') { Pass "тег заменён на digest: $img" } else { Fail "тег не заменён на digest: $img" }

Complete-Lab 'Lab 05'
