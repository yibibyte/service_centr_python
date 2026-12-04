import csv
import io
import os
import secrets
from contextlib import closing

import psycopg2
from flask import Flask, Response, jsonify, request
from psycopg2 import errors

DB_CONFIG = {
    "host": os.getenv("DB_HOST", "localhost"),
    "port": int(os.getenv("DB_PORT", 5432)),
    "dbname": os.getenv("DB_NAME", "service_center"),
    "user": os.getenv("DB_USER", "postgres"),
    "password": os.getenv("DB_PASSWORD", "postgres"),
}

API_KEY = os.getenv("API_KEY", "secret-key-123")

app = Flask(__name__)


def get_conn():
    return closing(psycopg2.connect(**DB_CONFIG))


def error(text, code=400):
    return jsonify({"error": text}), code

## Требует ключ X-API-KEY
def check_api_key():
    provided = request.headers.get("X-API-KEY") or ""
    return secrets.compare_digest(provided, API_KEY)


def row_to_dict(cur):
    cols = [d[0] for d in cur.description]
    return [dict(zip(cols, row)) for row in cur.fetchall()]


# ---------- Клиенты ----------


@app.get("/api/clients")
def list_clients():
    if not check_api_key():
        return error("Не авторизован: требуется X-API-KEY", 401)

    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(
            "SELECT client_id, full_name, phone, email, created_at "
            "FROM clients ORDER BY client_id"
        )
        return jsonify(row_to_dict(cur)), 200


@app.post("/api/clients")
def create_client():
    if not check_api_key():
        return error("Не авторизован: требуется X-API-KEY", 401)

    data = request.get_json(silent=True) or {}
    name = (data.get("full_name") or "").strip()
    phone = (data.get("phone") or "").strip()

    if not name or not phone:
        return error("Поля full_name и phone обязательны", 400)

    try:
        with get_conn() as conn, conn.cursor() as cur:
            cur.execute(
                "INSERT INTO clients (full_name, phone, email) "
                "VALUES (%s, %s, %s) RETURNING client_id",
                (name, phone, data.get("email")),
            )
            new_id = cur.fetchone()[0]
            conn.commit()
            return jsonify({"client_id": new_id}), 201
    except errors.UniqueViolation:
        return error(f"Клиент с телефоном {phone} уже существует", 400)


# ---------- Заявки ----------


@app.get("/api/requests")
def list_requests():
    if not check_api_key():
        return error("Не авторизован: требуется X-API-KEY", 401)

    sql = """
        SELECT r.request_id, r.created_at, r.description, r.warranty,
               r.price, r.completion_date, c.full_name AS client,
               d.model AS device, e.full_name AS executor, s.name AS status
        FROM requests r
        JOIN clients c ON c.client_id = r.client_id
        JOIN devices d ON d.device_id = r.device_id
        LEFT JOIN executors e ON e.executor_id = r.executor_id
        JOIN statuses s ON s.status_id = r.status_id
        WHERE 1=1
    """
    params = []

    if sid := request.args.get("status_id"):
        sql += " AND r.status_id = %s"
        params.append(sid)

    if df := request.args.get("date_from"):
        sql += " AND r.created_at::date >= %s"
        params.append(df)

    if dt := request.args.get("date_to"):
        sql += " AND r.created_at::date <= %s"
        params.append(dt)

    sort = (
        "r.created_at DESC"
        if request.args.get("sort") == "-date"
        else "r.created_at ASC"
    )
    sql += f" ORDER BY {sort}"

    try:
        with get_conn() as conn, conn.cursor() as cur:
            cur.execute(sql, params)
            return jsonify(row_to_dict(cur)), 200
    except errors.DataError:
        return error("Неверный формат параметров фильтрации", 400)


