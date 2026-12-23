variable "namespace" {
  description = "Namespace для Argo CD"
  type        = string
  default     = "argocd"
}

variable "service_type" {
  description = "Тип Service: ClusterIP — доступ через port-forward, LoadBalancer — публічна адреса"
  type        = string
  default     = "ClusterIP"
}

variable "chart_version" {
  description = "Версія Helm-чарта argo-cd"
  type        = string
  default     = "10.20.13"
}

variable "allowed_cidrs" {
  description = "Звідки доступна публічна адреса (лише для service_type = LoadBalancer)"
  type        = list(string)
  default     = []
}

# --- Application ---
variable "app_name" {
  description = "Ім'я Argo CD Application"
  type        = string
  default     = "django-app"
}

variable "app_namespace" {
  description = "Namespace, у який Argo CD розгортає застосунок"
  type        = string
  default     = "django"
}

variable "gitops_repo_url" {
  description = "GitOps-репозиторій з Helm-чартом (публічний)"
  type        = string
}

variable "gitops_branch" {
  description = "Гілка, за якою стежить Argo CD"
  type        = string
  default     = "main"
}

variable "chart_path" {
  description = "Шлях до чарта в GitOps-репозиторії"
  type        = string
  default     = "charts/django-app"
}

# --- Значення застосунку, яких немає в Git ---
variable "app_parameters" {
  description = "Helm-параметри чарта застосунку, напр. { \"image.repository\" = \"...\" }"
  type        = map(string)
  default     = {}
}

variable "app_secret_name" {
  description = "Ім'я Secret із паролями застосунку (existingSecret у чарті)"
  type        = string
  default     = "django-app-secret"
}

variable "app_secrets" {
  description = "Вміст цього Secret: змінні середовища з паролями"
  type        = map(string)
  default     = {}
  sensitive   = true
}
