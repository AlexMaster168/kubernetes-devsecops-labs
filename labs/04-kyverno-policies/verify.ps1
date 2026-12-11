param([ValidateSet('start', 'solution')] [string]$Dir = 'start')
. "$PSScriptRoot/../_lib.ps1"
Set-Location $PSScriptRoot
Test-Cluster
$ns = 'lab04'

Write-Step 'Kyverno установлен?'
kubectl get crd validatingpolicies.policies.kyverno.io *> $null
if (-not $?) { Write-Host 'Kyverno нет. Запусти .\install-kyverno.ps1' -ForegroundColor Red; exit 2 }
Pass 'CRD на месте (Kyverno 1.20+, CEL-политики)'

Write-Step "Применяем политики из $Dir/"
$names = Get-ChildItem "$Dir/*.yaml" | ForEach-Object BaseName
kubectl delete validatingpolicy,mutatingpolicy $names --ignore-not-found 2>$null | Out-Null   # чистый старт
kubectl create namespace $ns --dry-run=client -o yaml | kubectl apply -f - | Out-Null
foreach ($f in Get-ChildItem "$Dir/*.yaml") {
    $out = kubectl apply -f $f.FullName 2>&1 | Out-String
    if ($LASTEXITCODE -eq 0) { Pass "$($f.Name)" } else { Fail "$($f.Name): $($out.Trim())" }
}
$ready = Wait-Until {
    $items = (kubectl get validatingpolicy,mutatingpolicy -o json 2>$null | ConvertFrom-Json).items |
        Where-Object { $names -contains $_.metadata.name }
    $items.Count -eq $names.Count -and -not ($items | Where-Object { -not $_.status.conditionStatus.ready })
} 60 'policies ready'
if ($ready) { Pass 'все политики Ready' } else { Fail 'не все политики Ready'; kubectl get vpol,mpol }

Write-Step 'Validate: кого пускаем, кого нет (dry-run=server)'
foreach ($t in Get-ChildItem tests/*.yaml) {
    $r = Test-Admission $t.FullName $ns
    $shouldPass = $t.BaseName -like 'good-*'
    if ($r.Allowed -eq $shouldPass) {
        Pass "$($t.BaseName): $(if ($r.Allowed) { 'пропущен' } else { 'отклонён' })"
    } else {
        Fail "$($t.BaseName): $(if ($shouldPass) { 'должен пройти' } else { 'должен быть отклонён' })"
        if ($r.Output) { Info ($r.Output -split "`n" | Select-Object -First 4 | Out-String).Trim() }
    }
}

Write-Step 'Mutate: seccomp подставился сам'
$mutated = kubectl apply --dry-run=server -n $ns -f tests/good-pod.yaml -o jsonpath='{.spec.securityContext.seccompProfile.type}' 2>$null
if ($mutated -eq 'RuntimeDefault') { Pass 'seccompProfile = RuntimeDefault' } else { Fail "seccompProfile = '$mutated'" }

Write-Step 'Autogen: Deployment с latest тоже режется (Kyverno генерит правила для контроллеров)'
$deploy = kubectl create deployment autogen -n $ns --image=docker.io/library/busybox:latest --dry-run=client -o yaml | Out-String
$res = $deploy | kubectl apply --dry-run=server -f - 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) { Pass 'Deployment отклонён на входе, а не тихо без подов' } else { Fail 'Deployment прошёл' }

Complete-Lab 'Lab 04'
