param([ValidateSet('start', 'solution')] [string]$Dir = 'start')
. "$PSScriptRoot/../_lib.ps1"
Set-Location "$PSScriptRoot/$Dir"
$img = "lab01-app:$Dir"

Write-Step "Trivy: секреты в исходниках ($Dir)"
Invoke-Trivy fs --scanners secret --exit-code 1 --quiet .
if ($LASTEXITCODE -eq 0) { Pass 'секретов не найдено' } else { Fail 'в файлах лежат секреты' }

Write-Step 'Trivy: мисконфиги Dockerfile (HIGH/CRITICAL)'
Invoke-Trivy config --severity 'HIGH,CRITICAL' --exit-code 1 --quiet Dockerfile
if ($LASTEXITCODE -eq 0) { Pass 'Dockerfile чистый' } else { Fail 'в Dockerfile есть HIGH/CRITICAL мисконфиги' }

Write-Step "docker build $img"
docker build -q -t $img . | Out-Null
if ($LASTEXITCODE -ne 0) { Fail 'образ не собрался'; Complete-Lab 'Lab 01' }
Pass 'образ собран'

Write-Step 'Trivy: уязвимости образа (HIGH/CRITICAL, у которых есть фикс)'
Invoke-Trivy image --severity 'HIGH,CRITICAL' --ignore-unfixed --exit-code 1 --quiet --format table $img
if ($LASTEXITCODE -eq 0) { Pass 'исправимых HIGH/CRITICAL CVE нет' } else { Fail 'в образе есть исправимые HIGH/CRITICAL CVE' }

Write-Step 'Конфигурация образа'
$user = docker inspect -f '{{.Config.User}}' $img
if ($user -and $user -notin @('root', '0', '0:0')) { Pass "USER = $user" } else { Fail 'контейнер работает от root (нет USER)' }
$envs = docker inspect -f '{{json .Config.Env}}' $img
if ($envs -match 'SECRET|PASSWORD|TOKEN|AWS_') { Fail 'секреты в ENV образа' } else { Pass 'в ENV секретов нет' }
$size = [math]::Round((docker image inspect -f '{{.Size}}' $img) / 1MB)
if ($size -lt 250) { Pass "размер ${size}MB" } else { Fail "размер ${size}MB - жирно, нужно < 250MB" }

Write-Step 'Smoke-тест: приложение отвечает'
docker rm -f lab01-smoke *> $null
docker run -d --name lab01-smoke -p 18080:8080 $img | Out-Null
$ok = Wait-Until { try { (Invoke-WebRequest -UseBasicParsing http://127.0.0.1:18080/healthz -TimeoutSec 2).StatusCode -eq 200 } catch { $false } } 30 'healthz'
if ($ok) { Pass '/healthz = 200' } else { Fail 'приложение не отвечает'; docker logs lab01-smoke }
docker rm -f lab01-smoke *> $null

Complete-Lab 'Lab 01'
