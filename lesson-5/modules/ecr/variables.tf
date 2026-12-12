variable "ecr_name" {
  description = "Ім'я ECR-репозиторію"
  type        = string
}

variable "scan_on_push" {
  description = "Сканувати образи на вразливості після кожного push"
  type        = bool
  default     = true
}
