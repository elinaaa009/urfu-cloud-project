output "alb_ip" {
  description = "Публичный адрес балансировщика: единственная точка входа для пользователей."
  value       = yandex_vpc_address.alb.external_ipv4_address[0].address
}

output "alb_url" {
  description = "Адрес приложения через балансировщик."
  value       = "http://${yandex_vpc_address.alb.external_ipv4_address[0].address}"
}

output "static_site_url" {
  description = "Адрес сайта в бакете (прямой доступ к статике)."
  value       = "https://${yandex_storage_bucket.static.bucket}.website.yandexcloud.net"
}

output "static_bucket" {
  value = yandex_storage_bucket.static.bucket
}

output "vm_public_ip" {
  description = "Зарезервированный публичный IPv4 ВМ (нужен только для SSH)."
  value       = yandex_compute_instance.app.network_interface[0].nat_ip_address
}

output "vm_private_ip" {
  value = yandex_compute_instance.app.network_interface[0].ip_address
}

output "ssh_command" {
  value = "ssh vmadmin@${yandex_compute_instance.app.network_interface[0].nat_ip_address}"
}

output "ydb_database_path" {
  value = yandex_ydb_database_serverless.db.database_path
}

output "ydb_endpoint" {
  value = var.ydb_endpoint
}
