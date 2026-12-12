# --- Репозиторій застосунку: код Django + Jenkinsfile ---
variable "app_repo_url" {
  description = "Git-репозиторій застосунку (публічний)"
  type        = string
  default     = "https://github.com/Vi-encore/goit-devops-hw.git"
}

variable "app_repo_branch" {
  description = "Гілка з Jenkinsfile і кодом Django"
  type        = string
  default     = "lesson-8-9"
}

# --- GitOps-репозиторій: Helm-чарт, за яким стежить Argo CD ---
variable "gitops_repo_url" {
  description = "GitOps-репозиторій (публічний), Jenkins пушить у нього новий тег образу"
  type        = string
  default     = "https://github.com/Vi-encore/goit-devops-argo.git"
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

# --- EBS CSI ---
variable "ebs_csi_role_arn" {
  description = "ARN наявної ролі з AmazonEBSCSIDriverPolicy (null — немає)"
  type        = string
  default     = null
}
