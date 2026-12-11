# Lab 01: сканирование и харденинг образа

**Тема:** supply chain, shift-left. **Кластер не нужен**, нужен только Docker.


## Что меняется в Dockerfile

![Что меняется в Dockerfile](../../docs/img/diagram-01-image-hardening.png)

## Легенда
Разраб принёс `start/`: Flask-приложение и Dockerfile «как в туториале 2018 года».
До прода оно доехать не должно, пока не пройдёт security gate.

## Что сломано (найди сам, потом сверяйся)
Запусти проверку и почитай вывод Trivy:
```powershell
.\verify.ps1            # проверяет start/
```

## Задание
Почини файлы в `start/` так, чтобы `.\verify.ps1` стал зелёным:
1. Никаких секретов в Dockerfile и ENV (Trivy `secret` scanner).
2. Dockerfile без HIGH/CRITICAL мисконфигов (`trivy config`): USER, HEALTHCHECK, без `ADD` для локальных файлов и т.д.
3. Образ без исправимых HIGH/CRITICAL CVE: свежая база, свежие зависимости.
4. Запуск не от root.
5. Размер < 250 MB: multi-stage, slim/distroless, без curl/vim/netcat в рантайме.
6. Приложение всё ещё работает (`/healthz` отвечает 200).

## Полезные команды
```powershell
. ..\_lib.ps1
Invoke-Trivy image --severity 'HIGH,CRITICAL' lab01-app:start       # что за CVE
Invoke-Trivy image --format cyclonedx --output sbom.json lab01-app:start   # SBOM
Invoke-Trivy config start/Dockerfile
docker history lab01-app:start      # секреты в слоях видны даже после "удаления"!
```

## Вопросы на подумать
- Почему удалить секрет следующим `RUN rm` бесполезно? (подсказка: `docker history`, слои)
- `--ignore-unfixed`: почему мы ломаем билд только на CVE, для которых есть фикс?
- Чем distroless лучше slim, а чем хуже при дебаге?


## Как выглядит проверка

Реальный прогон `verify.ps1`: слева `start`, справа `solution`.

![verify.ps1: start vs solution](../../docs/img/term-01-image-scan.png)

Слева дырявый `start` (6 провалов): Trivy нашёл AWS-ключи и GitHub-токен прямо в ENV и в истории слоёв, мисконфиги Dockerfile, тысячи исправимых CVE, root и 1.5 ГБ. При этом приложение отвечает, сломать его фиксом нельзя. Справа эталон: всё зелёное.

![Lab 01: CVE и размер образа до и после](../../docs/img/chart-lab01-cve.png)

| Severity | start | solution |
|---|---|---|
| CRITICAL | 232 | 0 |
| HIGH | 3 331 | 47 |
| MEDIUM | 9 589 | 56 |
| LOW | 3 344 | 70 |
| UNKNOWN | 249 | 17 |
| **Всего** | **16 745** | **190** |
| Исправимых HIGH/CRITICAL | 2 916 | 0 |
| Размер | 1 500 МБ | 214 МБ |

Обрати внимание на 47 HIGH в эталоне: фикса для них пока нет (`--ignore-unfixed`), поэтому гейт их пропускает. А вот исправимых не осталось ни одной, в том числе тех, что сидели **внутри pip** (vendored urllib3/msgpack). Поэтому pip из рантайма вырезан.

Эталон лежит в `solution/` (`.\verify.ps1 -Dir solution`).
