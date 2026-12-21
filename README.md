# Облачный проект на Yandex Cloud: список задач (CRUD)

Веб-приложение со списком задач. Интерфейс лежит в Object Storage, запросы идут через Application Load Balancer
на ВМ с приложением, данные хранятся в Serverless YDB, вся инфраструктура описана одним Terraform-проектом,
за состоянием следит Monium.

## Архитектура

```
Интернет ──► ALB (порт 80, urfu-alb-sg)
              ├─ /api/*, /health ─► ВМ urfu-vm (nginx :80 → gunicorn :8080) ─► Serverless YDB
              └─ всё остальное  ─► бакет Object Storage (index.html, css, js, img)
Monium: дашборд (запросы, 5xx, время ответа, CPU ВМ) и алерт с уведомлением на почту
```

## Стек и версии

| Компонент | Версия |
|---|---|
| Python | 3.12 (на Ubuntu 24.04) |
| Flask | 3.1.3 |
| gunicorn | 23.0.0 |
| ydb (Python SDK) | 3.38.1 |
| nginx | из репозитория Ubuntu 24.04 |
| Terraform | >= 1.5.0 |
| Провайдер yandex-cloud/yandex | 0.259.0 |
| Frontend | HTML, CSS, JS без сборки |

Зависимости backend: `app/requirements.txt`. Подробности и API: `app/README.md`.

## Как требования гайда закрыты

| № | Требование | Где реализовано | Как проверить |
|---|---|---|---|
| 01 | CRUD, данные сохраняются | `app/app.py`, `app/storage.py` (YDB) | кнопки в интерфейсе или curl-сценарий ниже |
| 02 | Стек и версии, запуск по README | этот файл, `app/README.md` | по инструкции другой человек запускает проект |
| 03 | Статика в Object Storage | `terraform/storage.tf`, `frontend/` | Network: css, js, svg приходят из бакета или через ALB, объекты видны в бакете |
| 04 | Трафик через ALB | `terraform/alb.tf` | открыть `alb_url`, в консоли бэкенды Healthy |
| 05 | Единый Terraform | `terraform/` | `terraform validate`, `terraform plan`, развёртывание по README |
| 06 | VPC и правила доступа | `terraform/network.tf` | подсети и группы безопасности, схема ниже |
| 07 | Serverless-сервис | `terraform/ydb.tf`, `app/storage.py` | приложение пишет и читает данные из Serverless YDB |
| 08 | Мониторинг в Monium | `terraform/monitoring.tf` и ручной алерт | дашборд, тестовое уведомление на почту |

## Правила доступа (требование 06)

| Ресурс | Кто может подключиться | Порт |
|---|---|---|
| ALB (urfu-alb-sg) | любой адрес интернета; служебные проверки платформы | 80; 30080 |
| ВМ (urfu-vm-sg) | только группа безопасности ALB; служебные подсети проверок ALB; SSH только с `admin_cidr` | 80; 80; 22 |
| Бакет | чтение объектов всем, список объектов закрыт | 443 |
| YDB | только приложение через сервисный аккаунт ВМ (роль ydb.editor) | 2135 |

**Путь запроса:** браузер → публичный адрес ALB → маршрут `/api` или `/health` → ВМ порт 80 (nginx) → gunicorn 8080 → YDB.
Запрос за страницей и статикой (`/`) ALB направляет в бакет.

**Что недоступно напрямую из интернета:** HTTP на ВМ (порт 80 открыт только для ALB), порт 8080 (слушает только 127.0.0.1),
YDB (нужна авторизация), список объектов бакета. SSH открыт только с адреса администратора.

## Секреты и доступ к ним (требование 05)

