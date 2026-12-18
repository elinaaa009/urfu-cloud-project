variable "folder_id" {
  type        = string
  description = "ID каталога urfu-project (yc config get folder-id)."
}

variable "zone" {
  type        = string
  description = "Основная зона доступности: здесь живёт ВМ."
  default     = "ru-central1-a"
}

variable "zone_b" {
  type        = string
  description = "Вторая зона: для подсети и размещения балансировщика."
  default     = "ru-central1-b"
}

variable "prefix" {
  type        = string
  description = "Префикс имён всех ресурсов."
  default     = "urfu"
}

variable "bucket_suffix" {
  type        = string
  description = "Суффикс имени бакета со статикой. Имя бакета уникально на весь Object Storage."

  validation {
    condition     = can(regex("^[a-z0-9-]{3,30}$", var.bucket_suffix))
    error_message = "Допустимы строчные латинские буквы, цифры и дефис, длина 3-30."
  }
}

variable "ssh_public_key_path" {
  type        = string
  description = "Локальный путь к ОДНОМУ публичному ключу (.pub), не к приватному."

  validation {
    condition = can(regex(
      "^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521))[ \t]+[A-Za-z0-9+/]+=*([ \t]+[^\r\n]*)?$",
      trimspace(file(pathexpand(var.ssh_public_key_path)))
    ))
    error_message = "Нужен файл с одним публичным ключом OpenSSH: Ed25519, RSA или ECDSA."
  }
}

variable "admin_cidr" {
  type        = string
  description = "Откуда разрешён SSH на ВМ, например 203.0.113.10/32. Не открывать 0.0.0.0/0."

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && var.admin_cidr != "0.0.0.0/0"
    error_message = "Укажите корректный CIDR и не открывайте SSH всему интернету."
  }
}

variable "repo_url" {
  type        = string
  description = "Публичный Git-репозиторий с кодом приложения. ВМ клонирует его при первом запуске."
}

variable "repo_ref" {
  type        = string
  description = "Ветка или тег репозитория, который разворачивается на ВМ."
  default     = "main"
}

variable "ydb_endpoint" {
  type        = string
  description = "gRPC-адрес Serverless YDB."
  default     = "grpcs://ydb.serverless.yandexcloud.net:2135"
}

variable "static_via_alb" {
  type        = bool
  description = "true: балансировщик отдаёт и статику из бакета (маршрут /). false: ALB только для API, страницу открывают из бакета напрямую."
  default     = true
}
