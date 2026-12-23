# --- Репозиторій застосунку: код Django + Jenkinsfile ---
variable "app_repo_url" {
  description = "Git-репозиторій застосунку (публічний)"
  type        = string
  default     = "https://github.com/Vi-encore/goit-devops-hw.git"
}

variable "app_repo_branch" {
  description = "Гілка з Jenkinsfile і кодом Django"
  type        = string
  default     = "final-project"
}

# --- GitOps-репозиторій: Helm-чарт, за яким стежить Argo CD ---
variable "gitops_repo_url" {
  description = "GitOps-репозиторій (публічний), Jenkins пушить у нього новий тег образу"
  type        = string
  default     = "https://github.com/Vi-encore/goit-devops-argo.git"
}

variable "gitops_branch" {
  description = "Гілка GitOps-репозиторію, за якою стежить Argo CD"
  type        = string
  default     = "final-project"
}

# --- Креденшели GitHub для Jenkins (задаються через TF_VAR_*, не в коді) ---
variable "github_username" {
  description = "Логін GitHub"
  type        = string
  default     = "Vi-encore"
}

variable "github_token" {
  description = "GitHub fine-grained token: Contents Read and write на GitOps-репозиторій"
  type        = string
  sensitive   = true
}

# --- База даних (модуль rds) ---
variable "use_aurora" {
  description = "true — Aurora-кластер, false — звичайна RDS"
  type        = bool
  default     = false
}

# --- IAM ---
variable "enable_irsa" {
  description = "Створити OIDC-провайдер і IAM-ролі для подів (false — якщо немає прав iam:Create*)"
  type        = bool
  default     = true
}

variable "eks_cluster_role_name" {
  description = "Ім'я наявної IAM-ролі кластера (null — створити нову)"
  type        = string
  default     = null
}

variable "eks_node_role_name" {
  description = "Ім'я наявної IAM-ролі вузлів (null — створити нову)"
  type        = string
  default     = null
}

# --- Диски для Jenkins і Prometheus ---
variable "enable_persistence" {
  description = "Встановити EBS CSI driver і зберігати дані Jenkins та Prometheus на дисках EBS"
  type        = bool
  default     = true

  validation {
    condition     = !var.enable_persistence || var.enable_irsa || var.ebs_csi_role_arn != null
    error_message = "Дискам потрібна IAM-роль: увімкніть enable_irsa, задайте ebs_csi_role_arn або вимкніть enable_persistence."
  }
}

variable "ebs_csi_role_arn" {
  description = "ARN наявної ролі з AmazonEBSCSIDriverPolicy (null — роль створює enable_irsa)"
  type        = string
  default     = null
}

# --- Доступ до Jenkins, Argo CD і Grafana ---
variable "ui_service_type" {
  description = "ClusterIP — лише через kubectl port-forward, LoadBalancer — публічна адреса"
  type        = string
  default     = "ClusterIP"

  validation {
    condition     = contains(["ClusterIP", "LoadBalancer"], var.ui_service_type)
    error_message = "ui_service_type має бути ClusterIP або LoadBalancer."
  }
}

variable "ui_allowed_cidrs" {
  description = "Звідки доступні публічні адреси UI, напр. [\"203.0.113.10/32\"]"
  type        = list(string)
  default     = []

  # Порожній список для LoadBalancer означав би доступ для всього інтернету
  validation {
    condition     = var.ui_service_type == "ClusterIP" || length(var.ui_allowed_cidrs) > 0
    error_message = "Для ui_service_type = LoadBalancer задайте ui_allowed_cidrs — свою IP-адресу з /32."
  }
}
