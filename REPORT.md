# Отчёт о сквозном пайплайне

[Условие](https://github.com/vladoky/pipeline-lab-students) · [CI](.github/workflows/ci.yml) · [Образы GHCR](https://github.com/users/MaestroEvgeniyPonasenkov/packages/container/package/pipeline-lab) · [Файл деплоя](docker-compose.deploy.yml)

## Занятие 1. От коммита до контейнера

| Этап | Результат | Подтверждение |
|---|---|---|
| Первый push | В открытом репозитории появились Flask и три теста | [Первый коммит](docs/initial.png) |
| Проверка кода | Локально и [в Actions](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50037081480) прошли Ruff и все три теста | [Прогон №1](docs/lint.png) |
| Исходный образ | На Python 3.8 сканер нашёл 9 CRITICAL и [вернул код 1](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50037204723) | [Остановка сборки](docs/old-scan.png) · [Таблица Trivy](docs/scan-table.png) |
| Обновление | После перехода на Python 3.12 сканирование CRITICAL [прошло](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50037428814) | [Прогон №3](docs/new-python.png) |
| Публикация | В [первой публикации](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50037582341) теги `sha-7eef059…` и `latest` получили один digest `sha256:e011bd9676b4e1500478543e58d74aaec121917f52b86ffbe1e8557dfccb6a84` | [Пакет и теги](docs/packages.png) |

Локально проверил оба адреса. Ручной прогон позволяет отличить ошибку приложения от ошибки настройки CI до отправки кода.

```console
$ ruff check app
All checks passed!
$ pytest app/tests -v
3 passed in 0.49s
$ curl localhost:8000/
{"service":"demo-app","version":"dev"}
$ curl localhost:8000/health
{"status":"ok"}
```

### JCR и первая проверка приложения

[Стенд JCR и PostgreSQL](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50044679195) запущен через Docker Compose на localhost временной виртуальной машины GitHub Actions. Это позволило провести весь цикл с изолированным реестром. Для локального запуска на собственном компьютере есть [пошаговая инструкция](README.md). Пакет публичный, для pull через JCR личный токен не потребовался.

На свежем стенде [начальная конфигурация JFrog](https://docs.jfrog.com/installation/docs/artifactory-bootstrap-yaml-file) создаёт шаблоны Docker. Затем [скрипт](scripts/repositories.py) готовит [импорт конфигурации репозиториев](https://docs.jfrog.com/installation/docs/artifactory-configuration-descriptors). Этот способ не требует платного API создания репозиториев. Сначала проверил образ из виртуального репозитория по тегу `latest`. В ответе — SHA [коммита 1c426b4](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/commit/1c426b4).

```console
$ curl -fsS localhost:8080/health
{"status":"ok"}
$ curl -fsS localhost:8080/
{"health_url":"/health","service":"demo-app","version":"1c426b4ffb8991ffd7a2afedb8d40f5ee4be78e4"}
```

Первая проверка `latest` выполнена через `docker run`. Далее использовал Compose и версию из release. Вывод `docker compose -f docker-compose.deploy.yml ps` после первого развёртывания приведён ниже.

```text
NAME                        IMAGE                                                    COMMAND                  SERVICE   CREATED         STATUS                   PORTS
pipeline-lab-deploy-app-1   localhost:8081/docker-release-local/pipeline-lab:0.1.0   "python -m flask --a…"   app       4 seconds ago   Up 3 seconds (healthy)   127.0.0.1:8080->8000/tcp
```

## Занятие 2

### 1. Кэш pip и Docker

| Прогон | Задача docker | Шаг Build and load | Скриншот |
|---|---:|---:|---|
| [№4, первый запуск](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50037582341) | 55 с | 15 с | [Холодный кэш](docs/cold.png) |
| [№5, изменён только README](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50038041334) | 55 с | 9 с | [Повторный запуск](docs/hop.png) |

Сборка ускорилась на 6 секунд (40%), поскольку BuildKit повторно использовал четыре слоя, включая установку зависимостей. Вся задача заняла столько же времени из-за разницы в длительности остальных шагов. [Время каждой задачи и шага](docs/cache.png) рассчитано по `started_at` и `completed_at` в GitHub Actions.

```text
11:05:06  #8 CACHED
11:05:06  #9 CACHED
11:05:06  #10 CACHED
11:05:06  #11 CACHED
```

```yaml
- uses: actions/setup-python@v5
  with:
    python-version: "3.12"
    cache: pip
    cache-dependency-path: app/requirements-dev.txt
# …
- uses: docker/setup-buildx-action@v3
# …
- name: Build and load
  uses: docker/build-push-action@v6
  with:
    context: app
    load: true
    labels: ${{ steps.meta.outputs.labels }}
    tags: ${{ steps.meta.outputs.tags }}
    build-args: APP_VERSION=${{ steps.version.outputs.value }}
    cache-from: type=gha
    cache-to: type=gha,mode=max
```

Использую `load: true`, затем проверяю этот локальный образ в Trivy и публикую его через `docker push` для каждого тега из metadata-action. Второй сборки между сканированием и публикацией нет.

### 2. Версия из тега

[Запуск для v0.1.0](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50038148305) опубликовал [версию 0.1.0](docs/packages.png). При сборке из ветки в `APP_VERSION` записывается полный SHA, при сборке из тега убирается начальная буква `v`. В соответствии с правилом для ветки только `main` обновляет `latest`. Автоматическое добавление этого тега для SemVer отключено. Суффикс версии у SHA-тега релиза разделяет две сборки одного коммита с разными значениями `APP_VERSION`.

```yaml
- name: Choose application version
  id: version
  run: |
    version="$GITHUB_SHA"
    if [[ "$GITHUB_REF_TYPE" == tag ]]; then
      [[ "$GITHUB_REF_NAME" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
      version="${GITHUB_REF_NAME#v}"
    fi
    echo "value=$version" >> "$GITHUB_OUTPUT"
- id: meta
  uses: docker/metadata-action@v5
  with:
    images: ghcr.io/${{ github.repository }}
    flavor: latest=false
    tags: |
      type=sha,format=long,enable=${{ github.ref_type == 'branch' }}
      type=sha,format=long,suffix=-${{ github.ref_name }},enable=${{ github.ref_type == 'tag' }}
      type=semver,pattern={{version}}
      type=raw,value=latest,enable=${{ github.ref == 'refs/heads/main' }}
```

После загрузки через Artifactory, проверки и публикации в release скрипт `scripts/deploy.sh 0.1.0` вывел следующие ответы с localhost:8080 для `/health` и `/` (форматирование через jq).

```text
{
  "status": "ok"
}
{
  "service": "demo-app",
  "version": "0.1.0"
}
```

### 3. Разбор HIGH

На [первом сканировании HIGH и CRITICAL](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50038208835) Trivy показал **60 HIGH и 0 CRITICAL**. У 49 находок в базе ещё не было исправленной версии для данного дистрибутива. Обновлением через APT их пока не устранить, поэтому в блокирующей проверке используется `ignore-unfixed: true`. База Trivy обновляется, и при появлении исправления такая находка снова сможет остановить публикацию.

[После фильтрации](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50038305220) остались 11 сочетаний «пакет и CVE». Они относятся к пяти CVE в восьми пакетах.

| CVE | Пакеты | Было | Исправлено в |
|---|---|---|---|
| CVE-2026-136270 | libc-bin, libc6 | 2.41-12+deb13u5 | 2.41-12+deb13u6 |
| CVE-2026-107494, CVE-2026-124709 | libssl3t64, openssl, openssl-provider-legacy | 3.5.9-1~deb13u1 | 3.5.10-1~deb13u1 |
| CVE-2026-124851 | libzstd1 | 1.5.7+dfsg-1 | 1.5.7+dfsg-1+deb13u1 |
| CVE-2026-150246 | login.defs, passwd | 1:4.17.4-2 | 1:4.17.5-0+deb13u1 |

Выбрал точечное обновление в [Dockerfile](app/Dockerfile). Так в образ попадают исправления из Debian Security. Цена этого решения — дополнительный слой и зависимость от доступности зеркала при сборке. В [.trivyignore](.trivyignore) оставил только комментарии.

```dockerfile
FROM python:3.12-slim-trixie

# Обновляем пакеты Debian, для которых Trivy показал доступные исправления.
RUN apt-get update \
 && apt-get install -y --no-install-recommends --only-upgrade \
    libc-bin libc6 libssl3t64 openssl openssl-provider-legacy libzstd1 login.defs passwd \
 && rm -rf /var/lib/apt/lists/*
```

[До обновления](docs/high.png) · [После обновления](docs/fixed.png) · [Успешная проверка](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50038622171)

### 4. Исправление workflow

1. [Некорректный отступ](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50038506463) → выровнял шаг Ruff с остальными элементами `steps`.
2. [repository name must be lowercase](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50038621992) → перевёл в нижний регистр весь путь образа, включая логин.
3. [403 Forbidden при анонимном push](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50038746484) → добавил `docker/login-action` с `GITHUB_TOKEN` перед публикацией.

[Обе задачи завершились успешно](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50038979440) · [Скриншот](docs/repair-ok.png) · [Удаление broken.yml](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/commit/c23dbd5)

### 5. Smoke-тест

[Выдержки из логов HTTP-проверок](docs/smoke-detail.png) содержат исходный код ошибки curl, ответы сервера и digest опубликованных образов.

Задача скачивает только что опубликованный образ по SHA-тегу на новом раннере. [Скрипт](scripts/smoke.sh) повторяет запрос при запуске контейнера, требует успешный HTTP-статус, проверяет `status`, имя сервиса и точное совпадение версии через `jq`. Опция `pipefail` сохраняет ошибку curl даже при корректном JSON.

В [отрицательной проверке](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50039316216) приложение ответило телом `{"status":"ok"}` и кодом 500. Исходные модульные тесты пропустили его, а smoke завершился ошибкой. После восстановления кода 200 добавил проверку статуса и в pytest.

[Сбой в smoke](docs/smoke-red.png) · [Успешная проверка](docs/smoke-green.png) · [Исправленный запуск](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50039506649)

```yaml
smoke:
  needs: docker
  runs-on: ubuntu-latest
  permissions:
    contents: read
    packages: read
  env:
    IMAGE: ${{ needs.docker.outputs.image }}
    EXPECTED: ${{ needs.docker.outputs.version }}
  steps:
    - uses: actions/checkout@v4
    - uses: docker/login-action@v3
      with:
        registry: ghcr.io
        username: ${{ github.actor }}
        password: ${{ secrets.GITHUB_TOKEN }}
    - name: Start published image by SHA
      run: |
        docker pull "$IMAGE"
        docker run -d --name smoke -p 127.0.0.1:8000:8000 "$IMAGE"
    - name: Check health and exact version
      run: scripts/smoke.sh http://127.0.0.1:8000 "$EXPECTED"
    - name: Container logs
      if: failure()
      run: docker logs smoke
    - name: Clean up
      if: always()
      run: docker rm -f smoke
```

### 6. Перенос образа из staging в release

[Скрипт promotion](scripts/promote.sh) запрашивает версию через виртуальный репозиторий `docker`, загружает её в `docker-staging-local` и запускает проверку на порту 18080. Команда promotion выполняется только после успешных HTTP-проверок. Три позиционных аргумента — имя образа, исходный и целевой репозитории. Параметр `--source-tag` выбирает версию, `--copy=true` сохраняет копию в staging.

```bash
jf rt docker-promote pipeline-lab docker-staging-local docker-release-local \
  --source-tag=1.0.0 --target-tag=1.0.0 --copy=true
jf rt s "docker-release-local/pipeline-lab/1.0.0/*" --include=path
```

[Скриншот журнала promotion](docs/promotion.png). Вывод CLI и пути всех 11 файлов для версии `1.0.0` приведены без дополнительных свойств слоёв.

```text
11:47:12 [Info] Promoted image pipeline-lab to: docker-release-local repository.
11:47:12 [Info] Searching artifacts...
11:47:12 [Info] Found 11 artifacts.
docker-release-local/pipeline-lab/1.0.0/sha256__b3be4cc9a80dae56052ddb198e1e8f5d5180d997dcdaa3a3b9a2585e8e05e94e
docker-release-local/pipeline-lab/1.0.0/sha256__764dbc1bea3faae49e2fbd828bcd68dfb915dabf2376aeac67705ce024c5e723
docker-release-local/pipeline-lab/1.0.0/sha256__d7daf137a734257e10cd5d587ef7809386f4c0f1cc1970e5433d55acd05ada35
docker-release-local/pipeline-lab/1.0.0/sha256__3f1e6ee908e0413048bff81f32b0cceba058c8ae59b9a5d6b57b8c826966936d
docker-release-local/pipeline-lab/1.0.0/sha256__40748add9f4f6f944f334cbfc286590d6e93f60fb06f6ee7ffa1b894080ad861
docker-release-local/pipeline-lab/1.0.0/sha256__f62f4816fe77a22aa131b629d9ca4b9b530d88422c7d28af4b825f83891bf455
docker-release-local/pipeline-lab/1.0.0/sha256__30cf67d7101c07c55eef20970bc403fbde5f8600c2c4c38b4881a2da4fffb0b6
docker-release-local/pipeline-lab/1.0.0/sha256__f14d03977a49350650e4793b3a04877cacc4174e01f9790c8e97155c36e3eead
docker-release-local/pipeline-lab/1.0.0/sha256__286d8c291daa64125703b22c3d009462bcae0b630eaa16ad5b934502c4917233
docker-release-local/pipeline-lab/1.0.0/sha256__e3e428093f5e80791498526d73a46eabf0e69575dc10897cf47aa99120e41712
docker-release-local/pipeline-lab/1.0.0/manifest.json
```

Сверка `docker image inspect` после загрузки из release дала одинаковый идентификатор для всех трёх путей.

```text
localhost:8081/docker/maestroevgeniyponasenkov/pipeline-lab:1.0.0 sha256:1bd2885d412e9fe5e14b86210ed4ab7337b06170c14cce225c0db4d2b2618714
localhost:8081/docker-staging-local/pipeline-lab:1.0.0 sha256:1bd2885d412e9fe5e14b86210ed4ab7337b06170c14cce225c0db4d2b2618714
localhost:8081/docker-release-local/pipeline-lab:1.0.0 sha256:1bd2885d412e9fe5e14b86210ed4ab7337b06170c14cce225c0db4d2b2618714
```

Прямой push в release позволяет обойти проверку кандидата. Promotion воспроизводимо переносит уже проверенный образ внутри реестра, а доступ на запись в release можно ограничить отдельно. При сравнении идентификаторов Docker проверяется, что на каждом этапе сохранилась та же конфигурация со ссылками на те же слои.

[Файл деплоя](docker-compose.deploy.yml) использует только release. Номер версии задаётся через `APP_VERSION`.

```yaml
name: pipeline-lab-deploy
services:
  app:
    image: localhost:8081/docker-release-local/pipeline-lab:${APP_VERSION:-1.0.1}
    platform: linux/amd64
    ports:
      - "127.0.0.1:8080:8000"
    restart: unless-stopped
    healthcheck:
      test: ["CMD", "python", "-c", "import urllib.request as u; u.urlopen('http://127.0.0.1:8000/health', timeout=2)"]
      interval: 3s
      timeout: 3s
      retries: 10
```

### 7. Откат

В [изменении приложения](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/commit/8a6aa04) добавлено поле `health_url` и тест ссылки. Следующие команды возвращают предыдущую версию без изменения исходников.

```bash
curl -fsS localhost:8080/
scripts/deploy.sh 1.0.0
curl -fsS localhost:8080/
```

Ответы `curl` до и после отката и измерение скрипта из [журнала запуска](docs/rollback.png) приведены в порядке выполнения.

```text
{"health_url":"/health","service":"demo-app","version":"1.0.1"}
Deploy 1.0.0: 14 s
{"service":"demo-app","version":"1.0.0"}
```

1. Откат занял **14 секунд**, включая замену контейнера и проверку готовности. Для сравнения, CI по тегу `v1.0.1` занял 79 секунд. Перенос в release вместе с деплоем этой версии занял ещё 19 секунд по шагу в Actions. Время подготовки самого стенда в сравнение не включено.
2. Без готового образа в реестре пришлось бы искать исходный коммит, собирать образ на сервере и повторять проверки. За это время могли измениться базовый образ или пакеты, и результат мог бы отличаться от исходного.
3. Тег `latest` перемещается при обновлении `main` и не описывает предыдущую версию. Здесь релизы не перезаписываются, поэтому можно выбрать конкретный SemVer или SHA-тег. Для строгой фиксации содержимого можно использовать digest манифеста.

### 8. Полный цикл

| Проверка | Подтверждение |
|---|---|
| Удалён `broken.yml` | [Список workflow](docs/workflows.png). CI запускается от push, отдельный стенд запускается вручную и не пересобирает образы. |
| Исключения Trivy | [Файл с пояснением](docs/ignore.png). Ни один CVE не подавлен. |
| Пайплайн на ветке и тегах | [main](docs/main.png) · [v1.0.0](docs/release100.png) · [v1.0.1](docs/release101.png) · [Теги в GHCR](docs/ghcr-final.png) |
| Деплой из release | [Compose](docs/deploy.png) · [Запуск стенда](docs/stand.png) |
| Откат менее чем за минуту | [Журнал отката и контрольный запрос](docs/rollback.png) |

| Сборка | GitHub Actions | Версия из smoke |
|---|---|---|
| `main` | [№17](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50040322692) | `a2793591c7cbb46be86dddb60e3789aa38546ab3` |
| `v1.0.0` | [№16](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50040000629) | `1.0.0` |
| `v1.0.1` | [№18](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50040323278) | `1.0.1` |

[Список тегов GHCR](docs/ghcr-final.png) доступен без авторизации. При запросе манифестов через API реестра для каждого релиза получен HTTP 200.

| Тег | Digest манифеста GHCR |
|---|---|
| `0.1.0` | `sha256:98baefd37473ecd80204a1f0179924b1c9ef720c8b3931b6c2d11490c07739ca` |
| `1.0.0` | `sha256:1bd2885d412e9fe5e14b86210ed4ab7337b06170c14cce225c0db4d2b2618714` |
| `1.0.1` | `sha256:381eec54857d38e61a6e2e06d304edb79dc6f612e2ef821138ec5ed194b33e2e` |

[Полный запуск JCR](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50044679195) развернул три готовые версии, затем выполнил откат. При поиске в кэше JFrog CLI вернул четыре манифеста.

```text
docker-ghcr-cache/maestroevgeniyponasenkov/pipeline-lab/latest/manifest.json
docker-ghcr-cache/maestroevgeniyponasenkov/pipeline-lab/0.1.0/manifest.json
docker-ghcr-cache/maestroevgeniyponasenkov/pipeline-lab/1.0.0/manifest.json
docker-ghcr-cache/maestroevgeniyponasenkov/pipeline-lab/1.0.1/manifest.json
```

#### Версия 1.0.0

Ответы `/health` и `/`, затем `docker compose -f docker-compose.deploy.yml ps` с отметкой `healthy`.

```text
{
  "status": "ok"
}
{
  "service": "demo-app",
  "version": "1.0.0"
}
NAME                        IMAGE                                                    COMMAND                  SERVICE   CREATED          STATUS                   PORTS
pipeline-lab-deploy-app-1   localhost:8081/docker-release-local/pipeline-lab:1.0.0   "python -m flask --a…"   app       13 seconds ago   Up 3 seconds (healthy)   127.0.0.1:8080->8000/tcp
Deploy 1.0.0: 14 s
```

#### Версия 1.0.1

После выпуска тега образ собрал CI. Скрипты переключили сервис на новый релиз без ручной сборки. Появилось поле `health_url`.

```text
{
  "status": "ok"
}
{
  "health_url": "/health",
  "service": "demo-app",
  "version": "1.0.1"
}
NAME                        IMAGE                                                    COMMAND                  SERVICE   CREATED          STATUS                   PORTS
pipeline-lab-deploy-app-1   localhost:8081/docker-release-local/pipeline-lab:1.0.1   "python -m flask --a…"   app       14 seconds ago   Up 3 seconds (healthy)   127.0.0.1:8080->8000/tcp
Deploy 1.0.1: 14 s
```

#### После возврата на 1.0.0

```text
{
  "status": "ok"
}
{
  "service": "demo-app",
  "version": "1.0.0"
}
NAME                        IMAGE                                                    COMMAND                  SERVICE   CREATED          STATUS                   PORTS
pipeline-lab-deploy-app-1   localhost:8081/docker-release-local/pipeline-lab:1.0.0   "python -m flask --a…"   app       14 seconds ago   Up 3 seconds (healthy)   127.0.0.1:8080->8000/tcp
Deploy 1.0.0: 14 s
{"service":"demo-app","version":"1.0.0"}
```

Для повторной демонстрации см. [инструкции запуска](README.md). Порты 8080–8082 относятся к машине, на которой запущен Compose. После завершения задачи GitHub удаляет временный стенд.
