# Прогоняет verify.ps1 всех лаб (start и solution) и пишет вывод в docs/runs/*.log,
# из которых render_docs.py делает скриншоты и графики для README.
# Нужен работающий кластер + Kyverno + Docker. Лабе 05 нужен ключ и registry: их делает solution/sign.ps1,
# в конце всё это удаляется (чтобы лаба осталась нерешённой).
$root = Resolve-Path "$PSScriptRoot/../.."
$runs = "$root/docs/runs"
New-Item -ItemType Directory -Force $runs | Out-Null

& "$root/labs/05-image-signing/solution/sign.ps1" *> $null

$labs = '01-image-scan', '02-manifest-hardening', '03-pod-security-admission', '04-kyverno-policies',
        '05-image-signing', '06-rbac', '07-network-policies', '08-falco-runtime', '09-ci-pipeline'
foreach ($lab in $labs) {
    foreach ($dir in 'start', 'solution') {
        $extra = @(); if ($lab -eq '09-ci-pipeline' -and $dir -eq 'start') { $extra = @('-SkipPipeline') }
        Write-Host "$lab / $dir" -ForegroundColor Cyan
        & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File "$root/labs/$lab/verify.ps1" -Dir $dir @extra *>&1 |
            ForEach-Object { "$_" } | Set-Content -Encoding utf8 "$runs/$lab-$dir.log"
        Get-Content "$runs/$lab-$dir.log" | Select-String '^\*\*\*'
    }
}

& "$root/setup/reset.ps1"
python "$PSScriptRoot/render_docs.py"
