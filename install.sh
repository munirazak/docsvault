#!/usr/bin/env bash
set -euo pipefail

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${APP_DIR}/config"
ENV_FILE="${CONFIG_DIR}/.env"
DEPLOY_CONFIG="${CONFIG_DIR}/deploy.config"

# Load deployment config (real names/paths live in config/, not in the repo).
# Prefer config/deploy.config; fall back to legacy root deploy.config once.
if [[ -f "${DEPLOY_CONFIG}" ]]; then
    set -a
    # shellcheck disable=SC1091
    source "${DEPLOY_CONFIG}"
    set +a
elif [[ -f "${APP_DIR}/deploy.config" ]]; then
    set -a
    # shellcheck disable=SC1091
    source "${APP_DIR}/deploy.config"
    set +a
fi

APP_NAME="${APP_NAME:-webapp}"
SERVICE_NAME="${SERVICE_NAME:-${APP_NAME}}"
APP_USER="${APP_USER:-${APP_NAME}}"
INSTALL_SYSTEMD="${INSTALL_SYSTEMD:-true}"
OPEN_FIREWALL_PORT="${OPEN_FIREWALL_PORT:-false}"

echo "==> ${APP_NAME} - AlmaLinux installer"
echo "    Install directory: ${APP_DIR}"
echo "    Config directory:  ${CONFIG_DIR}"
echo "    Service name:      ${SERVICE_NAME}"

if ! command -v dnf >/dev/null 2>&1; then
    echo "ERROR: dnf not found. This installer is intended for AlmaLinux/RHEL."
    exit 1
fi

echo "==> Installing system packages..."
sudo dnf install -y python3 python3-pip python3-devel

if ! id "${APP_USER}" >/dev/null 2>&1; then
    echo "==> Creating service user: ${APP_USER}"
    sudo useradd --system --home-dir "${APP_DIR}" --shell /sbin/nologin "${APP_USER}"
fi

echo "==> Creating/updating Python virtual environment..."
if [[ -d "${APP_DIR}/venv" ]]; then
    rm -rf "${APP_DIR}/venv"
fi
python3 -m venv "${APP_DIR}/venv"
"${APP_DIR}/venv/bin/pip" install --upgrade pip
"${APP_DIR}/venv/bin/pip" install -r "${APP_DIR}/requirements.txt"

echo "==> Preparing data and config directories..."
sudo mkdir -p "${APP_DIR}/data" "${CONFIG_DIR}"
sudo chown -R "${APP_USER}:${APP_USER}" "${APP_DIR}"

# Migrate legacy root .env into config/ if needed.
if [[ ! -f "${ENV_FILE}" && -f "${APP_DIR}/.env" ]]; then
    echo "==> Migrating legacy .env to ${ENV_FILE}"
    sudo mv "${APP_DIR}/.env" "${ENV_FILE}"
fi

if [[ ! -f "${ENV_FILE}" ]]; then
    echo "==> Creating ${ENV_FILE} from config/env.example"
    cp "${CONFIG_DIR}/env.example" "${ENV_FILE}"
    SECRET_KEY="$("${APP_DIR}/venv/bin/python" -c 'import secrets; print(secrets.token_hex(32))')"
    sed -i "s|^SECRET_KEY=.*|SECRET_KEY=${SECRET_KEY}|" "${ENV_FILE}"
    sed -i "s|^DATABASE_PATH=.*|DATABASE_PATH=${APP_DIR}/data/files.db|" "${ENV_FILE}"
    sudo chown "${APP_USER}:${APP_USER}" "${ENV_FILE}"
fi

chmod +x "${APP_DIR}/start.sh"

if [[ "${INSTALL_SYSTEMD}" == "true" ]]; then
    echo "==> Installing systemd service..."
    SERVICE_FILE="/etc/systemd/system/${SERVICE_NAME}.service"
    sudo cp "${APP_DIR}/app.service.template" "${SERVICE_FILE}"
    sudo sed -i "s|__APP_DIR__|${APP_DIR}|g" "${SERVICE_FILE}"
    sudo sed -i "s|__APP_USER__|${APP_USER}|g" "${SERVICE_FILE}"
    sudo sed -i "s|__APP_NAME__|${APP_NAME}|g" "${SERVICE_FILE}"
    sudo systemctl daemon-reload
    sudo systemctl enable "${SERVICE_NAME}.service"
    sudo systemctl restart "${SERVICE_NAME}.service"
    echo "==> Service status:"
    sudo systemctl --no-pager status "${SERVICE_NAME}.service" || true
fi

if [[ "${OPEN_FIREWALL_PORT}" == "true" ]] && command -v firewall-cmd >/dev/null 2>&1; then
    PORT="$(grep '^GUNICORN_BIND=' "${ENV_FILE}" | cut -d: -f2)"
    echo "==> Opening firewall port ${PORT}/tcp"
    sudo firewall-cmd --permanent --add-port="${PORT}/tcp"
    sudo firewall-cmd --reload
fi

echo
echo "Installation complete."
echo "  App URL:  http://<server-ip>:8000"
echo "  Logs:     sudo journalctl -u ${SERVICE_NAME} -f"
echo "  Restart:  sudo systemctl restart ${SERVICE_NAME}"
echo "  Manual:   ./start.sh"
