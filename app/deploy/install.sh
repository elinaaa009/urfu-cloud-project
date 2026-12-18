#!/usr/bin/env bash
# Установка приложения на ВМ (Ubuntu 24.04). Запускать от root из каталога app/:
#   sudo bash deploy/install.sh
# Требует заранее созданный /opt/crud-app/.env (его создаёт cloud-init, секретов в нём нет).
set -euo pipefail

APP_DIR=/opt/crud-app
SRC_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_USER=vmadmin

apt-get update -y
apt-get install -y python3-venv rsync nginx curl

mkdir -p "$APP_DIR"
rsync -a --exclude '.venv' --exclude '.git' --exclude '.env' "$SRC_DIR"/ "$APP_DIR"/
chown -R "$APP_USER":"$APP_USER" "$APP_DIR"

if [ ! -f "$APP_DIR/.env" ]; then
  echo "Создайте $APP_DIR/.env по образцу .env.example и запустите скрипт снова" >&2
  exit 1
fi

sudo -u "$APP_USER" python3 -m venv "$APP_DIR/.venv"
sudo -u "$APP_USER" "$APP_DIR/.venv/bin/pip" install -r "$APP_DIR/requirements.txt"

# Создать таблицу в YDB. Права сервисного аккаунта могут применяться с задержкой,
# поэтому несколько попыток.
if grep -q '^STORAGE_BACKEND=ydb' "$APP_DIR/.env"; then
  ok=0
  for i in $(seq 1 10); do
    if (cd "$APP_DIR" && sudo -u "$APP_USER" "$APP_DIR/.venv/bin/python" init_db.py); then
      ok=1; break
    fi
    echo "init_db: попытка $i не удалась, жду 15 секунд"; sleep 15
  done
  [ "$ok" = 1 ] || { echo "Не удалось создать таблицу в YDB" >&2; exit 1; }
fi

cp "$APP_DIR/deploy/crud-app.service" /etc/systemd/system/crud-app.service
systemctl daemon-reload
systemctl enable --now crud-app

# nginx: заменить сайт по умолчанию нашим прокси
rm -f /etc/nginx/sites-enabled/default
cp "$APP_DIR/deploy/nginx-crud.conf" /etc/nginx/sites-available/crud
ln -sf /etc/nginx/sites-available/crud /etc/nginx/sites-enabled/crud
nginx -t
systemctl enable --now nginx
systemctl reload nginx

sleep 2
curl -fsS http://localhost/health && echo
