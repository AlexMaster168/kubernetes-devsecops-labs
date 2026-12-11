# Lab 08: Falco - детект атак в рантайме

**Тема:** всё предыдущее - это профилактика. Falco ловит то, что всё-таки произошло:
шелл в контейнере, чтение секретов, сетевые утилиты, через eBPF прямо из syscalls ядра.


## Как Falco видит атаку

![Как Falco видит атаку](../../docs/img/diagram-08-falco.png)

Как читать схему: процесс внутри пода делает системные вызовы (`execve` — запуск программы,
`openat` — открытие файла). eBPF-программа Falco, загруженная в ядро, видит каждый такой вызов вместе
с контекстом: какой контейнер, под, namespace, командная строка. Falco сверяет события с правилами и пишет
алерт в JSON. Жёлтое — Warning, красное — Critical.

## Как это работает
- **Источник правды — ядро.** Подделать или спрятать syscall от eBPF-пробы из контейнера нельзя, поэтому
  Falco видит атаку, даже если атакующий почистил логи приложения.
- **modern eBPF** — драйвер, встроенный в бинарь Falco (CO-RE). Ни модуль ядра, ни заголовки не нужны,
  достаточно ядра ≥ 5.8 с BTF. Работает и в kind на Docker Desktop, и на раннерах GitHub.
- **Правило** = `condition` (фильтр по полям события) + `output` (текст алерта) + `priority`.
  Повторно используемые куски выносят в `macro` (условия) и `list` (наборы значений).
  Пример: `spawned_process and container and proc.name in (lab08_network_tools)`.
- **Поля**: `proc.name`, `proc.cmdline`, `fd.name` (путь открытого файла), `container.id`,
  `k8s.ns.name`, `k8s.pod.name`. Полный список: `falco --list`.
- **Детект, а не блок.** Falco только сообщает. Реакцию (убить под, изолировать сетью, разбудить дежурного)
  строят поверх: falcosidekick → Slack/Loki/SIEM, Falco Talon или свой контроллер.
- **Шум.** Правило, которое срабатывает каждую минуту, перестают читать. Сужай `condition`
  (namespace, образ, родительский процесс) и добавляй `exceptions` вместо отключения правила.

## Подготовка
```powershell
.\install-falco.ps1     # ставит Falco (modern_ebpf) с твоими правилами из start/custom-rules.yaml
kubectl -n falco logs ds/falco -c falco -f     # смотреть алерты в реальном времени (JSON)

# то же, но читаемо: приоритет, правило, текст
kubectl -n falco logs ds/falco -c falco -f | ? { $_ -like '{*' } | % { $a = $_ | ConvertFrom-Json; "[$($a.priority)] $($a.rule): $($a.output)" }
```
Алерты в JSON (`json_output=true`), потому что это формат, который потом едет в SIEM / Loki / falcosidekick.

## Часть 1: пощупай встроенные правила
В соседнем окне смотри логи Falco, а тут:
```powershell
kubectl create ns lab08
kubectl -n lab08 run victim --image=busybox:1.37 --restart=Never -- sleep infinity
kubectl -n lab08 exec -it victim -- sh       # -> "Terminal shell in container"
  cat /etc/shadow                             # -> "Read sensitive file untrusted"
```

## Часть 2: свои правила
Напиши в `start/custom-rules.yaml` два правила (namespace `lab08`):
1. **`Lab08 network tool in container`**: в контейнере запущен `wget`/`curl`/`nc`/... (вынеси список в `list`). Priority `WARNING`.
2. **`Lab08 service account token read`**: процесс читает файл из `/var/run/secrets/kubernetes.io/serviceaccount`. Priority `CRITICAL`.

В output выводи команду, под, namespace.

Макросы в помощь: `spawned_process`, `open_read`, `container`. Поля: `proc.name`, `proc.cmdline`, `fd.name`, `k8s.ns.name`, `k8s.pod.name`.

`.\verify.ps1` переустановит Falco с твоими правилами, проведёт «атаку» и проверит алерты.

## Вопросы
- Falco **детектит**, но не блокирует. Куда отправлять алерты (falcosidekick) и как сделать автореакцию: убить под, повесить NetworkPolicy?
- Почему правило про токен SA бесполезно, если в поде `automountServiceAccountToken: false` (лаба 02)? Что лучше?
- Как бороться с ложными срабатываниями, не убивая ценность правила? (`exceptions`, `append`)


## Как выглядит проверка

Реальный прогон `verify.ps1`: слева `start`, справа `solution`.

![verify.ps1: start vs solution](../../docs/img/term-08-falco-runtime.png)

Встроенное правило про `/etc/shadow` срабатывает в обоих случаях. Твоих двух правил в `start` нет, поэтому `wget` и чтение токена SA проходят **незамеченными**, хотя Falco смотрит. В эталоне все три алерта приходят с подом, namespace и командой.

Эталон: `solution/custom-rules.yaml`.
