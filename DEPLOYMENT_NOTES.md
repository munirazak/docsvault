# Deployment Notes

Supplementary notes for this project. See `README.md` for the full deployment guide and the placeholder legend (`<APP_NAME>`, `<SERVICE_NAME>`, `<DEPLOY_DIR>`, `<APP_USER>`, `<ARCHIVE_NAME>`).

## Project configuration layout

Private config lives under `config/`:

| File | Committed? | Purpose |
|------|------------|---------|
| `config/env.example` | Yes | Template for app runtime settings |
| `config/.env` | **No** | Real runtime secrets / bind settings |
| `config/deploy.config.example` | Yes | Template for deploy names/paths |
| `config/deploy.config` | **No** | Real deploy values |

```bash
cp config/env.example config/.env
cp config/deploy.config.example config/deploy.config
# edit both files — never commit them
```

On the server after install/deploy:

- Runtime: `<DEPLOY_DIR>/config/.env`
- Deploy: `<DEPLOY_DIR>/config/deploy.config`
- systemd: `EnvironmentFile=<DEPLOY_DIR>/config/.env`

## Migrating an existing deployment

If a server was already running this app **before** the switch to placeholder-based config and/or the `config/` directory, do the following.

### 1. Provide deploy values (same as before)

Without `config/deploy.config` (or Bitbucket variables), the scripts fall back to `APP_NAME=webapp`, which would create a **new, separate** service. Create values in **one** of these places:

1. `config/deploy.config` on the self-hosted runner (repo clone), or
2. Bitbucket repository variables (Repository settings > Repository variables).

```ini
# config/deploy.config  (gitignored -- never commit real values)
APP_NAME=<your-existing-app-name>
SERVICE_NAME=<your-existing-service-name>
DEPLOY_DIR=<your-existing-deploy-dir>
APP_USER=<your-existing-service-user>
ARCHIVE_NAME=<your-existing-app-name>-deploy.tar.gz
```

Use the **same** `SERVICE_NAME`, `DEPLOY_DIR`, and `APP_USER` as the current install so the pipeline updates the existing service in place.

### 2. Move legacy root config into `config/` (on the server)

If older installs still have files at the deploy root:

```bash
sudo mkdir -p <DEPLOY_DIR>/config

# Runtime secrets
if [ -f <DEPLOY_DIR>/.env ] && [ ! -f <DEPLOY_DIR>/config/.env ]; then
  sudo mv <DEPLOY_DIR>/.env <DEPLOY_DIR>/config/.env
fi

# Deploy names/paths
if [ -f <DEPLOY_DIR>/deploy.config ] && [ ! -f <DEPLOY_DIR>/config/deploy.config ]; then
  sudo mv <DEPLOY_DIR>/deploy.config <DEPLOY_DIR>/config/deploy.config
fi

sudo chown -R <APP_USER>:<APP_USER> <DEPLOY_DIR>/config
```

`install.sh` and `deploy.sh` also auto-migrate / preserve a legacy root `.env` into `config/.env` on the next run.

After the next deploy, confirm systemd points at the new path:

```bash
grep '^EnvironmentFile=' /etc/systemd/system/<SERVICE_NAME>.service
# Expected: EnvironmentFile=<DEPLOY_DIR>/config/.env
```

### Server-side follow-ups

- **Allow `tee` in sudoers.** The deploy script writes `config/deploy.config` via `sudo tee`. Ensure the runner user's sudoers line includes `/usr/bin/tee`:

```text
<RUNNER_USER> ALL=(ALL) NOPASSWD: /usr/bin/mkdir, /usr/bin/tar, /usr/bin/cp, /usr/bin/rm, /usr/bin/chmod, /usr/bin/sed, /usr/bin/tee, <DEPLOY_DIR>/install.sh
```

- **Confirm the right service is targeted** after the next deploy:

```bash
sudo systemctl status <SERVICE_NAME>
grep -E '^User=|^Group=|^EnvironmentFile=' /etc/systemd/system/<SERVICE_NAME>.service
```

- **Clean up a stray service** if a `webapp` service was accidentally created by a deploy that ran without deploy config:

```bash
sudo systemctl disable --now webapp
sudo rm -f /etc/systemd/system/webapp.service
sudo systemctl daemon-reload
```

## Bitbucket Pipelines deployment

The pipeline (`bitbucket-pipelines.yml`) runs on the self-hosted runner (labels `self.hosted`, `linux.shell`) and deploys directly on the AlmaLinux server — no SSH/port 22 required. It triggers on the `main` and `feature/**` branches.

The pipeline needs the deploy values (`APP_NAME`, `SERVICE_NAME`, `DEPLOY_DIR`, `APP_USER`, `ARCHIVE_NAME`). Choose **one** of the two methods below. If neither is set, the scripts fall back to `APP_NAME=webapp`.

### Common one-time runner setup (both methods)

