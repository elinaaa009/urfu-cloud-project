# Корневой Terraform-проект: вся инфраструктура создаётся одной командой `terraform apply`.
# Аутентификация провайдера идёт через переменные окружения (YC_TOKEN, YC_CLOUD_ID), не через этот файл.
terraform {
  required_version = ">= 1.5.0"

  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "0.259.0"
    }
  }
}

provider "yandex" {
  folder_id = var.folder_id
  zone      = var.zone
}
