# Lab 07: NetworkPolicy и zero trust внутри кластера

**Тема:** по умолчанию в k8s **любой под ходит к любому**. Взломали frontend, значит дотянулись до БД напрямую.


## Целевая матрица трафика

![Целевая матрица трафика](../../docs/img/diagram-07-network.png)

## Важно про кластер
NetworkPolicy применяет **CNI**, а не сам k8s. Если CNI их не поддерживает, политики создаются молча
и ничего не режут. `verify.ps1` сначала проверяет это (preflight) и остановится с подсказкой.

## Приложение (`app.yaml`, деплоит verify-скрипт)
```
lab07-attacker/attacker ──X──► backend, db
        │
        └──────► frontend ──► backend ──► db      (всё в namespace lab07, порт 8080)
```

## Задание
Напиши `start/netpol.yaml`, чтобы выполнялась матрица:

| Откуда | Куда | Должно |
|---|---|---|
| frontend | backend | ✅ |
| backend | db | ✅ |
| attacker (другой ns) | frontend | ✅ (публичный) |
| frontend | db | ❌ |
| db | backend | ❌ |
| backend | frontend | ❌ |
| attacker | backend, db | ❌ |
| backend | интернет | ❌ |
| все поды | DNS (kube-dns) | ✅ |

Подход: **default deny** на весь namespace + точечные allow.

## Полезное
```powershell
kubectl apply -f app.yaml
kubectl -n lab07 exec deploy/frontend -- wget -qO- -T 2 http://backend:8080   # ручная проверка
kubectl -n lab07 get netpol
kubectl -n lab07 describe netpol default-deny-all
```

## Вопросы
- Почему после default deny сломалось вообще всё, даже `frontend -> backend`, хотя ingress на backend ты разрешил?
- `namespaceSelector` + `podSelector` в одном элементе `from` vs в двух разных: в чём разница? (классическая ловушка)
- Чего NetworkPolicy не умеют (L7, FQDN, логирование) и что для этого берут? (Cilium, service mesh)


## Как выглядит проверка

Реальный прогон `verify.ps1`: слева `start`, справа `solution`.

![verify.ps1: start vs solution](../../docs/img/term-07-network-policies.png)

Сначала preflight: kindnet в Docker Desktop (kind-режим) **реально применяет** политики. Без политик (`start`) ходит всё: attacker из чужого namespace достаёт backend и db, backend ходит в интернет. С эталоном остаются только стрелки со схемы, а DNS продолжает работать.

Эталон: `solution/`.
