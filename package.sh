#!/usr/bin/env bash
set -euo pipefail

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${APP_DIR}/config"
DEPLOY_CONFIG="${CONFIG_DIR}/deploy.config"

# Prefer config/deploy.config; fall back to legacy root deploy.config.
# Skip sourcing if file still has unquoted <...> placeholders (bash redirection).
load_deploy_config() {
    local file="$1"
    if grep -qE '^[A-Za-z_][A-Za-z0-9_]*=<' "${file}"; then
        echo "WARNING: ${file} has unquoted placeholders (e.g. APP_NAME=<...>)."
        echo "         Edit config/deploy.config and use quoted real values, e.g. APP_NAME=\"myapp\"."
        echo "         Using defaults for this package build."
        return 1
    fi
    set -a
    # shellcheck disable=SC1091
    source "${file}"
    set +a
    return 0
}

if [[ -f "${DEPLOY_CONFIG}" ]]; then
    load_deploy_config "${DEPLOY_CONFIG}" || true
elif [[ -f "${APP_DIR}/deploy.config" ]]; then
    load_deploy_config "${APP_DIR}/deploy.config" || true
fi

APP_NAME="${APP_NAME:-webapp}"
ARCHIVE_NAME="${ARCHIVE_NAME:-${APP_NAME}-deploy.tar.gz}"
OUTPUT="${APP_DIR}/${ARCHIVE_NAME}"

tar -czf "${OUTPUT}" \
    --exclude='venv' \
    --exclude='__pycache__' \
    --exclude='*.pyc' \
    --exclude='.env' \
    --exclude='files.db' \
    --exclude='data' \
    --exclude='.git' \
    --exclude='deploy.config' \
    --exclude='*.tar.gz' \
    -C "${APP_DIR}" \
    app.py \
    database.py \
    wsgi.py \
    gunicorn.conf.py \
    requirements.txt \
    install.sh \
    start.sh \
    app.service.template \
    package.sh \
    README.md \
    DEPLOYMENT_NOTES.md \
    bitbucket-pipelines.yml \
    scripts \
    templates \
    static \
    config

echo "Package created: ${OUTPUT}"
