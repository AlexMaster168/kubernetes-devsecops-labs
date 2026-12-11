# Lab 02: харденинг манифестов (securityContext)

**Тема:** IaC-сканирование, принцип наименьших привилегий для подов.

## Пути атаки и чем они закрыты

![Пути атаки из пода и настройки, которые их закрывают](../../docs/img/diagram-02-manifest-hardening.png)

Как читать схему: каждая строка — одна опасная настройка из `start/deployment.yaml` (слева), что с ней делает
атакующий, который уже получил выполнение кода в nginx (в центре), и какая настройка эталона этот путь закрывает
(справа). Восемь строк — восемь независимых путей. Закрыть надо все: атакующему хватит одного.

## Как это работает
- **Контейнер — не виртуалка.** Это обычный процесс Linux, отгороженный namespaces (что он видит) и cgroups
  (сколько ресурсов ест). Ядро у всех контейнеров и у ноды одно. Каждая host-настройка пода снимает одну
  перегородку: `hostPID` — общие процессы, `hostNetwork` — общая сеть, `hostPath` — общий диск.
- **`privileged: true`** снимает почти всё сразу: все capabilities, доступ ко всем устройствам, без seccomp
  и AppArmor. Из такого пода выход на ноду — дело одной команды.
- **Capabilities** — root, порезанный на ~40 кусков (`NET_ADMIN`, `SYS_ADMIN`, `CHOWN`...). `drop: [ALL]`
  отбирает все. Веб-серверу на порту > 1024 они не нужны.
- **seccomp `RuntimeDefault`** — фильтр системных вызовов от containerd: режет `mount`, `ptrace`,
  `kexec_load`, `unshare` и ещё десятки, через которые обычно и сбегают из контейнера.
- **`readOnlyRootFilesystem`** не даёт докачать и сохранить инструменты атаки или переписать бинарники.
  Приложению, которому надо куда-то писать (nginx пишет кэш и pid), даём только конкретный `emptyDir`.
- **Секреты в env манифеста** лежат в etcd и в git открытым текстом, их видит каждый, у кого есть
  `get deployments`. `Secret` + `secretKeyRef` отделяет право читать конфиг от права читать пароли
  (а в связке с RBAC из лабы 06 — закрывает).
- **Токен ServiceAccount** монтируется в каждый под по умолчанию. Если поду не нужен API кластера, токен —
  просто подарок атакующему.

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
