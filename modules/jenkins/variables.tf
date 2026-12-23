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
  description = "Версія Helm-чарта jenkins"
  type        = string
  default     = "5.15.23"
}

variable "allowed_cidrs" {
  description = "Звідки доступна публічна адреса (лише для service_type = LoadBalancer)"
  type        = list(string)
  default     = []
}

# --- IRSA: IAM-роль для агентів ---
variable "enable_irsa" {
  description = "true — роль для push в ECR, false — тимчасовий токен ECR на 12 годин"
  type        = bool
  default     = true
}

variable "cluster_name" {
  description = "Ім'я EKS-кластера (префікс імені ролі)"
  type        = string
}

variable "oidc_provider_arn" {
  description = "ARN OIDC-провайдера кластера (потрібен для IRSA)"
  type        = string
  default     = null
}

variable "oidc_provider" {
  description = "OIDC issuer кластера без https://"
  type        = string
  default     = null
}

# --- Диск для JENKINS_HOME ---
variable "persistence_enabled" {
  description = "Зберігати дані Jenkins (історію білдів) на диску EBS"
  type        = bool
  default     = true
}

variable "storage_class" {
  description = "StorageClass для диска"
  type        = string
  default     = "gp3"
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

variable "ecr_repository_arn" {
  description = "ARN ECR-репозиторію — роль агента має доступ лише до нього"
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
