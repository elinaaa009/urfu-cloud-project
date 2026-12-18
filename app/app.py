"""Flask-приложение: CRUD для сущности Task + /health."""
from flask import Flask, jsonify, request

from config import Config
from storage import TaskStorage, make_storage


def create_app(storage: TaskStorage = None) -> Flask:
    app = Flask(__name__)
    app.json.ensure_ascii = False
    store = storage or make_storage(Config)

    # CORS: статика может грузиться с другого домена (бакет Object Storage),
    # а фронтенд из бакета обращается к API через балансировщик.
    @app.after_request
    def add_cors(resp):
        resp.headers["Access-Control-Allow-Origin"] = "*"
        resp.headers["Access-Control-Allow-Methods"] = "GET, POST, PUT, DELETE, OPTIONS"
        resp.headers["Access-Control-Allow-Headers"] = "Content-Type"
        return resp

    @app.route("/api/<path:_>", methods=["OPTIONS"])
    def preflight(_):
        return "", 204

    def bad_request(msg):
        return jsonify(error=msg), 400

    @app.get("/health")
    def health():
        # Для ALB: быстрый ответ без обращения к БД.
        return jsonify(status="ok", backend=Config.STORAGE_BACKEND), 200

    @app.get("/api/config")
    def public_config():
        """Фронтенд может узнать, откуда брать статику."""
        return jsonify(static_base_url=Config.STATIC_BASE_URL)

    # ---- Create ----
    @app.post("/api/tasks")
    def create_task():
        data = request.get_json(silent=True) or {}
        title = str(data.get("title", "")).strip()
        if not title:
            return bad_request("Поле title обязательно")
        task = store.create(title, str(data.get("description", "")))
        return jsonify(task), 201

    # ---- Read ----
    @app.get("/api/tasks")
    def list_tasks():
        return jsonify(store.list())

    @app.get("/api/tasks/<task_id>")
    def get_task(task_id):
        task = store.get(task_id)
        if not task:
            return jsonify(error="Не найдено"), 404
        return jsonify(task)

    # ---- Update ----
    @app.route("/api/tasks/<task_id>", methods=["PUT", "PATCH"])
    def update_task(task_id):
        data = request.get_json(silent=True) or {}
        fields = {}
        if "title" in data:
            title = str(data["title"]).strip()
            if not title:
                return bad_request("title не может быть пустым")
            fields["title"] = title
        if "description" in data:
            fields["description"] = str(data["description"])
        if not fields:
            return bad_request("Нет полей для изменения (title, description)")
        task = store.update(task_id, fields)
        if not task:
            return jsonify(error="Не найдено"), 404
        return jsonify(task)

    # ---- Delete ----
    @app.delete("/api/tasks/<task_id>")
    def delete_task(task_id):
        if not store.delete(task_id):
            return jsonify(error="Не найдено"), 404
        return "", 204

    return app


if __name__ == "__main__":
    create_app().run(host="0.0.0.0", port=Config.PORT)
