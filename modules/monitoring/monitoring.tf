# Моніторинг: Helm-чарт kube-prometheus-stack.
# Prometheus збирає метрики кластера, Grafana їх показує. Разом із ними чарт ставить
# node-exporter (метрики вузлів) і kube-state-metrics (стан подів, Deployment, HPA).

resource "kubernetes_namespace_v1" "monitoring" {
  metadata {
    name = var.namespace
  }
}

# --- Пароль Grafana: випадковий, у коді його немає ---
resource "random_password" "grafana" {
  length  = 20
  special = false
}

resource "kubernetes_secret_v1" "grafana_admin" {
  metadata {
    name      = "grafana-admin"
    namespace = kubernetes_namespace_v1.monitoring.metadata[0].name
  }

  data = {
    "admin-user"     = "admin"
    "admin-password" = random_password.grafana.result
  }
}

# --- Власний дашборд застосунку: HPA, CPU, пам'ять ---
# Grafana сама підхоплює ConfigMap з міткою grafana_dashboard
resource "kubernetes_config_map_v1" "django_dashboard" {
  metadata {
    name      = "django-app-dashboard"
    namespace = kubernetes_namespace_v1.monitoring.metadata[0].name
    labels    = { grafana_dashboard = "1" }
  }

  data = {
    "django-app.json" = file("${path.module}/dashboards/django-app.json")
  }
}

# --- Prometheus + Grafana ---
resource "helm_release" "monitoring" {
  name       = "kube-prometheus-stack"
  namespace  = kubernetes_namespace_v1.monitoring.metadata[0].name
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  version    = var.chart_version

  values = [templatefile("${path.module}/values.yaml", {
    service_type         = var.service_type
    allowed_cidrs        = jsonencode(var.allowed_cidrs)
    grafana_admin_secret = kubernetes_secret_v1.grafana_admin.metadata[0].name
    retention            = var.retention
    persistence_enabled  = var.persistence_enabled
    storage_class        = var.storage_class
  })]

  timeout = 900
}
