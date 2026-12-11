# Lab 02: харденинг манифестов (securityContext)

**Тема:** IaC-сканирование, принцип наименьших привилегий для подов.

## Легенда
`start/deployment.yaml` - nginx, которому дали ВСЁ: privileged, hostPID, hostNetwork,
весь диск ноды в `/host`, пароль в открытом виде. Из такого пода выход на ноду - одна команда:
```powershell
kubectl create ns lab02; kubectl -n lab02 apply -f start/deployment.yaml
kubectl -n lab02 exec -it deploy/web -- chroot /host sh    # ты root на НОДЕ. Не делай так в проде :)
```

## Задание
Перепиши `start/deployment.yaml`, чтобы `.\verify.ps1` был зелёным:
1. Без `privileged`, `hostPID`, `hostNetwork`, `hostPath`.
2. `runAsNonRoot`, `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`,
   `readOnlyRootFilesystem: true`, `seccompProfile: RuntimeDefault`.
3. Конкретный тег образа вместо `latest` (а лучше digest `@sha256:...`).
4. `resources.requests/limits`.
5. Пароль через `Secret` + `secretKeyRef`.
6. Сервис-аккаунт без автомонтирования токена (поду не нужен доступ к API).
7. **И оно должно реально работать** - это самое сложное. Обычный `nginx` от root
   не взлетит с такими ограничениями: ищи образ, который умеет жить без root,
   и разберись, куда nginx хочет писать при read-only FS.

## Полезное
```powershell
. ..\_lib.ps1
Invoke-Trivy config start/                 # что не так и почему (ID проверок KSV-xxx)
kubectl -n lab02 logs deploy/web           # почему под падает
kubectl -n lab02 describe pod -l app=web
```

## Вопросы
- Почему `runAsNonRoot` без конкретного `runAsUser` может не пустить под?
- Что даёт `seccompProfile: RuntimeDefault`, и какие syscalls он режет?
- Чем опасен смонтированный токен ServiceAccount, если под взломают?


## Как выглядит проверка

Реальный прогон `verify.ps1`: слева `start`, справа `solution`.

![verify.ps1: start vs solution](../../docs/img/term-02-manifest-hardening.png)

В `start` deployment **поднимается**, и в этом подвох: «работает» не значит «безопасно». Trivy режет мисконфиги (privileged, hostPID, hostPath...), а пароль лежит открытым текстом в env. Эталон проходит Trivy и при этом реально стартует с read-only FS и non-root.

Эталон: `solution/` (`.\verify.ps1 -Dir solution`).
