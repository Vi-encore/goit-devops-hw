variable "namespace" {
  description = "Namespace для Prometheus і Grafana"
  type        = string
  default     = "monitoring"
}

variable "chart_version" {
  description = "Версія Helm-чарта kube-prometheus-stack"
  type        = string
  default     = "96.9.4"
}

variable "service_type" {
  description = "Тип Service Grafana: ClusterIP — доступ через port-forward, LoadBalancer — публічна адреса"
  type        = string
  default     = "ClusterIP"
}

variable "allowed_cidrs" {
  description = "Звідки доступна публічна адреса (лише для service_type = LoadBalancer)"
  type        = list(string)
  default     = []
}

variable "retention" {
  description = "Скільки часу Prometheus зберігає метрики"
  type        = string
  default     = "2d"
}

# --- Диск для метрик ---
variable "persistence_enabled" {
  description = "Зберігати метрики на диску EBS (false — зникають разом із подом)"
  type        = bool
  default     = true
}

variable "storage_class" {
  description = "StorageClass для диска"
  type        = string
  default     = "gp3"
}
