FROM python:3.11-slim-bookworm

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    DATABASE_URL=sqlite:////data/microservicio.db

WORKDIR /app/services/usuarios

COPY services/usuarios/requirements.txt services/usuarios/requirements.lock ./
RUN python -m pip install --only-binary :all: --require-hashes \
        -r requirements.lock -r requirements.txt \
    && groupadd --gid 10001 app \
    && useradd --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app \
    && mkdir /data \
    && chown app:app /data

COPY services/usuarios/app ./app
COPY frontend /app/frontend

USER 10001:10001

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=3)"]

CMD ["python", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]

ARG VCS_REF=local
ARG SOURCE_URL=https://github.com/SebaOre/Devops_Ev-2
LABEL org.opencontainers.image.revision=$VCS_REF \
    org.opencontainers.image.source=$SOURCE_URL
