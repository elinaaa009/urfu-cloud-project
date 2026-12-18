# Этап 1. Serverless-сервис (требование 07): Serverless YDB + сервисный аккаунт приложения.

resource "yandex_iam_service_account" "app" {
  name        = "${var.prefix}-app-sa"
  description = "Сервисный аккаунт приложения: привязан к ВМ, ходит в YDB без ключей"
}

resource "yandex_resourcemanager_folder_iam_member" "app_ydb_editor" {
  folder_id = var.folder_id
  role      = "ydb.editor"
  member    = "serviceAccount:${yandex_iam_service_account.app.id}"
}

resource "yandex_ydb_database_serverless" "db" {
  name      = "${var.prefix}-db"
  folder_id = var.folder_id
}