- В репозитории нет ключей: `.gitignore` исключает `terraform.tfvars`, `*.tfstate`, `.terraform/`, `key.json`, `.env`.
- ВМ получает доступ к YDB через **сервисный аккаунт, привязанный к ВМ**. Ключей и паролей в user-data нет.
- Статический ключ сервисного аккаунта хранилища нужен только Terraform для загрузки статики и лежит в `terraform.tfstate`.
  Поэтому tfstate нельзя коммитить и передавать другим.
- Переменные Terraform: `terraform/variables.tf`, пример значений: `terraform/terraform.tfvars.example`.

## Публикация артефактов (требование 05)

- **Статика** публикуется в бакет самим Terraform: каждый файл из `frontend/` становится ресурсом `yandex_storage_object`
  с нужным Content-Type. Изменили файл, выполнили `terraform apply`: объект обновился.
- **Код приложения** публикуется в Git. При создании ВМ cloud-init клонирует репозиторий (`repo_url`, ветка или тег `repo_ref`)
  и запускает `app/deploy/install.sh`. Чтобы выкатить версию, создайте тег и укажите его в `repo_ref`.

## Развёртывание с нуля

Нужны: аккаунт Yandex Cloud с ролью admin на каталог, Terraform >= 1.5, `yc` CLI, SSH-ключ, публичный Git-репозиторий.

```bash
# 1. Авторизация (токен живёт 12 часов)
yc init
export YC_TOKEN=$(yc iam create-token)
export YC_CLOUD_ID=$(yc config get cloud-id)
export YC_FOLDER_ID=$(yc config get folder-id)

# 2. SSH-ключ и ваш внешний адрес
ssh-keygen -t ed25519 -f ~/.ssh/urfu_ed25519
curl -4 ifconfig.me

# 3. Переменные
cd terraform
cp terraform.tfvars.example terraform.tfvars    # заполнить значения

# 4. Развёртывание
terraform init
terraform validate
terraform plan
terraform apply

# 5. Адреса
terraform output
```

Первый запуск ВМ занимает 3-5 минут (установка пакетов, создание таблицы YDB). Балансировщик становится Active
через 5-10 минут. Проверить ВМ: `ssh vmadmin@$(terraform output -raw vm_public_ip)`, затем `cloud-init status --wait`
и `curl -fsS http://localhost/health`.

Если в России не скачивается провайдер, настройте зеркало в `~/.terraformrc`:

```hcl
provider_installation {
  network_mirror {
    url     = "https://terraform-mirror.yandexcloud.net/"
    include = ["registry.terraform.io/*/*"]
  }
  direct {
    exclude = ["registry.terraform.io/*/*"]
  }
}
```

## Проверка работы

```bash
ALB=$(terraform output -raw alb_ip)
curl -fsS http://$ALB/health

ID=$(curl -s -X POST http://$ALB/api/tasks -H 'Content-Type: application/json' \
     -d '{"title":"Проверка","description":"create"}' | python3 -c 'import sys,json; print(json.load(sys.stdin)["id"])')
curl -s http://$ALB/api/tasks/$ID                                                   # Read
curl -s -X PUT http://$ALB/api/tasks/$ID -H 'Content-Type: application/json' -d '{"title":"Изменено"}'   # Update
curl -s -o /dev/null -w "%{http_code}\n" -X DELETE http://$ALB/api/tasks/$ID        # Delete -> 204
curl -s http://$ALB/api/tasks                                                       # записи нет
```

Откройте `terraform output -raw alb_url` в браузере: страница и статика отдаются из бакета через ALB.
Если маршрут `/` в бакет не заработал, поставьте `static_via_alb = false`, выполните `terraform apply` и откройте
сайт из бакета: `<static_site_url>/?api=http://<alb_ip>`.

## Мониторинг в Monium (требование 08)

Дашборд создаётся Terraform (`monitoring.tf`). Метрики: запросы в секунду по кодам ответа, ошибки 5xx, время ответа,
CPU ВМ. Открыть: https://monium.yandex.cloud, выбрать проект вашего каталога, раздел «Дашборды».

