from app import app


def test_health():
    client = app.test_client()
    res = client.get("/health")
    assert res.status_code == 200
    assert res.get_json()["service"] == "user-service"


def test_get_users():
    client = app.test_client()
    res = client.get("/users")
    assert res.status_code == 200
    data = res.get_json()
    assert len(data) >= 2
    assert data[0]["id"] == 1


def test_get_single_user():
    client = app.test_client()
    res = client.get("/users/1")
    assert res.status_code == 200
    assert "name" in res.get_json()

    not_found = client.get("/users/999")
    assert not_found.status_code == 404
