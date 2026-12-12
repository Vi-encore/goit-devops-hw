variable "vpc_cidr_block" {
  description = "CIDR-блок VPC"
  type        = string
}

variable "public_subnets" {
  description = "CIDR-блоки публічних підмереж"
  type        = list(string)
}

variable "private_subnets" {
  description = "CIDR-блоки приватних підмереж"
  type        = list(string)
}

variable "availability_zones" {
  description = "Зони доступності (по одній на кожну пару підмереж)"
  type        = list(string)
}

variable "vpc_name" {
  description = "Ім'я VPC (використовується і в тегах інших ресурсів)"
  type        = string
}

variable "cluster_name" {
  description = "Ім'я EKS-кластера — для тегів підмереж, за якими Kubernetes шукає, де створити LoadBalancer"
  type        = string
}
