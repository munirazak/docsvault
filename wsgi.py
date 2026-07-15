"""WSGI entry point for production servers (Gunicorn)."""

import database as db
from app import app

db.init_db()
