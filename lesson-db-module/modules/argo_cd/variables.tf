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
  description = "Версія Helm-чарта argo-cd (null — остання)"
  type        = string
  default     = null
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

variable "ecr_repository_url" {
  description = "URL ECR — передається чарту як image.repository"
  type        = string
}
