import os
import sqlite3
from pathlib import Path

DB_PATH = Path(os.environ.get("DATABASE_PATH", Path(__file__).parent / "files.db"))

CREATE_TABLE_SQL = """
CREATE TABLE IF NOT EXISTS files (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    role TEXT,
    execution TEXT,
    others TEXT,
    topic TEXT,
    title TEXT,
    filename TEXT,
    extension TEXT,
    mime_type TEXT,
    file_data BLOB,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
"""


def get_connection():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    return conn


def init_db():
    DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    with get_connection() as conn:
        conn.execute(CREATE_TABLE_SQL)
        conn.commit()


def insert_file(
    role,
    execution,
    others,
    topic,
    title,
    filename,
    extension,
    mime_type,
    file_data,
):
    with get_connection() as conn:
        cursor = conn.execute(
            """
            INSERT INTO files (
                role, execution, others, topic, title,
                filename, extension, mime_type, file_data
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                role,
                execution,
                others,
                topic,
                title,
                filename,
                extension,
                mime_type,
                file_data,
            ),
        )
        conn.commit()
        return cursor.lastrowid


def list_files():
    with get_connection() as conn:
        rows = conn.execute(
            """
            SELECT id, role, execution, others, topic, title,
                   filename, extension, mime_type, created_at
            FROM files
            ORDER BY created_at DESC
            """
        ).fetchall()
        return [dict(row) for row in rows]


def get_file(file_id):
    with get_connection() as conn:
        row = conn.execute(
            "SELECT * FROM files WHERE id = ?",
            (file_id,),
        ).fetchone()
        return dict(row) if row else None
