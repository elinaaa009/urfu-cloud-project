# Этап 4. Application Load Balancer (требование 04).
# /api/* и /health идут на ВМ, всё остальное (страница и статика) в бакет.

# Зарезервированный публичный адрес балансировщика.
resource "yandex_vpc_address" "alb" {
  name = "${var.prefix}-alb-ip"

  external_ipv4_address {
    zone_id = var.zone
  }
}

resource "yandex_alb_target_group" "app" {
  name = "${var.prefix}-tg"

  target {
    subnet_id  = yandex_vpc_subnet.a.id
    ip_address = yandex_compute_instance.app.network_interface[0].ip_address
  }
}

resource "yandex_alb_backend_group" "app" {
  name = "${var.prefix}-bg-app"

  http_backend {
    name             = "app"
    port             = 80
    weight           = 1
    target_group_ids = [yandex_alb_target_group.app.id]

    load_balancing_config {
      panic_threshold = 50
    }

    healthcheck {
      timeout             = "3s"
      interval            = "5s"
      healthy_threshold   = 2
      unhealthy_threshold = 3

      http_healthcheck {
        path = "/health"
      }
    }
  }
}

resource "yandex_alb_backend_group" "static" {
  name = "${var.prefix}-bg-static"

  http_backend {
    name           = "static"
    weight         = 1
    storage_bucket = yandex_storage_bucket.static.bucket
  }
}

resource "yandex_alb_http_router" "main" {
  name = "${var.prefix}-router"
}

resource "yandex_alb_virtual_host" "main" {
  name           = "${var.prefix}-vhost"
  http_router_id = yandex_alb_http_router.main.id

  route {
    name = "api"
    http_route {
      http_match {
        path {
          prefix = "/api"
        }
      }
      http_route_action {
        backend_group_id = yandex_alb_backend_group.app.id
        timeout          = "30s"
      }
    }
  }

  route {
    name = "health"
    http_route {
      http_match {
        path {
          exact = "/health"
        }
      }
      http_route_action {
        backend_group_id = yandex_alb_backend_group.app.id
        timeout          = "10s"
      }
    }
  }

  # Главная страница: бакет не подставляет index.html для пути "/", поэтому подставляем сами.
  dynamic "route" {
    for_each = var.static_via_alb ? [1] : []
    content {
      name = "index"
      http_route {
        http_match {
          path {
            exact = "/"
          }
        }
        http_route_action {
          backend_group_id = yandex_alb_backend_group.static.id
          prefix_rewrite   = "/index.html"
        }
      }
    }
  }

  # Всё остальное (css, js, картинки) из бакета. Ставится последним.
  dynamic "route" {
    for_each = var.static_via_alb ? [1] : []
    content {
      name = "static"
      http_route {
        http_route_action {
          backend_group_id = yandex_alb_backend_group.static.id
        }
      }
    }
  }
}

resource "yandex_alb_load_balancer" "main" {
  name               = "${var.prefix}-alb"
  network_id         = yandex_vpc_network.main.id
  security_group_ids = [yandex_vpc_security_group.alb.id]

  allocation_policy {
    location {
      zone_id   = var.zone
      subnet_id = yandex_vpc_subnet.a.id
    }
  }

  listener {
    name = "http"
    endpoint {
      address {
        external_ipv4_address {
          address = yandex_vpc_address.alb.external_ipv4_address[0].address
        }
      }
      ports = [80]
    }
    http {
      handler {
        http_router_id = yandex_alb_http_router.main.id
      }
    }
  }
}
