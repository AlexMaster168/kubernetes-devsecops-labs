# Lab 03: Pod Security Admission

**Тема:** встроенный в k8s admission-контроллер (замена удалённой PodSecurityPolicy).
Ничего ставить не надо, всё работает на лейблах namespace.

## Теория за 30 секунд
Три профиля: `privileged` (всё можно) < `baseline` (без явной дичи: privileged, hostPath, hostNetwork...)
< `restricted` (non-root, drop ALL, seccomp...). Три режима: `enforce` (отклонить), `warn` (предупредить
в kubectl), `audit` (записать в audit log). Лейбл: `pod-security.kubernetes.io/<режим>: <профиль>`.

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
