"""
Minimal sample "payments" API — just enough to prove the whole pipeline
works end-to-end (ALB health checks, ECS, RDS connectivity, Secrets Manager
injection). Replace with your real application logic.
"""
import os
from datetime import datetime, timezone

import psycopg2
from flask import Flask, jsonify, request

app = Flask(__name__)

DB_HOST = os.environ.get("DB_HOST")
DB_NAME = os.environ.get("DB_NAME")
DB_USERNAME = os.environ.get("DB_USERNAME")
DB_PASSWORD = os.environ.get("DB_PASSWORD")


def get_connection():
    return psycopg2.connect(
        host=DB_HOST, dbname=DB_NAME, user=DB_USERNAME, password=DB_PASSWORD, connect_timeout=5
    )


@app.route("/health")
def health():
    # ALB target group hits this path - must return fast, no DB dependency,
    # so a slow/failing database doesn't take down healthy containers.
    #return jsonify(status="ok", time=datetime.now(timezone.utc).isoformat()), 200
    #return jsonify(status="ok", version="v2", time=datetime.now(timezone.utc).isoformat()), 200
    return jsonify(status="ok", version="v2-oidc-fixed", time=datetime.now(timezone.utc).isoformat()), 200


@app.route("/db-health")
def db_health():
    # Separate endpoint to verify DB connectivity/secrets wiring specifically.
    try:
        conn = get_connection()
        conn.close()
        return jsonify(status="db connection ok"), 200
    except Exception as exc:  # noqa: BLE001
        return jsonify(status="db connection failed", error=str(exc)), 500


@app.route("/transactions", methods=["POST"])
def create_transaction():
    payload = request.get_json(force=True)
    amount = payload.get("amount")
    currency = payload.get("currency", "USD")
    if amount is None:
        return jsonify(error="amount is required"), 400

    conn = get_connection()
    cur = conn.cursor()
    cur.execute(
        """
        CREATE TABLE IF NOT EXISTS transactions (
            id SERIAL PRIMARY KEY,
            amount NUMERIC NOT NULL,
            currency TEXT NOT NULL,
            created_at TIMESTAMPTZ DEFAULT now()
        )
        """
    )
    cur.execute(
        "INSERT INTO transactions (amount, currency) VALUES (%s, %s) RETURNING id",
        (amount, currency),
    )
    txn_id = cur.fetchone()[0]
    conn.commit()
    cur.close()
    conn.close()
    return jsonify(id=txn_id, amount=amount, currency=currency), 201


@app.route("/transactions", methods=["GET"])
def list_transactions():
    conn = get_connection()
    cur = conn.cursor()
    cur.execute("SELECT id, amount, currency, created_at FROM transactions ORDER BY id DESC LIMIT 50")
    rows = cur.fetchall()
    cur.close()
    conn.close()
    return jsonify([
        {"id": r[0], "amount": str(r[1]), "currency": r[2], "created_at": r[3].isoformat()}
        for r in rows
    ])


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", 8080)))
