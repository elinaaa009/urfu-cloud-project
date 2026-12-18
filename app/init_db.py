"""Создаёт таблицу tasks в YDB. Безопасно запускать повторно."""
from config import Config
from storage import YdbStorage

if __name__ == "__main__":
    YdbStorage(Config).create_table()
    print("Таблица tasks готова")
