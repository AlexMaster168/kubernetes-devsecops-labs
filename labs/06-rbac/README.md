# Lab 06: RBAC и least privilege

**Тема:** CI-пайплайну дали `cluster-admin`, «чтоб работало». Токен CI утёк = весь кластер чужой.


## Было и стало

![Было и стало](../../docs/img/diagram-06-rbac.png)

Как читать схему: сверху `start` — сервис-аккаунт CI привязан к `cluster-admin` через ClusterRoleBinding,
то есть может всё во всём кластере. Снизу эталон: RoleBinding в одном namespace и Role со списком конкретных
прав. Зелёное CI нужно для деплоя, серое отрезано, хотя «ну может пригодится».

## Как это работает
- **RBAC отвечает на вопрос «может ли субъект X сделать verb над resource в namespace N».**
  Субъект — User, Group или ServiceAccount. Права описывают `Role` (в namespace) и `ClusterRole` (на весь
  кластер), а привязывают `RoleBinding` / `ClusterRoleBinding`.
- **Права только разрешающие.** Запретов нет: чего не разрешил — того нельзя. Поэтому least privilege —
  это просто перечисление нужного, без `'*'`.
- **Неочевидные эскалации.** `create pods` = прочитать любой Secret namespace (смонтировал его в свой под).
  `pods/exec` = шелл в чужом поде со всеми его токенами. `create rolebindings` + verb `bind` = выдать себе
  любую роль. `get secrets` в kube-system = почти cluster-admin.
- **ClusterRole + RoleBinding** — нормальный приём: шаблон прав один на кластер, а действует только
  в namespace биндинга.
- **Проверка без угадывания**: `kubectl auth can-i <verb> <resource> --as=system:serviceaccount:<ns>:<sa>` —
  именно её `verify.ps1` гоняет по матрице из 15 случаев.

## Задание
Перепиши `start/rbac.yaml`: сервис-аккаунт `ci-deployer` в `lab06` должен уметь **только деплоить в свой namespace**:
- ✅ create/update/patch Deployments, Services, ConfigMaps в `lab06`
- ✅ смотреть поды и их логи в `lab06` (`rollout status`, дебаг)
- ❌ читать Secrets, exec в поды, создавать голые поды
- ❌ раздавать права (RoleBinding): это эскалация привилегий
- ❌ что-либо в `lab06-other` или на уровне кластера (nodes, namespaces, ClusterRoleBinding)
- ❌ никаких `'*'` в правилах

`.\verify.ps1` прогонит 15 проверок `kubectl auth can-i --as=...`.

## Полезное
```powershell
kubectl auth can-i --list --as=system:serviceaccount:lab06:ci-deployer -n lab06
kubectl api-resources -o wide          # имена ресурсов, группы, verbs
# кто в кластере имеет cluster-admin? (аудит)
kubectl get clusterrolebindings -o json | ConvertFrom-Json | % items | ? { $_.roleRef.name -eq 'cluster-admin' } | % { $_.metadata.name }
```

## Вопросы
- Почему `create pods` в namespace почти равно «читать все секреты namespace»? (подсказка: смонтировать Secret в свой под)
- Почему право `create rolebindings` опасно, и что делают verbs `escalate` и `bind`?
- Что лучше для CI: долгоживущий токен SA или OIDC / `kubectl create token --duration`?


## Как выглядит проверка

Реальный прогон `verify.ps1`: слева `start`, справа `solution`.

![verify.ps1: start vs solution](../../docs/img/term-06-rbac.png)

С `cluster-admin` сервис-аккаунт CI может всё: читать секреты, exec в поды, удалять namespace, раздавать себе права. Зелёные строки в `start` — то, что CI и должен уметь. Эталон оставляет только их: 17/17.

Эталон: `solution/`.
