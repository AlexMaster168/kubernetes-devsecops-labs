param([ValidateSet('start', 'solution')] [string]$Dir = 'start')
. "$PSScriptRoot/../_lib.ps1"
Set-Location $PSScriptRoot
Test-Cluster

Write-Step "Применяем $Dir/namespaces.yaml"
kubectl apply -f "$Dir/namespaces.yaml" | Out-Null

# Ожидаемая матрица: под -> namespace -> пустят ли
$cases = @(
    @{ Pod = 'privileged'; Ns = 'lab03';        Allowed = $false },
    @{ Pod = 'root';       Ns = 'lab03';        Allowed = $false },
    @{ Pod = 'restricted'; Ns = 'lab03';        Allowed = $true  },
    @{ Pod = 'privileged'; Ns = 'lab03-legacy'; Allowed = $false },
    @{ Pod = 'root';       Ns = 'lab03-legacy'; Allowed = $true; Warn = $true },
    @{ Pod = 'restricted'; Ns = 'lab03-legacy'; Allowed = $true  }
)

Write-Step 'Проверяем admission (dry-run=server)'
foreach ($c in $cases) {
    $r = Test-Admission "tests/$($c.Pod)-pod.yaml" $c.Ns
    $label = "$($c.Pod) -> $($c.Ns)"
    if ($r.Allowed -ne $c.Allowed) {
        $want = if ($c.Allowed) { 'должен пройти' } else { 'должен быть отклонён' }
        Fail "$label : $want"
        continue
    }
    if ($c.Warn -and $r.Output -notmatch 'Warning') { Fail "$label : пропущен, но без warning про restricted"; continue }
    Pass "$label : $(if ($c.Allowed) { 'пропущен' } else { 'отклонён' })"
}

Complete-Lab 'Lab 03'
