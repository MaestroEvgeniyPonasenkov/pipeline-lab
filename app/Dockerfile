FROM python:3.12-slim-trixie

# Обновляем пакеты Debian, для которых Trivy показал доступные исправления.
RUN apt-get update \
 && apt-get install -y --no-install-recommends --only-upgrade \
    libc-bin libc6 libssl3t64 openssl openssl-provider-legacy libzstd1 login.defs passwd \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .

ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION}
USER 10001:10001
EXPOSE 8000
CMD ["python", "-m", "flask", "--app", "app", "run", "--host", "0.0.0.0", "--port", "8000"]
