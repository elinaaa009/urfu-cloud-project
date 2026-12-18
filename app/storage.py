"""Слой хранения данных.

Приложение работает с интерфейсом TaskStorage и не знает, что внутри:
память (для разработки и тестов) или Serverless YDB (для облака).
"""
import uuid
from abc import ABC, abstractmethod
from datetime import datetime, timezone
from typing import Optional

from config import Config


def _now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


class TaskStorage(ABC):
    @abstractmethod
    def create(self, title: str, description: str) -> dict: ...

    @abstractmethod
    def get(self, task_id: str) -> Optional[dict]: ...

    @abstractmethod
    def list(self) -> list: ...

    @abstractmethod
    def update(self, task_id: str, fields: dict) -> Optional[dict]: ...

    @abstractmethod
    def delete(self, task_id: str) -> bool: ...


class MemoryStorage(TaskStorage):
    """Хранилище в памяти. Данные теряются при перезапуске: только для разработки."""

    def __init__(self):
        self._data = {}

    def create(self, title, description):
        task = {"id": str(uuid.uuid4()), "title": title,
                "description": description, "created_at": _now()}
        self._data[task["id"]] = task
        return dict(task)

    def get(self, task_id):
        task = self._data.get(task_id)
        return dict(task) if task else None

    def list(self):
        return sorted((dict(t) for t in self._data.values()),
                      key=lambda t: t["created_at"])

    def update(self, task_id, fields):
        task = self._data.get(task_id)
        if not task:
            return None
        task.update(fields)
        return dict(task)

    def delete(self, task_id):
        return self._data.pop(task_id, None) is not None


class YdbStorage(TaskStorage):
    """Хранилище в Yandex Serverless YDB (Query Service, ydb SDK 3.x)."""

    TABLE = "tasks"

    def __init__(self, cfg: Config):
        import ydb  # импорт здесь, чтобы memory-режим работал без YDB

        self._ydb = ydb
        if not cfg.YDB_ENDPOINT or not cfg.YDB_DATABASE:
            raise RuntimeError("Задайте YDB_ENDPOINT и YDB_DATABASE")

        if cfg.YDB_AUTH == "metadata":
            creds = ydb.iam.MetadataUrlCredentials()
        elif cfg.YDB_AUTH == "key_file":
            if not cfg.YDB_SA_KEY_FILE:
                raise RuntimeError("Задайте YDB_SA_KEY_FILE")
            creds = ydb.iam.ServiceAccountCredentials.from_file(cfg.YDB_SA_KEY_FILE)
        else:
            raise RuntimeError(f"Неизвестный YDB_AUTH: {cfg.YDB_AUTH}")

        self._driver = ydb.Driver(
            endpoint=cfg.YDB_ENDPOINT,
            database=cfg.YDB_DATABASE,
            credentials=creds,
        )
        self._driver.wait(timeout=10, fail_fast=True)
        self._pool = ydb.QuerySessionPool(self._driver)

    def _run(self, query, params=None):
        return self._pool.execute_with_retries(query, params)

    def create_table(self):
        self._run(f"""
            CREATE TABLE IF NOT EXISTS {self.TABLE} (
                id Utf8,
                title Utf8,
                description Utf8,
                created_at Utf8,
                PRIMARY KEY (id)
            );
        """)

    @staticmethod
    def _row(r) -> dict:
        return {"id": r["id"], "title": r["title"],
                "description": r["description"], "created_at": r["created_at"]}

    def create(self, title, description):
        t = self._ydb.PrimitiveType.Utf8
        task = {"id": str(uuid.uuid4()), "title": title,
                "description": description, "created_at": _now()}
        self._run(
            f"""
            DECLARE $id AS Utf8; DECLARE $title AS Utf8;
            DECLARE $description AS Utf8; DECLARE $created_at AS Utf8;
            UPSERT INTO {self.TABLE} (id, title, description, created_at)
            VALUES ($id, $title, $description, $created_at);
            """,
            {"$id": (task["id"], t), "$title": (title, t),
             "$description": (description, t), "$created_at": (task["created_at"], t)},
        )
        return task

    def get(self, task_id):
        t = self._ydb.PrimitiveType.Utf8
        res = self._run(
            f"""
            DECLARE $id AS Utf8;
            SELECT id, title, description, created_at FROM {self.TABLE} WHERE id = $id;
            """,
            {"$id": (task_id, t)},
        )
        rows = res[0].rows
        return self._row(rows[0]) if rows else None

    def list(self):
        res = self._run(
            f"SELECT id, title, description, created_at FROM {self.TABLE} ORDER BY created_at;"
        )
        return [self._row(r) for r in res[0].rows]

    def update(self, task_id, fields):
        current = self.get(task_id)
        if not current:
            return None
        current.update(fields)
        t = self._ydb.PrimitiveType.Utf8
        self._run(
            f"""
            DECLARE $id AS Utf8; DECLARE $title AS Utf8; DECLARE $description AS Utf8;
            UPDATE {self.TABLE} SET title = $title, description = $description
            WHERE id = $id;
            """,
            {"$id": (task_id, t), "$title": (current["title"], t),
             "$description": (current["description"], t)},
        )
        return current

    def delete(self, task_id):
        if self.get(task_id) is None:
            return False
        t = self._ydb.PrimitiveType.Utf8
        self._run(
            f"DECLARE $id AS Utf8; DELETE FROM {self.TABLE} WHERE id = $id;",
            {"$id": (task_id, t)},
        )
        return True


def make_storage(cfg: Config = Config) -> TaskStorage:
    if cfg.STORAGE_BACKEND == "memory":
        return MemoryStorage()
    if cfg.STORAGE_BACKEND == "ydb":
        return YdbStorage(cfg)
    raise RuntimeError(f"Неизвестный STORAGE_BACKEND: {cfg.STORAGE_BACKEND}")
