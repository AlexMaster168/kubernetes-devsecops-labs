# Эталон: локальный registry -> push -> cosign sign -> cosign verify -> подмена образа.
. "$PSScriptRoot/../../_lib.ps1"
Set-Location "$PSScriptRoot/.."   # keys live in lab root
$net = 'lab05'; $reg = 'lab05-registry'

Write-Step 'Локальный registry (localhost:5001 снаружи, lab05-registry:5000 внутри docker-сети)'
docker network create $net 2>$null | Out-Null
if (-not (docker ps -q -f name=^$reg$)) {
    docker rm -f $reg 2>$null | Out-Null
    docker run -d --name $reg --network $net -p 5001:5000 registry:2 | Out-Null
}

Write-Step 'Собираем и пушим образ из лабы 01'
docker build -q -t localhost:5001/lab05-app:1.0 ../01-image-scan/solution | Out-Null
docker push -q localhost:5001/lab05-app:1.0 | Out-Null
$digest = (docker inspect -f '{{index .RepoDigests 0}}' localhost:5001/lab05-app:1.0) -replace '^.*@', ''
$ref = "${reg}:5000/lab05-app@$digest"     # подписываем ВСЕГДА по digest, не по тегу
Info $ref

function Invoke-Cosign { $u = Get-DockerUserArgs; docker run --rm @u --network $net -e COSIGN_PASSWORD='' -v "${PWD}:/keys" -w /keys $script:CosignImage @args }

Write-Step 'Пара ключей (cosign.key - приватный, в git НЕ коммитить)'
if (-not (Test-Path cosign.key)) { Invoke-Cosign generate-key-pair }
if ((Get-Content .gitignore -ErrorAction SilentlyContinue) -notcontains 'cosign.key') { Add-Content .gitignore 'cosign.key' }

Write-Step 'Подписываем (без загрузки в публичный Rekor)'
Invoke-Cosign sign --yes --key cosign.key --tlog-upload=false --allow-http-registry --allow-insecure-registry $ref

Write-Step 'Проверяем подпись'
Invoke-Cosign verify --key cosign.pub --insecure-ignore-tlog --allow-http-registry --allow-insecure-registry $ref
