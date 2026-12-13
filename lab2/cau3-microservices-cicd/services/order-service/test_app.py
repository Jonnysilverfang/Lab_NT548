from unittest.mock import patch, MagicMock
from app import app


def test_health():
    client = app.test_client()
    res = client.get("/health")
    assert res.status_code == 200
    assert res.get_json()["service"] == "order-service"


@patch("app.requests.get")
def test_get_orders_with_user_enrichment(mock_get):
    mock_resp = MagicMock()
    mock_resp.status_code = 200
    mock_resp.json.return_value = {"id": 1, "name": "Nguyen Minh Nhat"}
    mock_get.return_value = mock_resp

    client = app.test_client()
    res = client.get("/orders")
    assert res.status_code == 200
    data = res.get_json()
    assert len(data) == 2
    assert data[0]["customer_name"] == "Nguyen Minh Nhat"
