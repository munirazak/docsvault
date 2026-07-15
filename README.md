# Document Upload App

A simple Flask web application for uploading `.txt` and `.docx` documents to SQLite. File content is stored as Base64-encoded BLOB data.

## Placeholders used in this document

To avoid exposing real names and paths in the repository, this README uses placeholders. Replace them with your own values (kept in `config/` or Bitbucket variables, never committed):

| Placeholder | Meaning | Example |
|-------------|---------|---------|
| `<APP_NAME>` | Application identifier | `webapp` |
| `<SERVICE_NAME>` | systemd unit name | `webapp` |
| `<DEPLOY_DIR>` | Install directory on server | `/opt/webapp` |
| `<APP_USER>` | Dedicated service account | `webapp` |
| `<ARCHIVE_NAME>` | Deployment tarball name | `webapp-deploy.tar.gz` |
| `<RUNNER_USER>` | Bitbucket runner login user | — |
| `<RUNNER_HOME>` | Bitbucket runner directory | — |
| `<CLOUDFLARED_HOSTNAME>` | Public hostname via Cloudflared | — |

## Project configuration (`config/`)

Private and example configuration files live under the `config/` directory:

| File | Committed? | Purpose |
|------|------------|---------|
| `config/env.example` | Yes | Template for app runtime settings |
| `config/.env` | **No** (gitignored) | Real secrets (`SECRET_KEY`, bind settings, DB path) |
| `config/deploy.config.example` | Yes | Template for deploy names/paths |
| `config/deploy.config` | **No** (gitignored) | Real deploy values (`APP_NAME`, `DEPLOY_DIR`, etc.) |

```bash
# First-time local / server setup
cp config/env.example config/.env
cp config/deploy.config.example config/deploy.config
# edit both files with your real values
```

All build/deploy scripts read these variables and fall back to a neutral default (`APP_NAME=webapp`) if unset:

`APP_NAME`, `SERVICE_NAME`, `DEPLOY_DIR`, `APP_USER`, `ARCHIVE_NAME`

Provide real deploy values in **one** of two ways:

1. **`config/deploy.config`** (gitignored) — copy from the example and edit
2. **Bitbucket repository variables** — same variable names, injected into the pipeline

The pipeline writes resolved values into `<DEPLOY_DIR>/config/deploy.config` on the server so the installer and systemd unit stay consistent. Runtime secrets stay in `<DEPLOY_DIR>/config/.env`.

See `DEPLOYMENT_NOTES.md` for Bitbucket Pipelines steps (both methods) and Windows local run instructions.

## AlmaLinux deployment (manual)

### 1. Create config and build the package (on your dev machine)

```bash
cp config/deploy.config.example config/deploy.config   # fill in real values
cp config/env.example config/.env
chmod +x package.sh install.sh start.sh
./package.sh
```

This creates `<ARCHIVE_NAME>`.

### 2. Copy to AlmaLinux server

```bash
scp <ARCHIVE_NAME> user@your-server:/tmp/
```

### 3. Extract and install on AlmaLinux

```bash
ssh user@your-server

sudo mkdir -p <DEPLOY_DIR>
sudo tar -xzf /tmp/<ARCHIVE_NAME> -C <DEPLOY_DIR>
cd <DEPLOY_DIR>

# Fix Windows CRLF line endings if needed
sed -i 's/\r$//' install.sh start.sh package.sh

cp config/deploy.config.example config/deploy.config   # fill in real values
cp config/env.example config/.env
ls -la config/

### Update deploy.config file. EG:
APP_NAME=docs-m
SERVICE_NAME=docs-m
DEPLOY_DIR=/opt/docs-m
APP_USER=docsm
ARCHIVE_NAME=docs-m-deploy.tar.gz

chmod +x install.sh start.sh

sed -i 's/\r$//' config/deploy.config
sed -i 's/\r$//' install.sh start.sh package.sh
[ -f config/.env ] && sudo sed -i 's/\r$//' config/.env

sudo ./install.sh
```

The installer will:

- Install `python3`, `python3-pip`, and `python3-devel` via `dnf`
- Create a virtual environment and install Python dependencies
- Create the `<APP_USER>` system user
- Generate `config/.env` with a random `SECRET_KEY` (from `config/env.example`)
- Register and start the `<SERVICE_NAME>` systemd service (`EnvironmentFile=<DEPLOY_DIR>/config/.env`)

### 4. Open firewall (optional)

Not needed when using Cloudflared. If exposing directly:

```bash
sudo firewall-cmd --permanent --add-port=8000/tcp
sudo firewall-cmd --reload
```

### 5. Access the app

Via Cloudflared: `https://<CLOUDFLARED_HOSTNAME>`

## Service management

```bash
sudo systemctl status <SERVICE_NAME>
sudo systemctl restart <SERVICE_NAME>
sudo journalctl -u <SERVICE_NAME> -f
```

## Runtime configuration (`config/.env`)

Copy `config/env.example` to `config/.env` and adjust:

