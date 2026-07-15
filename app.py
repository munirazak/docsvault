import os
import base64
import mimetypes
from pathlib import Path

from flask import Flask, flash, jsonify, redirect, render_template, request, url_for

import database as db

app = Flask(__name__)
app.secret_key = os.environ.get("SECRET_KEY", "dev-change-me-in-production")

ALLOWED_EXTENSIONS = {".txt", ".docx"}
MIME_TYPES = {
    ".txt": "text/plain",
    ".docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
}

ROLES = ["Developer", "Tester", "ProjectManager", "Devops"]
TOPICS = [
    "Almalinux",
    "Git",
    "Cloudflared",
    "SpringBoot",
    "Python",
    "Firewall",
    "GoogleCloud",
    "Database",
    "SpecificProject",
]
EXECUTIONS = [
    "DailyBackup",
    "Configuration",
    "Implementation",
    "Development",
    "Infrastructure",
    "Platform",
    "Cloud",
    "ProjectPlan",
    "Database",
    "Performance",
    "QualityAssurance",
]


def allowed_file(filename):
    return Path(filename).suffix.lower() in ALLOWED_EXTENSIONS


def parse_multi_select(form_values, allowed_options):
    allowed = set(allowed_options)
    selected = [value for value in form_values if value in allowed]
    return ", ".join(selected)


def build_metadata(record):
    return "::".join(
        [
            record.get("role") or "",
            record.get("execution") or "",
            record.get("others") or "",
            record.get("topic") or "",
            record.get("title") or "",
            record.get("filename") or "",
            record.get("extension") or "",
            record.get("mime_type") or "",
        ]
    )


@app.before_request
def ensure_db():
    if not app.config.get("DB_INITIALIZED"):
        db.init_db()
        app.config["DB_INITIALIZED"] = True


@app.route("/")
def index():
    files = db.list_files()
    return render_template(
        "index.html",
        files=files,
        roles=ROLES,
        topics=TOPICS,
        executions=EXECUTIONS,
    )


@app.route("/upload", methods=["POST"])
def upload():
    role = parse_multi_select(request.form.getlist("role"), ROLES)
    execution = parse_multi_select(request.form.getlist("execution"), EXECUTIONS)
    others = request.form.get("others", "").strip()
    topic = parse_multi_select(request.form.getlist("topic"), TOPICS)
    title = request.form.get("title", "").strip()
    uploaded = request.files.get("file")

    if not uploaded or not uploaded.filename:
        flash("Please select a file to upload.", "error")
        return redirect(url_for("index"))

    filename = Path(uploaded.filename).name
    extension = Path(filename).suffix.lower().lstrip(".")

    if not allowed_file(filename):
        flash("Only .txt and .docx files are supported.", "error")
        return redirect(url_for("index"))

    raw_bytes = uploaded.read()
    if not raw_bytes:
        flash("The selected file is empty.", "error")
        return redirect(url_for("index"))

    mime_type = MIME_TYPES.get(f".{extension}") or mimetypes.guess_type(filename)[0] or "application/octet-stream"
    file_data = base64.b64encode(raw_bytes)

    file_id = db.insert_file(
        role=role,
        execution=execution,
        others=others,
        topic=topic,
        title=title,
        filename=filename,
        extension=extension,
        mime_type=mime_type,
        file_data=file_data,
    )

    flash(f'File "{filename}" uploaded successfully (ID: {file_id}).', "success")
    return redirect(url_for("index"))


@app.route("/api/files/<int:file_id>")
def api_file(file_id):
    record = db.get_file(file_id)
    if not record:
        return jsonify({"error": "File not found"}), 404

    file_data = record["file_data"]
    if isinstance(file_data, bytes):
        file_data_b64 = file_data.decode("ascii")
    else:
        file_data_b64 = file_data

    return jsonify(
        {
            "metadata": build_metadata(record),
            "file_data": file_data_b64,
        }
    )


@app.route("/download/<int:file_id>")
def download(file_id):
    from flask import Response

    record = db.get_file(file_id)
    if not record:
        flash("File not found.", "error")
        return redirect(url_for("index"))

    raw_bytes = base64.b64decode(record["file_data"])
    return Response(
        raw_bytes,
        mimetype=record["mime_type"],
        headers={
            "Content-Disposition": f'attachment; filename="{record["filename"]}"',
        },
    )


if __name__ == "__main__":
    db.init_db()
    debug = os.environ.get("FLASK_DEBUG", "false").lower() in ("1", "true", "yes")
    host = os.environ.get("HOST", "127.0.0.1")
    port = int(os.environ.get("PORT", "5000"))
    app.run(debug=debug, host=host, port=port)
