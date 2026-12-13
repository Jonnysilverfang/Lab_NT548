import os
import time
import requests
from flask import Flask, Response, g, jsonify, request
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

app = Flask(__name__)
SERVICE_NAME = "order-service"

USER_SERVICE_URL = os.getenv("USER_SERVICE_URL", "http://user-service:5000")
PRODUCT_SERVICE_URL = os.getenv("PRODUCT_SERVICE_URL", "http://product-service:5002")

REQUEST_COUNT = Counter(
    "http_requests_total",
    "Total HTTP requests",
    ["service", "method", "endpoint", "http_status"],
)
REQUEST_LATENCY = Histogram(
    "http_request_duration_seconds",
    "HTTP request latency in seconds",
    ["service", "method", "endpoint"],
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5),
)

ORDERS = [
    {"order_id": 101, "user_id": 1, "product_id": 10, "quantity": 2},
    {"order_id": 102, "user_id": 2, "product_id": 20, "quantity": 1},
]


@app.before_request
def start_timer():
    g.start_time = time.perf_counter()


@app.after_request
def record_metrics(response):
    if request.path != "/metrics":
        elapsed = time.perf_counter() - getattr(g, "start_time", time.perf_counter())
        endpoint = request.url_rule.rule if request.url_rule else request.path
        REQUEST_LATENCY.labels(SERVICE_NAME, request.method, endpoint).observe(elapsed)
        REQUEST_COUNT.labels(SERVICE_NAME, request.method, endpoint, str(response.status_code)).inc()
    return response


@app.route("/health", methods=["GET"])
def health():
    return jsonify({"status": "ok", "service": SERVICE_NAME}), 200


@app.route("/orders", methods=["GET"])
def get_orders():
    enriched = []
    for order in ORDERS:
        customer = "Unknown"
        product_name = "Unknown"
        unit_price = 0
        try:
            u_res = requests.get(f"{USER_SERVICE_URL}/users/{order['user_id']}", timeout=2)
            if u_res.status_code == 200:
                customer = u_res.json().get("name", "Unknown")
        except requests.RequestException:
            customer = "Unavailable"

        try:
            p_res = requests.get(f"{PRODUCT_SERVICE_URL}/products/{order['product_id']}", timeout=2)
            if p_res.status_code == 200:
                p_data = p_res.json()
                product_name = p_data.get("name", "Unknown")
                unit_price = p_data.get("price", 0)
        except requests.RequestException:
            product_name = "Unavailable"

        enriched.append({
            **order,
            "customer_name": customer,
            "product_name": product_name,
            "total_price": unit_price * order["quantity"],
        })
    return jsonify(enriched), 200


@app.route("/simulate-error", methods=["GET"])
def simulate_error():
    time.sleep(0.1)
    return jsonify({"error": "Simulated HTTP 500 error for Alertmanager firing test"}), 500


@app.route("/metrics", methods=["GET"])
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5001)
