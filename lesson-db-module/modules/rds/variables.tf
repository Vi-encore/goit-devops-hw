# --- Тип БД ---
variable "name" {
  description = "Ім'я БД або кластера, також префікс для решти ресурсів"
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.name)) && length(var.name) <= 50
    error_message = "name: малі латинські літери, цифри й одинарні дефіси, перша — літера, до 50 символів."
  }
}

variable "use_aurora" {
  description = "true — Aurora-кластер, false — звичайна RDS"
  type        = bool
  default     = false
}

variable "engine" {
  description = "СУБД: postgres або mysql (назву для Aurora модуль підставляє сам)"
  type        = string
  default     = "postgres"

  validation {
    condition     = contains(["postgres", "mysql"], var.engine)
    error_message = "engine має бути postgres або mysql."
  }
}

variable "engine_version" {
  description = "Повна версія СУБД: 17.7 (PostgreSQL), 8.0.46 (MySQL), 8.0.mysql_aurora.3.10.1 (Aurora MySQL)"
  type        = string
  default     = "17.7"

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+", var.engine_version))
    error_message = "engine_version: вкажіть версію повністю, напр. 17.7 або 8.0.46."
  }

  validation {
    condition     = var.engine != "mysql" || startswith(var.engine_version, "8.")
    error_message = "Для engine = mysql задайте версію MySQL, напр. 8.0.46."
  }

  validation {
    condition     = var.engine != "mysql" || var.use_aurora == strcontains(var.engine_version, "mysql_aurora")
    error_message = "Для Aurora MySQL версія має вигляд 8.0.mysql_aurora.3.10.1, для звичайного MySQL — 8.0.46."
  }
}

variable "instance_class" {
  description = "Клас сервера БД (null — db.t3.micro для RDS, db.t3.medium для Aurora)"
  type        = string
  default     = null

  validation {
    condition     = !var.use_aurora || !can(regex("\\.(micro|small)$", var.instance_class))
    error_message = "Aurora не підтримує класи micro і small, найменший — medium."
  }
}

variable "multi_az" {
  description = "Відмовостійкість: RDS — резервна копія в іншій зоні, Aurora — щонайменше один reader"
  type        = bool
  default     = false
}

variable "aurora_replica_count" {
  description = "Кількість readers в Aurora (для звичайної RDS не використовується)"
  type        = number
  default     = 0

  validation {
    condition     = var.aurora_replica_count >= 0 && var.aurora_replica_count <= 15
    error_message = "aurora_replica_count: від 0 до 15."
  }
}

variable "allocated_storage" {
  description = "Розмір диска в ГБ (лише звичайна RDS, сховище Aurora росте саме)"
  type        = number
  default     = 20
}

# --- База і доступ ---
variable "db_name" {
  description = "Ім'я бази, яку створити одразу"
  type        = string
  default     = "app"
}

variable "username" {
  description = "Головний користувач БД (admin у PostgreSQL зарезервоване)"
  type        = string
  default     = "dbadmin"
}

variable "password" {
  description = "Пароль головного користувача (null — створює і зберігає AWS Secrets Manager)"
  type        = string
  default     = null
  sensitive   = true
}

variable "port" {
  description = "Порт БД (null — 5432 для PostgreSQL, 3306 для MySQL)"
  type        = number
  default     = null
}

# --- Мережа ---
variable "vpc_id" {
  description = "ID VPC, у якій створити security group"
  type        = string
}

variable "subnet_ids" {
  description = "ID підмереж для БД, щонайменше у двох зонах доступності (краще приватні)"
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "Потрібно щонайменше дві підмережі в різних зонах доступності."
  }
}

variable "allowed_cidr_blocks" {
  description = "CIDR-блоки, з яких дозволено підключатися до БД"
  type        = list(string)
  default     = []

  validation {
    condition     = length(var.allowed_cidr_blocks) + length(var.allowed_security_group_ids) > 0
    error_message = "Задайте allowed_cidr_blocks або allowed_security_group_ids, інакше до БД ніхто не підключиться."
  }
}

variable "allowed_security_group_ids" {
  description = "ID security groups, з яких дозволено підключатися до БД"
  type        = list(string)
  default     = []
}

# --- Parameter group ---
variable "parameters" {
  description = "Додаткові параметри СУБД; з тим самим іменем — замінюють базові"
  type = list(object({
    name         = string
    value        = string
    apply_method = optional(string, "immediate") # pending-reboot — для статичних параметрів
  }))
  default = []
}

# --- Обслуговування і захист ---
variable "backup_retention_period" {
  description = "Скільки днів зберігати автоматичні бекапи"
  type        = number
  default     = 7
}

variable "deletion_protection" {
  description = "Заборонити видалення БД (для terraform destroy потрібно false)"
  type        = bool
  default     = true
}

variable "skip_final_snapshot" {
  description = "true — не робити знімок перед видаленням БД"
  type        = bool
  default     = false
}

variable "apply_immediately" {
  description = "true — застосовувати зміни одразу, false — у вікно обслуговування"
  type        = bool
  default     = false
}

variable "allow_major_version_upgrade" {
  description = "Дозволити перехід на нову major-версію (напр. 16 -> 17)"
  type        = bool
  default     = false
}

variable "tags" {
  description = "Додаткові теги для ресурсів модуля"
  type        = map(string)
  default     = {}
}
