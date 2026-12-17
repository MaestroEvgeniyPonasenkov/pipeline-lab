# Pipeline Lab

[**Отчёт и скриншоты**](REPORT.md) · [Запуски CI](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/workflows/ci.yml) · [Пакет в GHCR](https://github.com/users/MaestroEvgeniyPonasenkov/packages/container/package/pipeline-lab) · [Условие](https://github.com/vladoky/pipeline-lab-students)

[Полный прогон JCR](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/runs/50044679195) прошёл на изолированном стенде. Проверены версии `0.1.0 → 1.0.0 → 1.0.1`. [Откат](docs/rollback.png) с `1.0.1` на `1.0.0` занял **14 секунд**.

Flask-сервис показывает свою версию на `GET /` и отвечает `{"status":"ok"}` на `GET /health`. В релизе `1.0.1` добавлено поле `health_url`. При откате на `1.0.0` оно исчезает.

```text
push main / v* → Ruff → pytest → Buildx → Trivy → GHCR → smoke
                                                   ↓
                   JCR: docker-ghcr → docker → staging → проверка → release
                                                                       ↓
                                                     Docker Compose → :8080
```

[ci.yml](.github/workflows/ci.yml) собирает образы для Linux AMD64. Публикация блокируется при наличии HIGH или CRITICAL с доступным исправлением. На новом раннере smoke скачивает опубликованный образ и проверяет его версию. Ветка `main` обновляет `latest`, а Git-теги вида `v1.0.1` выпускают пронумерованные образы.

## Повторить проверку в GitHub Actions

В [JCR lab](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions/workflows/stand.yml) можно запустить отдельный временный стенд через **Run workflow** при наличии прав на запуск. Сначала ознакомьтесь с [условиями JFrog](https://jfrog.com/artifactory/eula/). Параметр `accept_eula` подтверждает согласие для этого стенда. С выбранным `full_cycle` стенд развернёт `0.1.0`, `1.0.0`, `1.0.1` и откатится до `1.0.0`. Используются готовые образы из GHCR. После выполнения GitHub удалит временную машину.

## Проверить приложение локально

Понадобятся Python 3.12, curl и jq.

```bash
python3.12 -m venv venv
. venv/bin/activate
pip install -r app/requirements-dev.txt
ruff check app
pytest app/tests -v
python -m flask --app app/app.py run --port 8000
```

В другом окне терминала выполните `scripts/smoke.sh http://localhost:8000 dev`.

## Поднять JCR и развернуть релиз локально

Нужны Docker Compose v2, JFrog CLI (`jf`), Bash, OpenSSL, curl и jq. На ARM включите поддержку контейнеров Linux AMD64. Стенд слушает только loopback. Нужны свободные порты 8080–8082 и 18080.

1. Запустите [JCR и PostgreSQL](docker-compose.yml). Скрипт создаёт локальные ключ и пароль БД, исключённые из Git. В Linux файлу `jcr-keys/master.key` нужен владелец с UID 1030.

   ```bash
   scripts/init.sh
   if [ "$(uname -s)" = Linux ]; then sudo chown 1030:1030 jcr-keys/master.key; fi
   docker compose up -d --wait --wait-timeout 600
   ```

2. Откройте [мастер JCR](http://localhost:8082). На новом стенде войдите как `admin` с начальным паролем `password`, смените пароль и ознакомьтесь с EULA. После принятия условий задайте Base URL `http://localhost:8081` и пропустите создание репозиториев в мастере.

3. В **Administration → Repositories** создайте четыре Docker-репозитория по таблице. Для локального стенда в настройках remote можно указать логин GitHub и токен с правом `read:packages`. Секреты в репозитории не нужны.

   | Ключ | Тип | Настройка |
   |---|---|---|
   | `docker-ghcr` | Remote | URL `https://ghcr.io`, включены кэширование и авторизация по токену |
   | `docker` | Virtual | Включён `docker-ghcr` |
   | `docker-staging-local` | Local | Кандидаты до проверки |
   | `docker-release-local` | Local | Проверенные версии |

   Для CLI выберите URL `http://localhost:8082`. В Docker используйте учётные данные локального JCR.

   ```bash
   jf c add pipeline-lab
   jf c use pipeline-lab
   jf rt ping
   docker login localhost:8081
   ```

4. Загрузите тег через виртуальный репозиторий. Скрипт проверит приложение в staging, скопирует образ в release и сверит идентификаторы. Деплой берёт образы только из `docker-release-local`.

   ```bash
   scripts/promote.sh 1.0.0
   scripts/deploy.sh 1.0.0
   scripts/promote.sh 1.0.1
   scripts/deploy.sh 1.0.1
   curl -fsS localhost:8080/health
   curl -fsS localhost:8080/
   docker compose -f docker-compose.deploy.yml ps
   ```

5. Для отката выполните `scripts/deploy.sh 1.0.0`. Скрипт выполняет pull и up с `--no-build`, дожидается готовности и сверяет версию. Для остановки без удаления томов выполните следующие команды.

   ```bash
   docker compose -f docker-compose.deploy.yml down
   docker compose down
   ```
