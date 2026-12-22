"""Small registration API for the Docker Compose lab (project 04).

New code (Dec 2026). It replaces the lab's Spring Boot image, which was retired because
a database password was baked into it. Design rules this version follows:
  - no credential in the image or the source: the password is read from a Docker secret
    file at run time (DB_PASSWORD_FILE);
  - the API never accepts or stores user passwords: only a name and an e-mail address;
  - the schema is created if missing and never dropped (the old image dropped its tables
    at every start);
  - Python standard library + psycopg only, so the whole app can be read in a few minutes.
"""
import json
import os
import re
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import psycopg

EMAIL = re.compile(r"^[^@\s]{1,64}@[^@\s]{1,190}\.[A-Za-z]{2,}$")


def read_secret(path):
    with open(path, encoding="utf-8") as f:
        return f.read().strip()


def connect():
    return psycopg.connect(
        host=os.environ.get("DB_HOST", "postgres"),
        dbname=os.environ.get("DB_NAME", "registration"),
        user=os.environ.get("DB_USER", "appuser"),
        password=read_secret(os.environ.get("DB_PASSWORD_FILE", "/run/secrets/db_password")),
        connect_timeout=5,
        autocommit=True,
    )


def init_schema():
    for attempt in range(30):  # PostgreSQL may still be starting
        try:
            with connect() as conn:
                conn.execute(
                    """CREATE TABLE IF NOT EXISTS app_user (
                           id SERIAL PRIMARY KEY,
                           name VARCHAR(100) NOT NULL,
                           email VARCHAR(254) NOT NULL UNIQUE,
                           created_at TIMESTAMPTZ NOT NULL DEFAULT now())"""
                )
            return
        except psycopg.OperationalError as exc:
            print(f"database not ready ({attempt + 1}/30): {exc.__class__.__name__}", flush=True)
            time.sleep(2)
    raise SystemExit("database unreachable")


class Handler(BaseHTTPRequestHandler):
    server_version = "registration-api"
    sys_version = ""

    def send_json(self, code, body):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/api/health":
            try:
                with connect() as conn:
                    conn.execute("SELECT 1")
                self.send_json(200, {"status": "ok", "database": "ok"})
            except psycopg.Error:
                self.send_json(503, {"status": "degraded", "database": "unreachable"})
        elif self.path == "/api/users":
            with connect() as conn:
                rows = conn.execute("SELECT id, name, email FROM app_user ORDER BY id").fetchall()
            self.send_json(200, [{"id": r[0], "name": r[1], "email": r[2]} for r in rows])
        else:
            self.send_json(404, {"error": "not found"})

    def do_POST(self):
        if self.path != "/api/users":
            self.send_json(404, {"error": "not found"})
            return
        length = int(self.headers.get("Content-Length") or 0)
        if length <= 0 or length > 4096:
            self.send_json(400, {"error": "body must be 1 to 4096 bytes"})
            return
        try:
            body = json.loads(self.rfile.read(length))
        except ValueError:
            self.send_json(400, {"error": "invalid JSON"})
            return
        if not isinstance(body, dict):
            self.send_json(400, {"error": "expected a JSON object"})
            return
        name, email = str(body.get("name", "")).strip(), str(body.get("email", "")).strip()
        extra = sorted(set(body) - {"name", "email"})
        if extra:
            self.send_json(400, {"error": f"unexpected fields: {', '.join(extra)}"})
            return
        if not (1 <= len(name) <= 100) or not EMAIL.match(email):
            self.send_json(400, {"error": "name (1-100 chars) and a valid email are required"})
            return
        try:
            with connect() as conn:
                row = conn.execute(
                    "INSERT INTO app_user (name, email) VALUES (%s, %s) RETURNING id", (name, email)
                ).fetchone()
        except psycopg.errors.UniqueViolation:
            self.send_json(409, {"error": "email already registered"})
            return
        self.send_json(201, {"id": row[0], "name": name, "email": email})

    def log_message(self, fmt, *args):  # one line per request, no request bodies
        print(f"{self.address_string()} {fmt % args}", flush=True)


if __name__ == "__main__":
    init_schema()
    print("registration API listening on :8080", flush=True)
    ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
