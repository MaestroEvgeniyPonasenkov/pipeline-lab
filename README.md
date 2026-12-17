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
