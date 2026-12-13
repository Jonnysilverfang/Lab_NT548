import time
from flask import Flask, Response, g, jsonify, request
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

app = Flask(__name__)
SERVICE_NAME = "user-service"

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

USERS = [
    {"id": 1, "name": "Nguyen Minh Nhat", "role": "DevOps Engineer"},
    {"id": 2, "name": "Tran Thi Binh", "role": "SRE Engineer"},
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


@app.route("/users", methods=["GET"])
def get_users():
    return jsonify(USERS), 200


@app.route("/users/<int:user_id>", methods=["GET"])
def get_user(user_id):
    user = next((u for u in USERS if u["id"] == user_id), None)
    if user is None:
        return jsonify({"error": "User not found"}), 404
    return jsonify(user), 200


@app.route("/metrics", methods=["GET"])
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
