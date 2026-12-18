# Этап 5. Дашборд в Monium (требование 08).
# Имена метрик взяты из справочника метрик Monium:
#   ALB: service=application-load-balancer, name=load_balancer.requests_count_per_second (метка code),
#        name=load_balancer.requests_latency_milliseconds
#   ВМ:  service=__compute__, name=cpu_usage, resource_type=vm
# Канал уведомлений и алерт в Terraform-провайдере не поддерживаются (поддержан только дашборд),
# поэтому они создаются вручную в интерфейсе Monium, шаги описаны в README.

locals {
  alb_selector = "service=\"application-load-balancer\", load_balancer=\"${var.prefix}-alb\""
}

resource "yandex_monitoring_dashboard" "main" {
  name        = "${var.prefix}-dashboard"
  title       = "Проект ${var.prefix}: ALB и ВМ"
  description = "Запросы, ошибки 5xx, время ответа и нагрузка на ВМ"

  widgets {
    title {
      text = "Балансировщик"
      size = "TITLE_SIZE_M"
    }
    position {
      x = 0
      y = 0
      w = 24
      h = 2
    }
  }

  widgets {
    chart {
      chart_id       = "alb-rps"
      title          = "Запросы в секунду (по кодам ответа)"
      display_legend = true
      queries {
        target {
          text_mode = true
          query     = "{${local.alb_selector}, name=\"load_balancer.requests_count_per_second\"}"
        }
      }
      visualization_settings {
        type = "VISUALIZATION_TYPE_LINE"
      }
    }
    position {
      x = 0
      y = 2
      w = 12
      h = 10
    }
  }

  widgets {
    chart {
      chart_id       = "alb-5xx"
      title          = "Ошибки 5xx"
      display_legend = true
      queries {
        target {
          text_mode = true
          query     = "{${local.alb_selector}, name=\"load_balancer.requests_count_per_second\", code=\"5*\"}"
        }
      }
      visualization_settings {
        type = "VISUALIZATION_TYPE_LINE"
      }
    }
    position {
      x = 12
      y = 2
      w = 12
      h = 10
    }
  }

  widgets {
    chart {
      chart_id       = "alb-latency"
      title          = "Время ответа, мс (персентили)"
      display_legend = true
      queries {
        target {
          text_mode = true
          query     = "{${local.alb_selector}, name=\"load_balancer.requests_latency_milliseconds\"}"
        }
      }
      visualization_settings {
        type = "VISUALIZATION_TYPE_LINE"
      }
    }
    position {
      x = 0
      y = 12
      w = 12
      h = 10
    }
  }

  widgets {
    chart {
      chart_id       = "vm-cpu"
      title          = "CPU виртуальной машины"
      display_legend = true
      queries {
        target {
          text_mode = true
          query     = "{cluster=\"default\", service=\"__compute__\", name=\"cpu_usage\", resource_type=\"vm\", resource_id=\"*\"}"
        }
      }
      visualization_settings {
        type = "VISUALIZATION_TYPE_LINE"
      }
    }
    position {
      x = 12
      y = 12
      w = 12
      h = 10
    }
  }
}
