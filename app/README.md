# CRUD-приложение (Task) для облачного проекта

Backend: полный CRUD для сущности `Task`, хранение в Yandex Serverless YDB,
эндпоинт `/health` для балансировщика.

## Стек и версии

| Компонент | Версия |
|---|---|
| Python | 3.12 (Ubuntu 24.04) |
| Flask | 3.1.3 |
| gunicorn | 23.0.0 |
| ydb (Python SDK) | 3.38.1 |
| Хранилище | Yandex Serverless YDB |

Зависимости: `requirements.txt`.

## Структура

```
app.py          # Flask-приложение, REST API
storage.py      # интерфейс хранения: MemoryStorage и YdbStorage
config.py       # настройки из переменных окружения
init_db.py      # создание таблицы в YDB
wsgi.py         # точка входа для gunicorn
tests/          # автотесты CRUD
deploy/         # systemd-юнит и скрипт установки на ВМ
.env.example    # пример переменных окружения
```

## Переменные окружения

| Переменная | Описание |
|---|---|
| `STORAGE_BACKEND` | `memory` (разработка) или `ydb` |
| `PORT` | порт приложения, по умолчанию `8080` |
| `STATIC_BASE_URL` | URL статики в Object Storage |
| `YDB_ENDPOINT` | например `grpcs://ydb.serverless.yandexcloud.net:2135` |
| `YDB_DATABASE` | путь БД, например `/ru-central1/<cloud-id>/<db-id>` |
| `YDB_AUTH` | `metadata` (сервисный аккаунт ВМ) или `key_file` |
| `YDB_SA_KEY_FILE` | путь к JSON-ключу (только при `key_file`) |

Секреты и ключи **не коммитим** (`.env` в `.gitignore`).

## Запуск локально (без облака)

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env          # STORAGE_BACKEND=memory по умолчанию
python app.py                 # http://localhost:8080
```

Тесты:

```bash
pytest -v
```

## Запуск локально с YDB

1. Создайте сервисный аккаунт с ролями `ydb.editor` на каталог/базу и авторизованный ключ (JSON).
2. В `.env`:
   ```
   STORAGE_BACKEND=ydb
   YDB_ENDPOINT=grpcs://ydb.serverless.yandexcloud.net:2135
   YDB_DATABASE=/ru-central1/<cloud-id>/<database-id>
   YDB_AUTH=key_file
   YDB_SA_KEY_FILE=/путь/к/key.json
   ```
3. Создайте таблицу и запустите:
   ```bash
   python init_db.py
   python app.py
   ```

## Запуск на ВМ (Ubuntu 24.04)

ВМ должна иметь привязанный сервисный аккаунт с ролью `ydb.editor`
(тогда `YDB_AUTH=metadata` и ключи не нужны).

```bash
# скопировать проект на ВМ, затем:
sudo mkdir -p /opt/crud-app
sudo nano /opt/crud-app/.env      # заполнить по .env.example, STORAGE_BACKEND=ydb, YDB_AUTH=metadata
sudo bash deploy/install.sh
```

Скрипт ставит зависимости, создаёт таблицу, регистрирует и запускает systemd-сервис `crud-app`.

Управление: `sudo systemctl status|restart crud-app`, логи: `journalctl -u crud-app -f`.

## API

| Метод | Путь | Описание |
|---|---|---|
| GET | `/health` | проверка доступности (для ALB), всегда `200` |
| GET | `/api/config` | `{"static_base_url": ...}` |
| POST | `/api/tasks` | создать (`title` обязателен, `description` нет) |
| GET | `/api/tasks` | список |
| GET | `/api/tasks/<id>` | одна запись |
| PUT/PATCH | `/api/tasks/<id>` | изменить `title` и/или `description` |
| DELETE | `/api/tasks/<id>` | удалить |

### Проверка CRUD через curl

```bash
BASE=http://localhost:8080   # или адрес балансировщика

# Create
curl -s -X POST $BASE/api/tasks -H 'Content-Type: application/json' \
     -d '{"title":"Первая задача","description":"проверка"}'
# -> скопируйте id из ответа
ID=<id>

# Read
curl -s $BASE/api/tasks
curl -s $BASE/api/tasks/$ID

# Update (одно поле)
curl -s -X PUT $BASE/api/tasks/$ID -H 'Content-Type: application/json' \
     -d '{"title":"Изменённая задача"}'

# Delete
curl -s -o /dev/null -w "%{http_code}\n" -X DELETE $BASE/api/tasks/$ID   # 204
curl -s $BASE/api/tasks                                                   # записи нет в списке

# Health
curl -fsS $BASE/health
```

Данные сохраняются между запросами и перезапусками приложения (при `STORAGE_BACKEND=ydb`).

## Договорённости с командой

- На ВМ nginx слушает порт **80** и проксирует в gunicorn (`127.0.0.1:8080`). Балансировщик ходит на порт **80**.
- Health check ALB: `GET /health` -> `200`.
- Статика лежит в бакете, её базовый URL приходит через `STATIC_BASE_URL`.
- Включён CORS, поэтому страница из бакета может обращаться к API через ALB.
