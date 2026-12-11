# Kubernetes DevSecOps: практикум

[![labs](https://github.com/AlexMaster168/kubernetes-devsecops-labs/actions/workflows/labs.yml/badge.svg)](https://github.com/AlexMaster168/kubernetes-devsecops-labs/actions/workflows/labs.yml)

9 лаб от образа до рантайма. В каждой: `README.md` с заданием, `start/` (сломанное, чинишь ты),
`solution/` (эталон, не подглядывай раньше времени), `verify.ps1` (проверка: зелёное/красное).
Работает на **Windows** (Windows PowerShell 5.1 / PowerShell 7) и **Linux** (PowerShell 7).

```powershell
# Windows
cd labs\01-image-scan
.\verify.ps1                 # проверить свою работу в start/
.\verify.ps1 -Dir solution   # посмотреть, как выглядит "зелёное"
```
```bash
# Linux
cd labs/01-image-scan
pwsh ./verify.ps1
pwsh ./verify.ps1 -Dir solution
```

## Карта: где какая защита

![Карта DevSecOps: сборка, admission, рантайм](docs/img/diagram-00-overview.png)

Три рубежа:
1. **Shift-left (сборка):** дыры ловим до того, как образ куда-то уехал. Это дешевле всего.
2. **Admission (вход в кластер):** даже если CI обошли, кластер сам не пустит плохой под.
3. **Рантайм:** если что-то всё-таки запустилось, ограничиваем радиус поражения (RBAC, сеть)
   и замечаем атаку (Falco).

## Маршрут

| # | Лаба | Тема | Нужно |
|---|---|---|---|
| 01 | [image-scan](labs/01-image-scan) | Trivy: CVE, секреты, мисконфиги Dockerfile; multi-stage, non-root | Docker |
| 02 | [manifest-hardening](labs/02-manifest-hardening) | securityContext, Secrets, read-only FS | кластер |
| 03 | [pod-security-admission](labs/03-pod-security-admission) | PSA: baseline/restricted, enforce/warn/audit | кластер |
| 04 | [kyverno-policies](labs/04-kyverno-policies) | policy as code на CEL: ValidatingPolicy + MutatingPolicy | кластер + Kyverno |
| 05 | [image-signing](labs/05-image-signing) | cosign, подпись по digest, ImageValidatingPolicy | Docker (+ кластер) |
| 06 | [rbac](labs/06-rbac) | least privilege для CI, `auth can-i` | кластер |
| 07 | [network-policies](labs/07-network-policies) | default deny, микросегментация | кластер с CNI, который умеет NetworkPolicy |
| 08 | [falco-runtime](labs/08-falco-runtime) | детект атак через eBPF, свои правила | кластер + Falco |
| 09 | [ci-pipeline](labs/09-ci-pipeline) | GitHub Actions: гейты + безопасность самого CI | Docker |

## Что проверяют verify-скрипты

![Доля пройденных проверок: start vs solution по всем лабам](docs/img/chart-checks.png)

Реальный прогон 2026-12-11: Docker Desktop, k8s 1.36.1 (kind, 1 нода), Kyverno 1.20.0, Falco 0.45.2, Trivy 0.58.1.

| Лаба | start: пройдено / всего | solution: пройдено / всего |
|---|---|---|
| 01 image scan | 2 / 8 | 8 / 8 |
| 02 manifest hardening | 1 / 3 | 3 / 3 |
| 03 Pod Security Admission | 2 / 6 | 6 / 6 |
| 04 Kyverno policies | 11 / 16 | 16 / 16 |
| 05 image signing | 7 / 9 | 9 / 9 |
| 06 RBAC | 6 / 17 | 17 / 17 |
| 07 NetworkPolicy | 5 / 11 | 11 / 11 |
| 08 Falco runtime | 2 / 4 | 4 / 4 |
| 09 CI pipeline | 0 / 15 | 17 / 17 |

В `start` часть проверок зелёная специально: это то, что уже работает (приложение отвечает, DNS ходит,
пример-политика дана), и ломать это нельзя. У лабы 09 в `start` 15 проверок, а не 17: аудит `ci.yml`
идёт без локального прогона пайплайна (`-SkipPipeline`).

## Как запрос проходит admission (лабы 03-05)

![Последовательность admission: mutating, PSA, validating, etcd](docs/img/diagram-03-admission-flow.png)

Порядок важен: сначала **мутация** (Kyverno подставит `seccompProfile`), потом **проверки**.
Поэтому mutate-политика может «починить» под до того, как PSA его отклонит.

## Схемы всех лаб
Клик по схеме открывает лабу, там она в полный размер и с разбором «как читать».

| | |
|---|---|
| **01** Dockerfile до/после<br/><a href="labs/01-image-scan"><img src="docs/img/diagram-01-image-hardening.png" width="420"></a> | **02** Пути атаки из пода и чем закрыты<br/><a href="labs/02-manifest-hardening"><img src="docs/img/diagram-02-manifest-hardening.png" width="420"></a> |
| **03** PSA: профили и результат по namespace<br/><a href="labs/03-pod-security-admission"><img src="docs/img/diagram-03-psa-levels.png" width="420"></a> | **04** Kyverno: мутация → валидация<br/><a href="labs/04-kyverno-policies"><img src="docs/img/diagram-04-kyverno-policies.png" width="420"></a> |
| **05** Подпись против подмены образа<br/><a href="labs/05-image-signing"><img src="docs/img/diagram-05-signing.png" width="420"></a> | **06** RBAC: было и стало<br/><a href="labs/06-rbac"><img src="docs/img/diagram-06-rbac.png" width="420"></a> |
| **07** Матрица сетевого трафика<br/><a href="labs/07-network-policies"><img src="docs/img/diagram-07-network.png" width="420"></a> | **08** Как Falco видит атаку<br/><a href="labs/08-falco-runtime"><img src="docs/img/diagram-08-falco.png" width="420"></a> |
| **09** Пайплайн с гейтами<br/><a href="labs/09-ci-pipeline"><img src="docs/img/diagram-09-pipeline.png" width="420"></a> | |

## Подготовка

### Windows
1. **Docker Desktop** → Settings → **Kubernetes** → Enable Kubernetes.
   Если есть выбор *provisioning method*, бери **kind**: его CNI (kindnet) применяет NetworkPolicy (лаба 07).
   RAM для Docker лучше ≥ 6 GB (Kyverno + Falco).
2. `.\setup\check-env.ps1`: проверит docker, kubectl, helm и кластер.
3. Helm ставится через `winget install Helm.Helm`. **Открой новый терминал**, иначе PATH старый и `helm` не найдётся.
4. Сканеры (Trivy, cosign, Kyverno CLI) запускаются в контейнерах, ставить их не надо.
   Версии закреплены в [labs/_lib.ps1](labs/_lib.ps1).

### Linux
1. Docker Engine (пользователь в группе `docker`), [PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-linux)
   (`pwsh`), `kubectl`, `helm`, [kind](https://kind.sigs.k8s.io/).
2. Кластер: `kind create cluster --name labs`. kindnet применяет NetworkPolicy, лаба 07 работает как есть.
   Для Falco (лаба 08) нужно ядро ≥ 5.8 с BTF: modern eBPF без модуля ядра.
3. `pwsh ./setup/check-env.ps1`.

## CI
[.github/workflows/labs.yml](.github/workflows/labs.yml) на каждый push:

| Джоб | Что делает |
|---|---|
| `hygiene` | actionlint, Trivy secret scan репозитория (кроме нарочно «дырявого» `labs/01-image-scan/start`), парсинг и BOM всех `.ps1` в PowerShell 7 |
| `windows (powershell / pwsh)` | все скрипты парсятся в Windows PowerShell 5.1 и PowerShell 7; аудит workflow из лабы 09 |
| `lab NN-*` | 9 параллельных джобов на Ubuntu с kind-кластером: **solution обязан пройти (exit 0), start обязан упасть на проверках (exit 1)**. Так CI ловит и сломанный эталон, и случайно «починенное» задание |

На Windows-раннерах GitHub Docker умеет только Windows-контейнеры, поэтому кластерные лабы в CI
идут на Linux. Локально на Windows они проверены на Docker Desktop (kind).

Все actions закреплены по commit SHA, у токена только `contents: read`, checkout без `persist-credentials`.

## Грабли, на которые уже наступили (чтобы ты не наступал)
- **Kyverno 1.20 удалил `ClusterPolicy`** (`kyverno.io/v1`, синтаксис `pattern:`). Кластер вернёт
  `no longer accepts create or update requests`. Всё в лабах переписано на CEL (`policies.kyverno.io/v1`).
  Примеры с `pattern:` из интернета устарели.
- **`reg.kyverno.io` не тянется из kind-ноды** Docker Desktop (`short read: expected 1494 bytes`),
  хотя с хоста тянется. Поэтому `install-kyverno.ps1` берёт те же образы с `ghcr.io`.
- **Failed helm-релиз Kyverno** висит на pre-delete хуках. Установщик сам сносит его с `--no-hooks`.
- **PowerShell 5.1 и кириллица**: `.ps1` должны быть в UTF-8 **с BOM**, иначе скрипт не распарсится.

## Уборка
```powershell
.\setup\reset.ps1          # снести namespace'ы, политики, registry и ключи лаб
.\setup\reset.ps1 -Full    # + удалить Kyverno и Falco
```

## Картинки в README
Скриншоты терминала сняты с **реального** вывода `verify.ps1`, а не нарисованы. Пересобрать всё:
```powershell
.\docs\_build\collect-runs.ps1     # прогнать все лабы (start + solution) -> docs/runs/*.log, потом рендер
python docs\_build\render_docs.py  # только перерисовать из готовых логов
```
Исходники схем: [docs/diagrams/](docs/diagrams) (Mermaid, правь `.mmd` и перерендери).
