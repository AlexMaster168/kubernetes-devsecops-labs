# Локальный прогон тех же стадий, что в solution/ci.yml: проверить гейты без GitHub.
# Возвращает exit 1 на первой упавшей стадии - как настоящий CI.
param(
    [string]$AppDir = "$PSScriptRoot/app",
    [string]$Manifest = "$PSScriptRoot/app/k8s/deployment.yaml",
    [string]$Tag = 'lab09-app:ci'
)
. "$PSScriptRoot/../_lib.ps1"
$AppDir = (Resolve-Path $AppDir).Path

function Invoke-Stage([string]$Name, [scriptblock]$Body) {
    Write-Step "STAGE: $Name"
    & $Body
    if ($LASTEXITCODE -ne 0) {
        Write-Host "PIPELINE FAILED at stage '$Name'" -ForegroundColor Red
        exit 1
    }
    Pass $Name
}

Push-Location $AppDir
try {
    Invoke-Stage 'secret scan' { Invoke-Trivy fs --scanners secret --exit-code 1 --quiet . }
    Invoke-Stage 'IaC scan' { Invoke-Trivy config --severity 'HIGH,CRITICAL' --exit-code 1 --quiet . }
} finally { Pop-Location }

Invoke-Stage 'kyverno policies' {
    $m = Resolve-Path $Manifest
    docker run --rm -v "$(Join-Path $PSScriptRoot policies):/policies" -v "$(Split-Path $m):/manifests" `
        $script:KyvernoCli apply /policies --resource "/manifests/$(Split-Path $m -Leaf)"
}
Invoke-Stage 'build' { docker build -q -t $Tag $AppDir | Out-Null }
Invoke-Stage 'CVE gate' { Invoke-Trivy image --severity 'HIGH,CRITICAL' --ignore-unfixed --exit-code 1 --quiet $Tag }
Invoke-Stage 'SBOM' {
    Invoke-Trivy image --format cyclonedx --quiet $Tag | Set-Content -Encoding utf8 "$PSScriptRoot/sbom.cdx.json"
    $c = (Get-Content "$PSScriptRoot/sbom.cdx.json" -Raw | ConvertFrom-Json).components.Count
    Info "SBOM: $c компонентов -> sbom.cdx.json"
}
Write-Host "`nPIPELINE PASSED (push/sign - только в GitHub, см. ci.yml)" -ForegroundColor Green
exit 0
