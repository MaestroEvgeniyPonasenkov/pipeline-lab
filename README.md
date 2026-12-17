# Pipeline Lab

Сквозной CI/CD для Flask. [Задание](https://github.com/vladoky/pipeline-lab-students) · [Запуски GitHub Actions](https://github.com/MaestroEvgeniyPonasenkov/pipeline-lab/actions)

Приложение отвечает на `GET /` именем сервиса и версией сборки. Для проверки готовности используется `GET /health`.

## Локальная проверка

```bash
python3.12 -m venv venv
. venv/bin/activate
pip install -r app/requirements-dev.txt
ruff check app
pytest app/tests -v
python -m flask --app app/app.py run --port 8000
```

## Реестр

Для учебного стенда нужны Docker Compose и свободные порты 8080–8082. Команда `scripts/init.sh` создаёт случайные ключ JCR и пароль PostgreSQL только при первом запуске. Они исключены из Git.

```bash
scripts/init.sh
docker compose up -d --wait --wait-timeout 600
```
