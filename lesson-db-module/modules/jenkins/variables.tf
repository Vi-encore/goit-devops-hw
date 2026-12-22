variable "namespace" {
  description = "Namespace для Jenkins"
  type        = string
  default     = "jenkins"
}

variable "service_type" {
  description = "Тип Service: ClusterIP — доступ через port-forward, LoadBalancer — публічна адреса"
  type        = string
  default     = "ClusterIP"
}

variable "chart_version" {
  description = "Версія Helm-чарта jenkins (null — остання)"
  type        = string
  default     = null
}

# --- Звідки брати код і Jenkinsfile ---
variable "app_repo_url" {
  description = "Git-репозиторій застосунку (Dockerfile + Jenkinsfile)"
  type        = string
}

variable "app_repo_branch" {
  description = "Гілка репозиторію застосунку"
  type        = string
}

variable "jenkinsfile_path" {
  description = "Шлях до Jenkinsfile у репозиторії застосунку"
  type        = string
}

# --- Куди пушити ---
variable "ecr_repository_url" {
  description = "URL ECR-репозиторію для образів"
  type        = string
}

variable "gitops_repo_url" {
  description = "GitOps-репозиторій з Helm-чартом (https://github.com/<user>/<repo>.git)"
  type        = string
}

variable "gitops_branch" {
  description = "Гілка GitOps-репозиторію, за якою стежить Argo CD"
  type        = string
  default     = "main"
}

variable "chart_path" {
  description = "Шлях до чарта в GitOps-репозиторії"
  type        = string
  default     = "charts/django-app"
}

# --- Креденшели GitHub ---
variable "github_username" {
  description = "Логін GitHub"
  type        = string
}

variable "github_token" {
  description = "GitHub fine-grained token (Contents: Read and write на GitOps-репозиторій)"
  type        = string
  sensitive   = true
}
