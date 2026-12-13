from flask import Flask, jsonify

app = Flask(__name__)

USERS = [
    {"id": 1, "name": "Nguyen Minh Nhat", "role": "DevOps Engineer"},
    {"id": 2, "name": "Tran Thi Binh", "role": "Backend Developer"},
]


@app.route("/health", methods=["GET"])
def health():
    return jsonify({"status": "ok", "service": "user-service"}), 200


@app.route("/users", methods=["GET"])
def get_users():
    return jsonify(USERS), 200


@app.route("/users/<int:user_id>", methods=["GET"])
def get_user(user_id):
    user = next((u for u in USERS if u["id"] == user_id), None)
    if user is None:
        return jsonify({"error": "User not found"}), 404
    return jsonify(user), 200


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
