# Этап 3. ВМ приложения. Основа взята из шаблона гайда (main.tf + cloud-init.yaml.tftpl),
# дополнена: сервисный аккаунт, установка приложения из Git, nginx-прокси.

data "yandex_compute_image" "ubuntu" {
  family    = "ubuntu-2404-lts"
  folder_id = "standard-images"
}

# Зарезервированный публичный IPv4: не меняется при остановке и запуске ВМ.
resource "yandex_vpc_address" "vm_public" {
  name = "${var.prefix}-vm-ip"

  external_ipv4_address {
    zone_id = var.zone
  }
}

resource "yandex_compute_instance" "app" {
  name               = "${var.prefix}-vm"
  zone               = var.zone
  platform_id        = "standard-v3"
  service_account_id = yandex_iam_service_account.app.id

  resources {
    cores         = 2
    memory        = 4
    core_fraction = 100
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 20
      type     = "network-ssd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.a.id
    security_group_ids = [yandex_vpc_security_group.vm.id]
    nat                = true
    nat_ip_address     = yandex_vpc_address.vm_public.external_ipv4_address[0].address
  }

  # Секретов в user-data нет: к YDB приложение ходит через сервисный аккаунт ВМ.
  metadata = {
    user-data = templatefile("${path.module}/cloud-init.yaml.tftpl", {
      ssh_public_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
      repo_url       = var.repo_url
      repo_ref       = var.repo_ref
      ydb_endpoint   = var.ydb_endpoint
      ydb_database   = yandex_ydb_database_serverless.db.database_path
    })
  }

  # Права на YDB должны быть выданы раньше, чем приложение создаст таблицу при старте.
  depends_on = [yandex_resourcemanager_folder_iam_member.app_ydb_editor]
}


  # Права на YDB должны быть выданы раньше, чем приложение создаст таблицу при старте.
  depends_on = [yandex_resourcemanager_folder_iam_member.app_ydb_editor]
}
