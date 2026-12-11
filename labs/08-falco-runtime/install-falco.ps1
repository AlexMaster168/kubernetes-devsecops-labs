# Ставит Falco (modern eBPF, без модуля ядра) + наши кастомные правила из -RulesFile.
# chart 9.2.2 = Falco 0.45.2
param(
    [string]$RulesFile = "$PSScriptRoot/start/custom-rules.yaml",
    [string]$ChartVersion = '9.2.2'
)
helm repo add falcosecurity https://falcosecurity.github.io/charts 2>$null | Out-Null
helm repo update falcosecurity | Out-Null

# helm парсит --set-file как key=value и съедает обратные слэши Windows-пути -> только прямые
$rules = (Resolve-Path $RulesFile).Path -replace '\\', '/'

helm upgrade --install falco falcosecurity/falco -n falco --create-namespace --wait --timeout 8m `
    --version $ChartVersion `
    --set driver.kind=modern_ebpf `
    --set tty=true `
    --set falcosidekick.enabled=false `
    --set collectors.kubernetes.enabled=false `
    --set falco.json_output=true `
    --set falco.json_include_output_property=true `
    --set-file "customRules.lab08-rules\.yaml=$rules"
kubectl -n falco rollout status ds/falco --timeout=180s
kubectl -n falco get pods
