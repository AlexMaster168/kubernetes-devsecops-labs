param([ValidateSet('start', 'solution')] [string]$Dir = 'start')
. "$PSScriptRoot/../_lib.ps1"
Set-Location $PSScriptRoot
Test-Cluster
$sa = 'system:serviceaccount:lab06:ci-deployer'

Write-Step "Применяем $Dir/rbac.yaml (предыдущие биндинги лабы сносим)"
kubectl delete clusterrolebinding ci-deployer-admin --ignore-not-found | Out-Null
kubectl -n lab06 delete rolebinding,role --all --ignore-not-found 2>$null | Out-Null
kubectl apply -f "$Dir/rbac.yaml" | Out-Null

# verb resource namespace expected
$matrix = @(
    @('create', 'deployments.apps', 'lab06', $true),
    @('patch',  'deployments.apps', 'lab06', $true),
    @('create', 'services',         'lab06', $true),
    @('list',   'pods',             'lab06', $true),
    @('get',    'pods/log',         'lab06', $true),
    @('get',    'secrets',          'lab06', $false),   # секреты CI не нужны
    @('list',   'secrets',          'lab06', $false),
    @('create', 'pods/exec',        'lab06', $false),   # exec = shell в проде
    @('create', 'pods',             'lab06', $false),   # голые поды в обход deployment
    @('create', 'rolebindings.rbac.authorization.k8s.io', 'lab06', $false),  # выдать права самому себе
    @('create', 'deployments.apps', 'lab06-other', $false),
    @('delete', 'namespaces',       '',      $false),
    @('list',   'nodes',            '',      $false),
    @('create', 'clusterrolebindings.rbac.authorization.k8s.io', '', $false),
    @('impersonate', 'serviceaccounts', 'lab06', $false)
)

Write-Step "kubectl auth can-i --as=$sa"
foreach ($m in $matrix) {
    $verb, $res, $ns, $want = $m
    $nsArgs = if ($ns) { @('-n', $ns) } else { @() }
    $got = (kubectl auth can-i $verb $res --as=$sa @nsArgs 2>$null) -eq 'yes'
    $label = "{0,-11} {1,-45} {2}" -f $verb, $res, $(if ($ns) { "ns=$ns" } else { '(cluster)' })
    if ($got -eq $want) { Pass "$label -> $(if ($got) {'yes'} else {'no'})" }
    else { Fail "$label -> $(if ($got) {'yes, а не должно'} else {'no, а должно быть yes'})" }
}

Write-Step 'Никаких wildcard и cluster-wide биндингов'
$crb = kubectl get clusterrolebinding -o json | ConvertFrom-Json
$bound = $crb.items | Where-Object { $_.subjects | Where-Object { $_.kind -eq 'ServiceAccount' -and $_.name -eq 'ci-deployer' -and $_.namespace -eq 'lab06' } }
if ($bound) { Fail "ClusterRoleBinding на ci-deployer: $($bound.metadata.name -join ', ')" } else { Pass 'ClusterRoleBinding нет' }
$roles = (kubectl -n lab06 get role -o json | ConvertFrom-Json).items
$wild = $roles | Where-Object { $_.rules | Where-Object { $_.verbs -contains '*' -or $_.resources -contains '*' -or $_.apiGroups -contains '*' } }
if ($wild) { Fail "wildcard '*' в Role: $($wild.metadata.name -join ', ')" } else { Pass "wildcard'ов нет" }

Complete-Lab 'Lab 06'
