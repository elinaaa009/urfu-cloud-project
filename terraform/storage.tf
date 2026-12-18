# Этап 2. Статика в Object Storage (требование 03).
# Файлы из ../frontend заливаются в бакет с корректными MIME-типами.
# Бакет читается анонимно, но список объектов закрыт.

locals {
  frontend_dir = "${path.module}/../frontend"

  mime_types = {
    html = "text/html; charset=utf-8"
    css  = "text/css; charset=utf-8"
    js   = "application/javascript; charset=utf-8"
    json = "application/json"
    svg  = "image/svg+xml"
    png  = "image/png"
    jpg  = "image/jpeg"
    jpeg = "image/jpeg"
    ico  = "image/x-icon"
    txt  = "text/plain; charset=utf-8"
  }
}

resource "yandex_iam_service_account" "storage" {
  name        = "${var.prefix}-storage-sa"
  description = "Создаёт бакет и заливает в него файлы"
}

resource "yandex_resourcemanager_folder_iam_member" "storage_admin" {
  folder_id = var.folder_id
  role      = "storage.admin"
  member    = "serviceAccount:${yandex_iam_service_account.storage.id}"
}

# Статический ключ попадает в tfstate, поэтому tfstate нельзя коммитить.
resource "yandex_iam_service_account_static_access_key" "storage" {
  service_account_id = yandex_iam_service_account.storage.id
  description        = "Ключ для создания бакета и загрузки статики"
}

resource "yandex_storage_bucket" "static" {
  bucket        = "${var.prefix}-static-${var.bucket_suffix}"
  access_key    = yandex_iam_service_account_static_access_key.storage.access_key
  secret_key    = yandex_iam_service_account_static_access_key.storage.secret_key
  force_destroy = true

  anonymous_access_flags {
    read = true  # файлы читаются без авторизации (это публичный сайт)
    list = false # список объектов скрыт
  }

  website {
    index_document = "index.html"
    error_document = "index.html"
  }

  depends_on = [yandex_resourcemanager_folder_iam_member.storage_admin]
}

resource "yandex_storage_object" "static" {
  for_each = fileset(local.frontend_dir, "**")

  bucket      = yandex_storage_bucket.static.bucket
  access_key  = yandex_iam_service_account_static_access_key.storage.access_key
  secret_key  = yandex_iam_service_account_static_access_key.storage.secret_key
  key         = each.value
  source      = "${local.frontend_dir}/${each.value}"
  source_hash = filemd5("${local.frontend_dir}/${each.value}")

  content_type = lookup(
    local.mime_types,
    lower(element(split(".", each.value), length(split(".", each.value)) - 1)),
    "application/octet-stream"
  )
}
