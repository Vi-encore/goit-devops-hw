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

variable "node_subnet_ids" {
  description = "Підмережі для вузлів (зазвичай приватні)"
  type        = list(string)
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
