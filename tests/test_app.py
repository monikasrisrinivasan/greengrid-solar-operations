from app.app import create_app
import pytest

@pytest.fixture
def client():
    app = create_app()
    app.config["TESTING"] = True
    app.config["FAIL_MODE"] = False
    return app.test_client()

def test_health(client):
    assert client.get("/health").status_code == 200

def test_facility_count(client):
    assert len(client.get("/api/facilities").json) == 3

def test_total_generation(client):
    assert client.get("/api/summary").json["total_generation_kw"] == 690

def test_facility_api(client):
    assert client.get("/api/facilities").json[2]["status"] == "Offline"

def test_failure_detection(client):
    client.application.config["FAIL_MODE"] = True
    assert client.get("/health").status_code == 503
