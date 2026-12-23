variable "cluster_name" {
  description = "Ім'я EKS-кластера"
  type        = string
}

variable "cluster_version" {
  description = "Версія Kubernetes (null — актуальна версія EKS за замовчуванням)"
  type        = string
  default     = null
}

variable "subnet_ids" {
  description = "Підмережі для control plane кластера"
  type        = list(string)
}

variable "auto_mode" {
  description = "EKS Auto Mode: вузли, мережу подів і балансувальники веде AWS (node_* змінні тоді не використовуються)"
  type        = bool
  default     = false
}

variable "node_subnet_ids" {
  description = "Підмережі для вузлів (зазвичай приватні; лише без Auto Mode)"
  type        = list(string)
  default     = []
}

variable "node_instance_type" {
  description = "Тип EC2-інстансу для вузлів"
  type        = string
  default     = "t3.small"
}

variable "node_desired_size" {
  description = "Бажана кількість вузлів"
  type        = number
  default     = 2
}

variable "node_min_size" {
  description = "Мінімальна кількість вузлів"
  type        = number
  default     = 1
}

variable "node_max_size" {
  description = "Максимальна кількість вузлів"
  type        = number
  default     = 3
}

# Готові ролі — коли немає прав на iam:CreateRole (null — модуль створює ролі сам)
variable "existing_cluster_role_name" {
  description = "Ім'я наявної IAM-ролі кластера (null — створити нову)"
  type        = string
  default     = null
}

variable "existing_node_role_name" {
  description = "Ім'я наявної IAM-ролі вузлів (null — створити нову)"
  type        = string
  default     = null
}

# --- IRSA і EBS CSI driver ---
variable "enable_irsa" {
  description = "Створити OIDC-провайдер і IAM-ролі для подів (потрібні права iam:Create*)"
  type        = bool
  default     = true
}

variable "enable_ebs_csi_driver" {
  description = "Встановити аддон aws-ebs-csi-driver (потрібна IAM-роль: enable_irsa або ebs_csi_role_arn)"
  type        = bool
  default     = true
}

variable "ebs_csi_role_arn" {
  description = "ARN наявної IAM-ролі з AmazonEBSCSIDriverPolicy (null — роль створює модуль)"
  type        = string
  default     = null
}