1. Confirm the runner is online with labels `self.hosted` and `linux.shell`.
2. Allow the runner user to deploy with passwordless sudo:

```bash
sudo visudo -f /etc/sudoers.d/<APP_NAME>-runner
```

Add (one line):

```text
<RUNNER_USER> ALL=(ALL) NOPASSWD: /usr/bin/mkdir, /usr/bin/tar, /usr/bin/cp, /usr/bin/rm, /usr/bin/chmod, /usr/bin/sed, /usr/bin/tee, <DEPLOY_DIR>/install.sh
```

3. Enable Pipelines in the Bitbucket repository (Repository settings > Pipelines > Settings).

---

### Method 1 — Bitbucket Repository Variables

Best when you want all config managed from Bitbucket and nothing stored on the runner.

1. In Bitbucket: **Repository settings > Repository variables**.
2. Add each variable (tick **Secured** to mask the value in logs):

   | Name | Value |
   |------|-------|
   | `APP_NAME` | your app name |
   | `SERVICE_NAME` | your systemd service name |
   | `DEPLOY_DIR` | your install path |
   | `APP_USER` | your service user |
   | `ARCHIVE_NAME` | `<your-app-name>-deploy.tar.gz` |

3. Trigger a deploy by pushing to `main` or a `feature/*` branch:

```bash
git checkout -b feature/my-change
git add .
git commit -m "My change"
git push origin feature/my-change
```

   Or run it manually: **Pipelines > Run pipeline > select branch**.

4. How it flows: Bitbucket injects the variables as environment variables → `scripts/deploy.sh` reads them → writes `<DEPLOY_DIR>/config/deploy.config` on the server → `install.sh` uses those values → runtime secrets stay in `<DEPLOY_DIR>/config/.env`.

---

### Method 2 — `config/deploy.config` on the runner

Best when you prefer to keep config on the server/runner and out of Bitbucket entirely.

1. SSH into the runner host and open the runner's repo clone / working directory:

```bash
cd <RUNNER_HOME>
# or the Bitbucket clone directory used by the runner job
```

2. Create the private config directory and file (gitignored; stays on the runner):

```bash
mkdir -p config
cat > config/deploy.config <<'EOF'
APP_NAME=<your-app-name>
SERVICE_NAME=<your-service-name>
DEPLOY_DIR=<your-deploy-dir>
APP_USER=<your-service-user>
ARCHIVE_NAME=<your-app-name>-deploy.tar.gz
EOF
```

3. Make sure no `APP_NAME`/`SERVICE_NAME`/etc. repository variables are set in Bitbucket (otherwise they take precedence over the file in the pipeline environment).

4. Trigger a deploy by pushing to `main` or a `feature/*` branch (or run manually from the Pipelines page).

5. How it flows: `scripts/deploy.sh` and `scripts/validate.sh` source `config/deploy.config` from the clone directory → write `<DEPLOY_DIR>/config/deploy.config` on the server → `install.sh` uses those values.

> Note: the build runs in a fresh clone each time. If the runner re-clones into a new directory, recreate `config/deploy.config` in that clone root, or use Method 1.

---

### Verify after either method

```bash
sudo systemctl status <SERVICE_NAME>
sudo journalctl -u <SERVICE_NAME> -f
ls -la <DEPLOY_DIR>/config/
```

Then open `https://<CLOUDFLARED_HOSTNAME>` in a browser.

## Run on Windows (local development)

For local development you only need Flask and the built-in dev server. The `gunicorn` entry in `requirements.txt` is for the Linux server and is not used on Windows.

### Steps (PowerShell)

1. Open the project folder:

```powershell
cd "d:\Projek-Siti\prototype\docs_management\projects\Doc_M"
```

2. Create a virtual environment:

```powershell
python -m venv venv
```

3. Activate it:

```powershell
.\venv\Scripts\Activate.ps1
```

If activation is blocked by execution policy, allow it for this session first:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\venv\Scripts\Activate.ps1
```

4. Install dependencies (Flask is enough locally):

```powershell
pip install flask
```

5. (Optional) Create local private config:

```powershell
Copy-Item config\env.example config\.env
# edit config\.env if needed
```

6. Run the app:

```powershell
python app.py
```

7. Open in a browser:

```
http://127.0.0.1:5000
```

### Notes

- `files.db` and the `data/` folder are created automatically on first run.
- Stop the server with `Ctrl + C`.
- No `config/.env` or `config/deploy.config` is required locally — `app.py` defaults to host `127.0.0.1`, port `5000`, and a relative database path.
- Enable auto-reload while developing:

```powershell
$env:FLASK_DEBUG = "true"
python app.py
```

### Quick start (after first setup)

```powershell
cd "d:\Projek-Siti\prototype\docs_management\projects\Doc_M"; .\venv\Scripts\Activate.ps1; python app.py
```
