# syntax=docker/dockerfile:1

# --- build stage: ставим зависимости в отдельный venv ---
FROM python:3.13-slim AS build
ENV PIP_NO_CACHE_DIR=1 PIP_DISABLE_PIP_VERSION_CHECK=1
RUN python -m venv /venv
COPY requirements.txt .
# pip нужен только чтобы собрать venv; в рантайм его не тащим (у него внутри vendored urllib3/msgpack с CVE)
RUN /venv/bin/pip install -r requirements.txt && /venv/bin/pip uninstall -y pip

# --- runtime stage: только интерпретатор, venv и код, без pip/curl/vim ---
FROM python:3.13-slim
RUN apt-get update && apt-get upgrade -y && rm -rf /var/lib/apt/lists/* \
 && rm -rf /usr/local/lib/python3.13/site-packages/pip* \
           /usr/local/lib/python3.13/site-packages/setuptools* \
           /usr/local/lib/python3.13/ensurepip /usr/local/bin/pip* \
 && useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin app
COPY --from=build /venv /venv
COPY --chown=10001:10001 app.py /app/app.py
WORKDIR /app
USER 10001
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s CMD ["/venv/bin/python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/healthz')"]
# секреты НЕ в образе: приходят в рантайме из k8s Secret / vault
ENTRYPOINT ["/venv/bin/python", "app.py"]
