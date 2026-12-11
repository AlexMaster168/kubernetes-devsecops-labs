# Lab 05: подпись образов (cosign) и проверка подписи в кластере

**Тема:** supply chain. Сканер (лаба 01) говорит «образ норм», а подпись доказывает,
что в прод едет **именно тот** образ, который прошёл CI, а не подменённый в реджистри.


## Как подпись защищает от подмены образа

![Как подпись защищает от подмены образа](../../docs/img/diagram-05-signing.png)

Как читать схему: CI собирает образ и подписывает его **digest** (хэш содержимого) приватным ключом.
Подпись лежит в том же registry рядом с образом. Когда кто-то подменяет образ под тем же тегом, у подмены
другой digest, а подписи под ним нет. Kyverno в кластере проверяет подпись публичным ключом до создания пода
и отклоняет подмену.

## Как это работает
- **Тег — изменяемый указатель**, digest `sha256:...` — неизменяемый хэш манифеста образа. Подписывать
  и деплоить надо по digest: тег `1.0` завтра может указывать на другой образ, а digest — никогда.
- **cosign** считает подпись над digest и кладёт её в registry отдельным артефактом
  (`sha256-<digest>.sig`). Отдельный сервер для подписей не нужен, хватит того же registry.
- **Ключ или keyless.** С ключом: приватный ключ хранится в секретах CI, публичный раздаётся проверяющим.
  Keyless (лаба 09): CI получает OIDC-токен GitHub, Fulcio выдаёт короткоживущий сертификат на identity
  workflow, подпись пишется в публичный журнал Rekor. Проверяют уже не ключ, а «подписано workflow X из репо Y».
- **Проверка в кластере.** `ImageValidatingPolicy` при создании пода идёт в registry, достаёт подпись,
  проверяет её публичным ключом и (с `mutateDigest`) переписывает тег в поде на digest. Так под гарантированно
  запустит ровно тот образ, подпись которого проверена.

## Часть A: подписать свой образ (нужен только Docker)
Работай из папки лабы. Шаги (команды собери сам, подсказки ниже):
1. Docker-сеть `lab05` и в ней registry `lab05-registry` (`registry:2`), порт `5001` наружу.
2. Собери образ из `..\01-image-scan\solution`, запушь как `localhost:5001/lab05-app:1.0`.
3. `cosign generate-key-pair`: получишь `cosign.key` (приватный) и `cosign.pub`. Приватный добавь в `.gitignore`.
4. Подпиши образ **по digest** (`lab05-registry:5000/lab05-app@sha256:...`), а не по тегу.
5. Проверь подпись через `cosign verify`.

```powershell
. ..\_lib.ps1
function Invoke-Cosign { docker run --rm --network lab05 -e COSIGN_PASSWORD='' -v "${PWD}:/keys" -w /keys $script:CosignImage @args }
Invoke-Cosign generate-key-pair
docker inspect -f '{{index .RepoDigests 0}}' localhost:5001/lab05-app:1.0     # digest
# sign:   --key cosign.key --tlog-upload=false --allow-http-registry --allow-insecure-registry
# verify: --key cosign.pub --insecure-ignore-tlog --allow-http-registry --allow-insecure-registry
```
> `--tlog-upload=false`: **не** публикуем подпись в публичный Rekor. Учебные подписи туда не нужны,
> а запись в transparency log удалить нельзя. В реальном CI как раз наоборот: keyless + Rekor (лаба 09).

Проверка части A: `.\verify.ps1 -SkipCluster`. Скрипт заодно попытается подсунуть неподписанный образ.

## Часть B: Kyverno не пускает неподписанное (нужны кластер + Kyverno из лабы 04)
Допиши `start/verify-images.yaml`. Тестовые образы Kyverno:
`ghcr.io/kyverno/test-verify-image:signed` / `:unsigned`, подписаны ключом:
```
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE8nXRh950IZbRj8Ra/N9sbqOPZrfM
5/KAQN0/KjHcorm/J5yctVd7iEcnessRQjU917hmKO6JWVGHpDguIyakZA==
-----END PUBLIC KEY-----
```
Это `ImageValidatingPolicy` (Kyverno 1.20+, CEL): `attestors` с ключом cosign, `matchImageReferences`,
функция `verifyImageSignatures()` в `validations`. Требования: неподписанный отклонить, подписанный
пустить, тег в поде заменить на digest (`validationConfigurations.mutateDigest`).
Доки: https://kyverno.io/docs/policy-types/image-validating-policy/

Полная проверка: `.\verify.ps1`.

> Почему в части B не наш собственный образ? Kyverno ходит в registry **из пода в кластере**, а наш
> HTTP-registry на хосте ему недоступен без возни с insecure-registries. Механика та же самая.

## Вопросы
- Почему подписывать и деплоить надо по digest, а не по тегу?
- Keyless (OIDC + Fulcio + Rekor) vs ключ в секретах CI: плюсы и минусы.
- Подпись говорит, **кто** собрал образ. А как доказать, **что** в нём и **как** собрано? (SBOM-аттестации, SLSA provenance)


## Как выглядит проверка

Реальный прогон `verify.ps1`: слева `start`, справа `solution`.

![verify.ps1: start vs solution](../../docs/img/term-05-image-signing.png)

Часть A (cosign) в обоих прогонах зелёная, потому что перед прогоном отработал `solution/sign.ps1`. Разница в части B: с заглушкой из `start` Kyverno отклоняет **даже подписанный** образ (ключ `TODO` невалиден), а тег не меняется на digest. Эталонная `ImageValidatingPolicy` пускает `:signed`, режет `:unsigned` и подменяет тег на `@sha256:...`.

Эталон: `solution/sign.ps1` + `solution/verify-images.yaml`.
