# Ставит Kyverno через Helm. Версию чарта фиксируем: обновление движка политик - осознанное действие.
# chart 3.10.0 = Kyverno v1.20.0 (проверено на Docker Desktop k8s 1.36, kind)
# Образы берём с ghcr.io: containerd в kind-ноде Docker Desktop стабильно падает на reg.kyverno.io
# ("short read: expected 1494 bytes but got 0"), а на ghcr.io те же образы kyverno/* тянутся нормально.
param([string]$ChartVersion = '3.10.0')

helm repo add kyverno https://kyverno.github.io/kyverno/ 2>$null | Out-Null
helm repo update kyverno | Out-Null

# Если прошлая установка упала (например, оборвалась загрузка образа), релиз висит в failed,
# а его pre-delete хуки могут зависнуть навсегда. Сносим без хуков.
$status = (helm status kyverno -n kyverno -o json 2>$null | ConvertFrom-Json).info.status
if ($status -and $status -ne 'deployed') {
    Write-Host "Найден релиз в статусе '$status' - удаляю без хуков" -ForegroundColor Yellow
    helm uninstall kyverno -n kyverno --no-hooks | Out-Null
    kubectl -n kyverno delete job --all --ignore-not-found | Out-Null
}

helm upgrade --install kyverno kyverno/kyverno -n kyverno --create-namespace --wait --timeout 10m `
    --version $ChartVersion `
    --set global.image.registry=ghcr.io `
    --set admissionController.replicas=1 --set backgroundController.replicas=1 `
    --set cleanupController.replicas=1 --set reportsController.replicas=1
kubectl -n kyverno get pods
