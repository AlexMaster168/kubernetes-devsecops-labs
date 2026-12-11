# Lab 04: Kyverno - policy as code

**Тема:** admission-политики под требования конкретной компании (PSA так не умеет).

## Подготовка
```powershell
.\install-kyverno.ps1
kubectl -n kyverno get pods
```

## Как политики обрабатывают запрос

![Kyverno: мутация, затем валидация; какой bad-под какой политикой отклоняется](../../docs/img/diagram-04-kyverno-policies.png)

Как читать схему: запрос на создание пода в `lab04` сначала проходит **MutatingPolicy** (она дописывает
seccomp, если его нет), потом все **ValidatingPolicy**. Под создаётся, только если каждая политика вернула
`true`. Справа — тестовые поды из `tests/`: каждый нарушает ровно одно правило и отклоняется ровно своей
политикой. Блок autogen показывает, что те же правила автоматически применяются к Deployment и прочим
контроллерам: плохой Deployment отклоняется сразу, а не тихо висит с нулём подов.

## Как это работает
- **Kyverno — это admission webhook.** kube-apiserver на каждый подходящий запрос шлёт объект в
  `kyverno-admission-controller`, тот вычисляет политики и отвечает «пустить / не пустить / вот патч».
- **CEL** (Common Expression Language) — маленький язык выражений без циклов и побочных эффектов,
  поэтому вычисляется быстро и предсказуемо. В выражении доступны `object` (что создают),
  `oldObject` (что было), `request` (кто и что делает). Тот же CEL использует встроенный в k8s
  `ValidatingAdmissionPolicy`, так что навык переносится.
- **`matchConstraints`** решает, на какие ресурсы и namespace политика вообще смотрит.
  Здесь только `lab04`: политика без фильтра по namespace легко уронит kube-system.
- **Мутация раньше валидации.** Поэтому mutate-политика может «починить» под (добавить seccomp)
  до того, как его проверят валидаторы и PSA.
- **`validationActions`**: `Deny` отклоняет, `Audit` только пишет в PolicyReport. На живом кластере
  политику раскатывают в `Audit`, смотрят отчёты, чинят нарушителей, потом переключают в `Deny`.
- **Отказоустойчивость.** Если Kyverno лежит, apiserver поступает по `failurePolicy` вебхука:
  `Fail` — не пускает ничего (безопасно, но кластер встал), `Ignore` — пускает всё (живо, но без защиты).

## Задание
В `start/` лежит готовый пример `disallow-latest-tag.yaml`, остальные политики - заглушки. Допиши:

| Файл | Что делает | Тип |
|---|---|---|
| `require-requests-limits.yaml` | требует `requests.cpu`, `requests.memory`, `limits.memory` | validate |
| `require-team-label.yaml` | требует лейбл `team` на поде | validate |
| `restrict-image-registries.yaml` | только `docker.io/library/*` и `ghcr.io/kyverno/*` | validate |
| `add-default-seccomp.yaml` | если seccomp не задан, ставит `RuntimeDefault` | **mutate** |

Все политики действуют только на namespace `lab04`, чтобы не уронить системные поды.

`.\verify.ps1` прогонит `tests/*.yaml`: `good-*` должны пройти, `bad-*` нет (каждый нарушает ровно одно правило).

## Kyverno 1.20 = только CEL
Старые `kyverno.io/v1 ClusterPolicy` (с `pattern:` и `?*`) в Kyverno 1.20 **удалены**: кластер
откажется их создавать. Пишем на `policies.kyverno.io/v1`: `ValidatingPolicy` / `MutatingPolicy`,
условия на [CEL](https://kubernetes.io/docs/reference/using-api/cel/), том же языке, что у встроенного
`ValidatingAdmissionPolicy` в k8s. Если найдёшь в интернете пример с `pattern:`, это устаревший формат.

Шпаргалка по CEL:
```
object.spec.containers.all(c, <условие>)            # для каждого контейнера
c.image.endsWith(':latest')   c.image.startsWith('docker.io/')   c.image.matches('regex')
object.metadata.?labels.orValue({}).?team.orValue('') != ''      # безопасный доступ к необязательным полям
'cpu' in c.?resources.?requests.orValue({})                    # есть ли ключ в map
```
`autogen.podControllers.controllers: [deployments, ...]`: Kyverno сам перепишет `object.spec` в
`object.spec.template.spec` и будет резать Deployment сразу, а не его поды потом.

## Полезное
```powershell
kubectl get vpol,mpol                              # READY должен быть true
kubectl apply --dry-run=server -n lab04 -f tests/bad-no-team.yaml    # текст ошибки
kubectl get vpol disallow-latest-tag -o jsonpath='{.status.autogen}'  # что нагенерил autogen
kubectl get policyreport -A                        # background-скан уже существующих ресурсов

# Kyverno CLI - тестировать политики БЕЗ кластера (то же самое потом сделаем в CI, лаба 09):
docker run --rm -v "${PWD}:/work" -w /work ghcr.io/kyverno/kyverno-cli:v1.20.0 apply solution/ --resource tests/bad-latest.yaml
```
Доки: https://kyverno.io/docs/policy-types/validating-policy/ , https://kyverno.io/docs/policy-types/mutating-policy/

## Вопросы
- `validationActions: [Audit]` vs `[Deny]`: как раскатывать политики на живой кластер, ничего не сломав?
- Почему `busybox:1.37` (без реджистри) отклоняется, хотя это тот же образ? Чем опасны короткие имена?
- Что будет с кластером, если под Kyverno упадёт? Погугли `failurePolicy` у webhook.


## Как выглядит проверка

Реальный прогон `verify.ps1`: слева `start`, справа `solution`.

![verify.ps1: start vs solution](../../docs/img/term-04-kyverno-policies.png)

В `start` уже работает готовая политика про `:latest`: `bad-latest` и `bad-no-tag` отклонены, и Deployment с `latest` тоже. Остальные bad-поды проходят, а seccomp не подставляется: это твоя часть. В эталоне каждый bad-под режется **ровно своей** политикой со своим сообщением (проверено отдельно), а `good-pod` проходит и получает `seccompProfile: RuntimeDefault`.

Эталон: `solution/`.
