import pytest

from app import create_app
from storage import MemoryStorage


@pytest.fixture
def client():
    return create_app(MemoryStorage()).test_client()


def test_health(client):
    r = client.get("/health")
    assert r.status_code == 200 and r.json["status"] == "ok"


def test_full_crud_cycle(client):
    # Create
    r = client.post("/api/tasks", json={"title": "Купить молоко", "description": "2 л"})
    assert r.status_code == 201
    tid = r.json["id"]

    # Read
    assert client.get(f"/api/tasks/{tid}").json["title"] == "Купить молоко"
    assert len(client.get("/api/tasks").json) == 1

    # Update одного поля
    r = client.put(f"/api/tasks/{tid}", json={"title": "Купить кефир"})
    assert r.status_code == 200 and r.json["title"] == "Купить кефир"
    assert r.json["description"] == "2 л"  # остальное не тронуто
    assert client.get(f"/api/tasks/{tid}").json["title"] == "Купить кефир"

    # Delete
    assert client.delete(f"/api/tasks/{tid}").status_code == 204
    assert client.get(f"/api/tasks/{tid}").status_code == 404
    assert client.get("/api/tasks").json == []


def test_validation(client):
    assert client.post("/api/tasks", json={}).status_code == 400
    assert client.post("/api/tasks", json={"title": "  "}).status_code == 400
    r = client.post("/api/tasks", json={"title": "x"})
    assert client.put(f"/api/tasks/{r.json['id']}", json={}).status_code == 400


def test_not_found(client):
    assert client.get("/api/tasks/nope").status_code == 404
    assert client.put("/api/tasks/nope", json={"title": "a"}).status_code == 404
    assert client.delete("/api/tasks/nope").status_code == 404
