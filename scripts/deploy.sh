#!/usr/bin/env bash
set -euo pipefail

SOURCE_DIR="${BITBUCKET_CLONE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

CONFIG_DIR="${SOURCE_DIR}/config"
DEPLOY_CONFIG="${CONFIG_DIR}/deploy.config"

# Load deployment config. Values come from either:
#   - config/deploy.config (gitignored, on the runner), or
#   - Bitbucket repository variables (injected as environment variables), or
#   - legacy root deploy.config (one-time migration fallback).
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
SERVICE_NAME="${SERVICE_NAME:-${APP_NAME}}"
DEPLOY_DIR="${DEPLOY_DIR:-/opt/${APP_NAME}}"
APP_USER="${APP_USER:-${APP_NAME}}"
ARCHIVE_NAME="${ARCHIVE_NAME:-${APP_NAME}-deploy.tar.gz}"
ARCHIVE_PATH="${SOURCE_DIR}/${ARCHIVE_NAME}"

TARGET_CONFIG_DIR="${DEPLOY_DIR}/config"
TARGET_ENV_FILE="${TARGET_CONFIG_DIR}/.env"
TARGET_DEPLOY_CONFIG="${TARGET_CONFIG_DIR}/deploy.config"

BACKUP_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "${BACKUP_DIR}"
}
trap cleanup EXIT

echo "==> Deploying ${APP_NAME}"
echo "    Source:  ${SOURCE_DIR}"
echo "    Target:  ${DEPLOY_DIR}"
echo "    Config:  ${TARGET_CONFIG_DIR}"
echo "    Service: ${SERVICE_NAME}"
echo "    Branch:  ${BITBUCKET_BRANCH:-unknown}"

if [[ ! -f "${ARCHIVE_PATH}" ]]; then
  echo "ERROR: ${ARCHIVE_NAME} not found. Run scripts/validate.sh first."
  exit 1
fi

# Normalize shell script line endings (Windows CRLF -> LF).
for script in install.sh start.sh package.sh scripts/validate.sh scripts/deploy.sh; do
  if [[ -f "${SOURCE_DIR}/${script}" ]]; then
    sed -i 's/\r$//' "${SOURCE_DIR}/${script}"
  fi
done

# Preserve runtime files across deployments (new location + legacy root).
if [[ -f "${TARGET_ENV_FILE}" ]]; then
  cp "${TARGET_ENV_FILE}" "${BACKUP_DIR}/.env"
elif [[ -f "${DEPLOY_DIR}/.env" ]]; then
  cp "${DEPLOY_DIR}/.env" "${BACKUP_DIR}/.env"
fi
if [[ -d "${DEPLOY_DIR}/data" ]]; then
  cp -a "${DEPLOY_DIR}/data" "${BACKUP_DIR}/data"
fi

echo "==> Extracting package to ${DEPLOY_DIR}"
sudo mkdir -p "${DEPLOY_DIR}"
sudo tar -xzf "${ARCHIVE_PATH}" -C "${DEPLOY_DIR}"
sudo mkdir -p "${TARGET_CONFIG_DIR}"

if [[ -f "${BACKUP_DIR}/.env" ]]; then
  echo "==> Restoring existing .env to ${TARGET_ENV_FILE}"
  sudo cp "${BACKUP_DIR}/.env" "${TARGET_ENV_FILE}"
fi
if [[ -d "${BACKUP_DIR}/data" ]]; then
  echo "==> Restoring existing data directory"
  sudo rm -rf "${DEPLOY_DIR}/data"
  sudo cp -a "${BACKUP_DIR}/data" "${DEPLOY_DIR}/data"
fi

# Write resolved config into config/ so install.sh and systemd use the same values.
# This avoids passing env vars through sudo (which strips them).
sudo tee "${TARGET_DEPLOY_CONFIG}" >/dev/null <<EOF
APP_NAME=${APP_NAME}
SERVICE_NAME=${SERVICE_NAME}
DEPLOY_DIR=${DEPLOY_DIR}
APP_USER=${APP_USER}
ARCHIVE_NAME=${ARCHIVE_NAME}
EOF

sudo chmod +x "${DEPLOY_DIR}/install.sh" "${DEPLOY_DIR}/start.sh" "${DEPLOY_DIR}/package.sh"
sudo sed -i 's/\r$//' "${DEPLOY_DIR}/install.sh" "${DEPLOY_DIR}/start.sh" "${DEPLOY_DIR}/package.sh"

echo "==> Running installer"
cd "${DEPLOY_DIR}"
sudo "${DEPLOY_DIR}/install.sh"

echo "==> Deployment complete"
echo "    Service: ${SERVICE_NAME}"
echo "    Verify:  sudo systemctl status ${SERVICE_NAME}"
