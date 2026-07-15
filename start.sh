#!/usr/bin/env bash
set -euo pipefail

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${APP_DIR}/config"
ENV_FILE="${CONFIG_DIR}/.env"
cd "${APP_DIR}"

# Prefer config/.env; fall back to legacy root .env.
if [[ -f "${ENV_FILE}" ]]; then
    set -a
    # shellcheck disable=SC1091
    source "${ENV_FILE}"
    set +a
elif [[ -f "${APP_DIR}/.env" ]]; then
    set -a
    # shellcheck disable=SC1091
    source "${APP_DIR}/.env"
    set +a
fi

if [[ ! -d "${APP_DIR}/venv" ]]; then
    echo "Virtual environment not found. Run ./install.sh first."
    exit 1
fi

mkdir -p "$(dirname "${DATABASE_PATH:-${APP_DIR}/data/files.db}")"

exec "${APP_DIR}/venv/bin/gunicorn" -c "${APP_DIR}/gunicorn.conf.py" wsgi:app
