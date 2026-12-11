# Lab 03: Pod Security Admission

**Тема:** встроенный в k8s admission-контроллер (замена удалённой PodSecurityPolicy).
Ничего ставить не надо, всё работает на лейблах namespace.

## Теория за 30 секунд
Три профиля: `privileged` (всё можно) < `baseline` (без явной дичи: privileged, hostPath, hostNetwork...)
< `restricted` (non-root, drop ALL, seccomp...). Три режима: `enforce` (отклонить), `warn` (предупредить
в kubectl), `audit` (записать в audit log). Лейбл: `pod-security.kubernetes.io/<режим>: <профиль>`.

## Что пройдёт, а что нет

![Профили PSA и результат для тестовых подов в двух namespace](../../docs/img/diagram-03-psa-levels.png)

Как читать схему: сверху три профиля Pod Security Standards, каждый следующий строже. Ниже — два namespace
из задания и что случится с каждым из трёх тестовых подов из `tests/`. Красный — API-сервер отказал,
жёлтый — под создан, но `kubectl` выдал предупреждение и событие ушло в audit log, зелёный — создан молча.

## Как это работает
- **Admission** — этап, когда объект уже прошёл аутентификацию и RBAC, но ещё не записан в etcd.
  PSA встроен прямо в kube-apiserver (с 1.25 в GA), ни вебхуков, ни подов ставить не надо.
- **Профили** описаны в стандарте Pod Security Standards. `baseline` запрещает известные пути побега
  (privileged, host-namespaces, hostPath, опасные capabilities). `restricted` дополнительно требует
  «правильной гигиены»: non-root, `drop: [ALL]`, seccomp, `allowPrivilegeEscalation: false`.
- **Режимы независимы**, их можно сочетать на одном namespace: `enforce` отклоняет, `warn` возвращает
  предупреждение клиенту, `audit` пишет аннотацию в audit log. Отсюда безопасная раскатка:
  сначала `warn`+`audit: restricted` — смотришь, что сломается, чинишь, потом включаешь `enforce`.
- **Версия профиля**: лейбл `...-version: v1.36` фиксирует правила. Без него берётся `latest`,
  и после апгрейда кластера профиль может стать строже сам по себе.
- **Ограничение PSA**: он проверяет только поля пода из фиксированного списка. Ни тег образа, ни реджистри,
  ни лейблы, ни подпись он не видит — за этим лаба 04.

## Задание
Допиши лейблы в `start/namespaces.yaml`:
1. `lab03`: новые сервисы, **отклоняем** всё, что не `restricted`.
2. `lab03-legacy`: старьё, которое пока нельзя сломать. **Отклоняем** только то, что хуже `baseline`,
   а про `restricted` **предупреждаем** (и пишем в audit), чтобы команда видела, что чинить.

`.\verify.ps1` прогонит 3 тестовых пода из `tests/` через оба namespace и сверит, кого пустили.

## Подводные камни (проверь руками)
```powershell
# PSA проверяет ПОДЫ. Deployment создастся, но его поды - нет. Найди, где видно ошибку:
kubectl -n lab03 create deployment bad --image=busybox:1.37 -- sleep 3600
kubectl -n lab03 get deploy,rs,pods
kubectl -n lab03 describe rs -l app=bad          # вот тут

# Перед тем как включать enforce на живом ns - посмотри, что сломается:
kubectl label --dry-run=server --overwrite ns default pod-security.kubernetes.io/enforce=restricted
```

## Вопросы
- Почему PSA недостаточно и в лабе 04 ставим Kyverno? (подсказка: теги образов, лейблы, реджистри, подписи)
- Что будет с уже запущенными подами, если повесить `enforce` на namespace?


## Как выглядит проверка

Реальный прогон `verify.ps1`: слева `start`, справа `solution`.

![verify.ps1: start vs solution](../../docs/img/term-03-pod-security-admission.png)

Без лейблов на namespace PSA молчит: privileged-под спокойно проходит в оба namespace. С лейблами `lab03` (restricted) режет и privileged, и root, а `lab03-legacy` (baseline + warn) пускает root-под, но с warning про restricted. Это и есть мягкая миграция.

Эталон: `solution/`.
