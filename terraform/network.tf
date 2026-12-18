# Этап 3. Виртуальная сеть (требование 06).

resource "yandex_vpc_network" "main" {
  name        = "${var.prefix}-net"
  description = "Сеть проекта"
}

resource "yandex_vpc_subnet" "a" {
  name           = "${var.prefix}-subnet-a"
  zone           = var.zone
  network_id     = yandex_vpc_network.main.id
  v4_cidr_blocks = ["10.10.1.0/24"]
}

resource "yandex_vpc_subnet" "b" {
  name           = "${var.prefix}-subnet-b"
  zone           = var.zone_b
  network_id     = yandex_vpc_network.main.id
  v4_cidr_blocks = ["10.10.2.0/24"]
}

# Группа безопасности балансировщика: единственная точка входа из интернета.
resource "yandex_vpc_security_group" "alb" {
  name        = "${var.prefix}-alb-sg"
  description = "Балансировщик: HTTP из интернета, проверки состояния от самой платформы"
  network_id  = yandex_vpc_network.main.id

  ingress {
    description    = "HTTP из интернета"
    protocol       = "TCP"
    port           = 80
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description       = "Проверки состояния самого балансировщика"
    protocol          = "TCP"
    port              = 30080
    predefined_target = "loadbalancer_healthchecks"
  }

  egress {
    description    = "К бэкендам (ВМ) и к бакету"
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

# Группа безопасности ВМ: HTTP только от балансировщика, SSH только с адреса администратора.
resource "yandex_vpc_security_group" "vm" {
  name        = "${var.prefix}-vm-sg"
  description = "ВМ приложения: недоступна напрямую из интернета по HTTP"
  network_id  = yandex_vpc_network.main.id

  ingress {
    description       = "HTTP только от балансировщика"
    protocol          = "TCP"
    port              = 80
    security_group_id = yandex_vpc_security_group.alb.id
  }

  ingress {
    description    = "Проверки состояния ALB (служебные подсети платформы)"
    protocol       = "TCP"
    port           = 80
    v4_cidr_blocks = ["198.18.235.0/24", "198.18.248.0/24"]
  }

  ingress {
    description    = "SSH только с адреса администратора"
    protocol       = "TCP"
    port           = 22
    v4_cidr_blocks = [var.admin_cidr]
  }

  egress {
    description    = "Исходящий трафик: apt, git, YDB, метаданные"
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}
