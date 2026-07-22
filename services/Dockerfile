FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    GHOST_HOST=0.0.0.0 \
    GHOST_PORT=8787 \
    GHOST_DATA_FILE=/data/ghost_store.json

WORKDIR /app
RUN groupadd --gid 10001 tinyghost \
    && useradd --uid 10001 --gid tinyghost --no-create-home --shell /usr/sbin/nologin tinyghost \
    && mkdir -p /app/services /app/data /data \
    && chown -R tinyghost:tinyghost /data

COPY --chown=tinyghost:tinyghost services/ghost_api_server.py /app/services/ghost_api_server.py
COPY --chown=tinyghost:tinyghost data/*.json /app/data/

USER tinyghost:tinyghost
EXPOSE 8787
HEALTHCHECK --interval=15s --timeout=3s --start-period=5s --retries=3 \
    CMD ["python", "-c", "import json,urllib.request; assert json.load(urllib.request.urlopen('http://127.0.0.1:8787/readyz', timeout=2))['status']=='ready'"]

CMD ["python", "/app/services/ghost_api_server.py"]