@app.post("/api/requests")
def create_request():
    if not check_api_key():
        return error("Не авторизован: требуется X-API-KEY", 401)

    data = request.get_json(silent=True) or {}
    required = ["client_id", "device_id", "description"]

    if any(not data.get(f) for f in required):
        return error("Обязательные поля: client_id, device_id, description", 400)

    try:
        with get_conn() as conn, conn.cursor() as cur:
            cur.execute(
                "SELECT 1 FROM clients WHERE client_id = %s",
                (data["client_id"],),
            )
            if cur.fetchone() is None:
                return error("Клиент не найден", 404)

            cur.execute(
                "SELECT 1 FROM devices WHERE device_id = %s",
                (data["device_id"],),
            )
            if cur.fetchone() is None:
                return error("Устройство не найдено", 404)

            cur.execute("SELECT status_id FROM statuses WHERE name = 'Новая'")
            status_row = cur.fetchone()
            if status_row is None:
                return error("Начальный статус 'Новая' не настроен в БД", 500)
            status_id = status_row[0]

            cur.execute(
                """
                INSERT INTO requests (client_id, device_id, status_id, description, warranty)
                VALUES (%s, %s, %s, %s, %s)
                RETURNING request_id
                """,
                (
                    data["client_id"],
                    data["device_id"],
                    status_id,
                    data["description"],
                    bool(data.get("warranty", False)),
                ),
            )
            new_id = cur.fetchone()[0]
            conn.commit()
            return jsonify({"request_id": new_id, "status": "Новая"}), 201
    except (errors.ForeignKeyViolation, errors.DataError):
        return error("Некорректные данные или связанная запись не найдена", 400)


@app.put("/api/requests/<int:rid>")
def update_request(rid):
    if not check_api_key():
        return error("Не авторизован: требуется X-API-KEY", 401)

    data = request.get_json(silent=True) or {}

    if "executor_id" not in data:
        return error("Поле executor_id обязательно", 400)

    executor_id = data["executor_id"]

    try:
        with get_conn() as conn, conn.cursor() as cur:
            if executor_id is not None:
                cur.execute(
                    "SELECT 1 FROM executors WHERE executor_id = %s",
                    (executor_id,),
                )
                if cur.fetchone() is None:
                    return error("Исполнитель не найден", 404)

            cur.execute(
                "UPDATE requests SET executor_id = %s WHERE request_id = %s",
                (executor_id, rid),
            )
            if cur.rowcount == 0:
                return error("Заявка не найдена", 404)

            conn.commit()
            return jsonify({"request_id": rid, "executor_id": executor_id}), 200
    except errors.DataError:
        return error("Некорректный формат executor_id", 400)


@app.post("/api/requests/<int:rid>/status")
def change_status(rid):
    if not check_api_key():
        return error("Не авторизован: требуется X-API-KEY", 401)

    data = request.get_json(silent=True) or {}

    if "status_id" not in data:
        return error("Поле status_id обязательно", 400)

    try:
        with get_conn() as conn, conn.cursor() as cur:
            cur.execute(
                "SELECT 1 FROM statuses WHERE status_id = %s",
                (data["status_id"],),
            )
            if cur.fetchone() is None:
                return error("Статус не найден", 404)

            cur.execute(
                "UPDATE requests SET status_id = %s WHERE request_id = %s",
                (data["status_id"], rid),
            )
            if cur.rowcount == 0:
                return error("Заявка не найдена", 404)

            conn.commit()
            return jsonify({"request_id": rid, "status_id": data["status_id"]}), 200
    except errors.DataError:
        return error("Некорректный формат status_id", 400)


@app.get("/api/requests/export")
def export_csv():
    if not check_api_key():
        return error("Не авторизован: требуется X-API-KEY", 401)

    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(
            """
            SELECT r.request_id, r.created_at, c.full_name, c.phone,
                   d.type, d.model, r.description, s.name, r.price
            FROM requests r
            JOIN clients c ON c.client_id = r.client_id
            JOIN devices d ON d.device_id = r.device_id
            JOIN statuses s ON s.status_id = r.status_id
            ORDER BY r.created_at
            """
        )
        buf = io.StringIO()
        buf.write("\ufeff")  # BOM для корректного открытия в Excel
        w = csv.writer(buf, delimiter=";")
        w.writerow(
            [
                "Номер",
                "Дата",
                "Клиент",
                "Телефон",
                "Тип",
                "Модель",
                "Описание",
                "Статус",
                "Стоимость",
            ]
        )
        w.writerows(cur.fetchall())

        return Response(
            buf.getvalue(),
            mimetype="text/csv; charset=utf-8",
            headers={"Content-Disposition": "attachment; filename=report.csv"},
        )


if __name__ == "__main__":
    app.run(port=5000, debug=os.getenv("FLASK_DEBUG", "false").lower() == "true")