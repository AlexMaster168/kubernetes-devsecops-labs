# Сносит всё, что создавали лабы. -Full: ещё и Kyverno с Falco.
param([switch]$Full)
$labs = "$PSScriptRoot/../labs"

Write-Host '== Kubernetes' -ForegroundColor Cyan
kubectl get nodes *> $null
if ($?) {
    $ns = 'lab02', 'lab03', 'lab03-legacy', 'lab04', 'lab05', 'lab06', 'lab06-other', 'lab07', 'lab07-attacker', 'lab07-probe', 'lab08'
    kubectl delete namespace $ns --ignore-not-found --wait=false
    kubectl delete validatingpolicy,mutatingpolicy,imagevalidatingpolicy disallow-latest-tag require-requests-limits require-team-label `
        restrict-image-registries add-default-seccomp verify-image-signature --ignore-not-found 2>$null
    kubectl delete clusterrolebinding ci-deployer-admin --ignore-not-found
    if ($Full) {
        helm uninstall falco -n falco 2>$null; kubectl delete ns falco --ignore-not-found --wait=false
        helm uninstall kyverno -n kyverno 2>$null; kubectl delete ns kyverno --ignore-not-found --wait=false
    }
} else { Write-Host 'кластер недоступен - пропускаю' }

Write-Host '== Docker (lab05 registry, тестовые контейнеры)' -ForegroundColor Cyan
docker rm -f lab05-registry lab01-smoke 2>$null
docker network rm lab05 2>$null

Write-Host '== Файлы (ключи cosign, SBOM)' -ForegroundColor Cyan
Remove-Item "$labs/05-image-signing/cosign.key", "$labs/05-image-signing/cosign.pub", "$labs/05-image-signing/.gitignore", `
    "$labs/09-ci-pipeline/sbom.cdx.json" -ErrorAction SilentlyContinue
Write-Host 'готово'