Канал уведомлений и алерт Terraform-провайдер не поддерживает, их создают вручную:

1. **Права получателя.** В консоли Yandex Cloud → настройки пользователя включите уведомления Monitoring и проверьте e-mail.
   Получателю нужна роль `monium.viewer` на каталог (при роли admin она уже есть).
2. **Канал.** Monium → «Alerts and SLOs» → «Notification methods» → Create → Notification channel. Укажите имя и ID,
   метод Email, получателей.
3. **Алерт.** Monium → «Alerts and SLOs» → «Alerts» → Create. Запрос:
   `{service="application-load-balancer", load_balancer="urfu-alb", name="load_balancer.requests_count_per_second", code="5*"}`,
   условие: значение больше нуля за последние 1-5 минут. Severity: Critical. Привяжите канал.
4. **Проверка.** Остановите nginx на ВМ (`sudo systemctl stop nginx`), несколько раз откройте `/api/tasks`
   (ALB вернёт 5xx), дождитесь письма. Затем `sudo systemctl start nginx`.

## Остановка и стоимость

После проверки или защиты: `terraform destroy`. Платными остаются ВМ, балансировщик, публичные адреса, диск и объекты бакета.
Не оставляйте стенд включённым без необходимости.

## Частые проблемы

| Симптом | Причина и решение |
|---|---|
| Провайдер не скачивается | настроить зеркало (выше) |
| 403 при создании бакета | роль сервисному аккаунту выдаётся с задержкой: повторить `terraform apply` |
| В `terraform plan` ошибка про неизвестный аргумент | сверить блок с документацией провайдера версии 0.259.0 |
| ВМ не поднимает приложение | `sudo cat /var/log/cloud-init-output.log`, `journalctl -u crud-app` |
| Приложение не пишет в YDB | у ВМ должен быть сервисный аккаунт с ролью ydb.editor, проверить `YDB_DATABASE` |
| ALB показывает Unhealthy | `curl localhost/health` на ВМ, правила `urfu-vm-sg` для порта 80 |
| Бакет через ALB отдаёт 403 или 404 | поставить `static_via_alb = false`, использовать сайт из бакета |


## Этап 2. Frontend и Object Storage (Эдуард)

### Структура frontend

| Файл | Назначение |
|---|---|
| `frontend/index.html` | HTML-структура интерфейса |
| `frontend/css/style.css` | Оформление страницы |
| `frontend/js/app.js` | Работа интерфейса и CRUD-запросы к API |
| `frontend/js/config.js` | Настройка адреса API |
| `frontend/img/logo.svg` | Логотип приложения |

### Развёртывание

Статические файлы размещаются в Yandex Object Storage
с помощью Terraform (`terraform/storage.tf`).

```bash
cd terraform
terraform init
terraform validate
terraform apply -target=yandex_storage_object.static
terraform output static_site_url
```

Terraform создаёт сервисный аккаунт, статический ключ,
назначает права доступа, создаёт бакет и загружает файлы
с соответствующими MIME-типами.

### Результаты проверки

- Все четыре операции CRUD проверены локально.
- Бакет `urfu-static-eduard` успешно создан.
- Все пять статических файлов загружены.
- Проверены MIME-типы CSS, JavaScript и SVG.
- Облачный frontend работает с локальным backend в Chrome.
- Все шесть проверенных сетевых запросов вернули HTTP 200.
- Анонимный просмотр списка объектов возвращает HTTP 403 AccessDenied.

### Безопасность

Публичное чтение объектов необходимо для отображения сайта.
Анонимное получение списка объектов запрещено.
В бакете размещаются только публичные статические файлы,
без паролей, токенов и приватных ключей.

### Скриншоты

- [Сетевые запросы](docs/screenshots/eduard-network.png)
- [Содержимое бакета](docs/screenshots/eduard-bucket.png)
- [Локальный интерфейс](docs/screenshots/eduard-local-frontend.png)
