#!/usr/bin/env bash
set -euo pipefail

SOURCE_DIR="${BITBUCKET_CLONE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cd "${SOURCE_DIR}"

CONFIG_DIR="${SOURCE_DIR}/config"
DEPLOY_CONFIG="${CONFIG_DIR}/deploy.config"

# Prefer config/deploy.config; fall back to legacy root deploy.config.
if [[ -f "${DEPLOY_CONFIG}" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "${DEPLOY_CONFIG}"
  set +a
elif [[ -f "${SOURCE_DIR}/deploy.config" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "${SOURCE_DIR}/deploy.config"
  set +a
fi

APP_NAME="${APP_NAME:-webapp}"
ARCHIVE_NAME="${ARCHIVE_NAME:-${APP_NAME}-deploy.tar.gz}"

echo "==> Validating application package"
echo "    Source: ${SOURCE_DIR}"

required_files=(
  app.py
  database.py
  wsgi.py
  gunicorn.conf.py
  requirements.txt
  install.sh
  start.sh
  app.service.template
  config/env.example
  config/deploy.config.example
  templates/index.html
  static/style.css
)

for file in "${required_files[@]}"; do
  if [[ ! -f "${SOURCE_DIR}/${file}" ]]; then
    echo "ERROR: Missing required file: ${file}"
    exit 1
  fi
done

if ! command -v python3 >/dev/null 2>&1; then
  echo "ERROR: python3 is not installed on the runner host."
  exit 1
fi

python3 -m py_compile app.py database.py wsgi.py

echo "==> Building deployment archive"
bash package.sh

if [[ ! -f "${SOURCE_DIR}/${ARCHIVE_NAME}" ]]; then
  echo "ERROR: ${ARCHIVE_NAME} was not created."
  exit 1
fi

echo "==> Build validation passed"
