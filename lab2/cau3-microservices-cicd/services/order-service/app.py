import os
import requests
from flask import Flask, jsonify

app = Flask(__name__)

USER_SERVICE_URL = os.getenv("USER_SERVICE_URL", "http://user-service:5000")

ORDERS = [
    {"order_id": 101, "user_id": 1, "item": "AWS Cloud Credits", "price": 50},
    {"order_id": 102, "user_id": 2, "item": "Kubernetes Cluster Plan", "price": 120},
]


@app.route("/health", methods=["GET"])
def health():
    return jsonify({"status": "ok", "service": "order-service"}), 200


@app.route("/orders", methods=["GET"])
def get_orders():
    enriched_orders = []
    for order in ORDERS:
        user_name = "Unknown"
        try:
            resp = requests.get(f"{USER_SERVICE_URL}/users/{order['user_id']}", timeout=2)
            if resp.status_code == 200:
                user_name = resp.json().get("name", "Unknown")
        except requests.RequestException:
            user_name = "Unavailable"

        enriched_orders.append({**order, "customer_name": user_name})

    return jsonify(enriched_orders), 200


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5001)
