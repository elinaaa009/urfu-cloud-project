"""Конфигурация приложения. Все параметры берутся из переменных окружения."""
import os

try:
    from dotenv import load_dotenv
    load_dotenv()
except ImportError:  # python-dotenv необязателен на ВМ
    pass


class Config:
    STORAGE_BACKEND = os.getenv("STORAGE_BACKEND", "memory").lower()
    PORT = int(os.getenv("PORT", "8080"))
    STATIC_BASE_URL = os.getenv("STATIC_BASE_URL", "").rstrip("/")

    YDB_ENDPOINT = os.getenv("YDB_ENDPOINT", "")
    YDB_DATABASE = os.getenv("YDB_DATABASE", "")
    YDB_AUTH = os.getenv("YDB_AUTH", "metadata").lower()
    YDB_SA_KEY_FILE = os.getenv("YDB_SA_KEY_FILE", "")