| Variable | Default | Description |
|----------|---------|-------------|
| `SECRET_KEY` | (required) | Flask session secret |
| `DATABASE_PATH` | `./data/files.db` | SQLite database file path |
| `GUNICORN_BIND` | `0.0.0.0:8000` | Host and port for Gunicorn |
| `GUNICORN_WORKERS` | `2` | Number of worker processes |
| `GUNICORN_THREADS` | `2` | Threads per worker |
| `GUNICORN_TIMEOUT` | `120` | Request timeout (seconds) |

## Security / users

This project uses **separate Linux users** for deployment and for running the live app. Do not run the web application as your personal account or as the Bitbucket runner user.

### User roles

| User | Purpose | Runs |
|------|---------|------|
| `<RUNNER_USER>` | Login account + Bitbucket Pipelines self-hosted runner | Pipeline steps, `scripts/deploy.sh`, `sudo <DEPLOY_DIR>/install.sh` |
| `<APP_USER>` | Dedicated system service account | Live app only — Gunicorn/Flask via `<SERVICE_NAME>.service` |

### Why `<APP_USER>` matters

`install.sh` creates `<APP_USER>` because:

- It is a **system user** with `/sbin/nologin` — cannot SSH or log in interactively
- It owns only `<DEPLOY_DIR>` (app code, venv, `config/`, SQLite database)
- If the web app is compromised, damage is limited to `<APP_USER>`'s permissions — not your home directory, SSH keys, or sudo access

### Correct service configuration

`app.service.template` is rendered to `<SERVICE_NAME>.service` with:

```ini
User=<APP_USER>
Group=<APP_USER>
EnvironmentFile=<DEPLOY_DIR>/config/.env
```

**Do not** run the service as `<RUNNER_USER>` or root.

### Verify on the server

```bash
grep -E '^User=|^Group=|^EnvironmentFile=' /etc/systemd/system/<SERVICE_NAME>.service
ps aux | grep gunicorn
```

### Other security notes

- Real names/paths live only in `config/deploy.config` (gitignored) or Bitbucket variables
- Keep `SECRET_KEY` only in `config/.env` (not in git)
- Cloudflared exposes the app without opening router ports — the app binds locally on the server
- Limit `<RUNNER_USER>`'s passwordless sudo to deploy commands only (see below)

## Local development (Windows/Linux)

```bash
python -m venv venv
source venv/bin/activate   # Linux/macOS
# venv\Scripts\activate    # Windows
pip install -r requirements.txt
python app.py
```

Open `http://127.0.0.1:5000`.

Optional local config:

```bash
cp config/env.example config/.env
# edit config/.env if needed
```

For detailed PowerShell steps, see `DEPLOYMENT_NOTES.md`.

## Bitbucket Pipelines (self-hosted runner)

This project uses a **self-hosted runner** on AlmaLinux with labels `self.hosted` and `linux.shell`.

No SSH (port 22) is required. The runner builds and deploys directly on the server to `<DEPLOY_DIR>`. The app is exposed publicly via **Cloudflared** (no router port forwarding needed).

### Branches that deploy automatically

- `main`
- `feature/**` (any feature branch)

### One-time runner host setup

1. Ensure the runner is registered and online in Bitbucket:
   - Runner path: `<RUNNER_HOME>`
   - Labels: `self.hosted`, `linux.shell`

2. Provide deployment values (choose one):
   - Add `config/deploy.config` on the runner, or
   - Set Bitbucket repository variables: `APP_NAME`, `SERVICE_NAME`, `DEPLOY_DIR`, `APP_USER`, `ARCHIVE_NAME`

3. Allow the runner user to deploy with sudo (no password):

```bash
sudo visudo -f /etc/sudoers.d/<APP_NAME>-runner
```

Add (one line):

```text
<RUNNER_USER> ALL=(ALL) NOPASSWD: /usr/bin/mkdir, /usr/bin/tar, /usr/bin/cp, /usr/bin/rm, /usr/bin/chmod, /usr/bin/sed, /usr/bin/tee, <DEPLOY_DIR>/install.sh
```

4. Enable Pipelines in the Bitbucket repository settings.

### Pipeline flow

1. `scripts/validate.sh` — checks required files and runs `package.sh`
2. `scripts/deploy.sh` — extracts to `<DEPLOY_DIR>`, preserves `config/.env` and `data/`, writes `config/deploy.config`, runs `install.sh`
3. `install.sh` — updates venv, restarts `<SERVICE_NAME>` systemd service

Full step-by-step for both config methods: see **Bitbucket Pipelines deployment** in `DEPLOYMENT_NOTES.md`.

### Verify deployment

```bash
sudo systemctl status <SERVICE_NAME>
sudo journalctl -u <SERVICE_NAME> -f
```

## API

`GET /api/files/<id>` returns:

```json
{
  "metadata": "Role::Execution::Others::Topic::Title::FileName::ext::mime/type",
  "file_data": "<base64-string>"
}
```
