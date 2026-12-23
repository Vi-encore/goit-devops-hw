# Спільне для звичайної RDS і Aurora: вибір engine, параметри, мережа.

locals {
  # Користувач пише "postgres" або "mysql", для Aurora AWS потребує інших назв
  aurora_engines = {
    postgres = "aurora-postgresql"
    mysql    = "aurora-mysql"
  }
  engine = var.use_aurora ? local.aurora_engines[var.engine] : var.engine

  # Family для parameter group: postgres -> лише major (17), mysql -> дві частини (8.0)
  version_parts  = split(".", var.engine_version)
  family_version = var.engine == "postgres" ? local.version_parts[0] : join(".", slice(local.version_parts, 0, 2))
  family         = "${local.engine}${local.family_version}" # напр. postgres17, aurora-mysql8.0

  port = coalesce(var.port, var.engine == "postgres" ? 5432 : 3306)

  # Найменші класи: Aurora не підтримує micro і small
  instance_class = coalesce(var.instance_class, var.use_aurora ? "db.t3.medium" : "db.t3.micro")

  # Пароль не задано — його створює і зберігає AWS Secrets Manager
  manage_password = nonsensitive(var.password == null)

  # Базові параметри. log_statement і work_mem є лише в PostgreSQL, для MySQL — аналоги.
  # pending-reboot — параметр статичний, діє після перезапуску БД.
  default_parameters = {
    postgres = {
      max_connections = { value = "100", apply_method = "pending-reboot" }
      log_statement   = { value = "ddl", apply_method = "immediate" }  # логувати CREATE/ALTER/DROP
      work_mem        = { value = "8192", apply_method = "immediate" } # КБ на одну операцію сортування
    }
    mysql = {
      max_connections  = { value = "100", apply_method = "immediate" }
      slow_query_log   = { value = "1", apply_method = "immediate" }      # логувати повільні запити
      sort_buffer_size = { value = "524288", apply_method = "immediate" } # байти
    }
  }

  # Параметри з var.parameters доповнюють базові або замінюють їх за іменем
  parameters = merge(
    local.default_parameters[var.engine],
    { for p in var.parameters : p.name => { value = p.value, apply_method = p.apply_method } }
  )

  tags = merge(var.tags, { Name = var.name })
}

# У яких підмережах може жити БД (мінімум дві зони доступності)
resource "aws_db_subnet_group" "this" {
  name       = "${var.name}-subnet-group"
  subnet_ids = var.subnet_ids
  tags       = local.tags
}

# Хто може підключатися до БД. Вихідних правил немає: БД сама нікуди не звертається,
# а відповіді клієнтам security group пропускає автоматично.
resource "aws_security_group" "this" {
  name_prefix = "${var.name}-db-"
  description = "Database access for ${var.name}"
  vpc_id      = var.vpc_id
  tags        = local.tags

  ingress {
    description     = "Database port"
    from_port       = local.port
    to_port         = local.port
    protocol        = "tcp"
    cidr_blocks     = var.allowed_cidr_blocks
    security_groups = var.allowed_security_group_ids
  }

  lifecycle {
    create_before_destroy = true
  }
}
