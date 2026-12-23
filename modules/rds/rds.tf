# Звичайна RDS: один сервер зі своїм диском. Створюється, якщо use_aurora = false.

resource "aws_db_parameter_group" "this" {
  count = var.use_aurora ? 0 : 1

  name_prefix = "${var.name}-"
  family      = local.family
  description = "Parameters for ${var.name}"
  tags        = local.tags

  dynamic "parameter" {
    for_each = local.parameters
    content {
      name         = parameter.key
      value        = parameter.value.value
      apply_method = parameter.value.apply_method
    }
  }

  # Зміна family створює нову групу: спершу нова, потім видаляється стара
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_db_instance" "this" {
  count = var.use_aurora ? 0 : 1

  identifier     = var.name
  engine         = local.engine
  engine_version = var.engine_version
  instance_class = local.instance_class
  multi_az       = var.multi_az # резервна копія сервера в іншій зоні

  # Диск
  allocated_storage = var.allocated_storage
  storage_type      = "gp3"
  storage_encrypted = true

  # База і доступ
  db_name                     = var.db_name
  username                    = var.username
  password                    = var.password
  manage_master_user_password = local.manage_password ? true : null
  port                        = local.port

  # Мережа
  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.this.id]
  publicly_accessible    = false

  parameter_group_name = aws_db_parameter_group.this[0].name

  # Оновлення: версію змінюємо лише через код
  auto_minor_version_upgrade  = false
  allow_major_version_upgrade = var.allow_major_version_upgrade
  apply_immediately           = var.apply_immediately

  # Бекапи і захист від видалення
  backup_retention_period   = var.backup_retention_period
  copy_tags_to_snapshot     = true
  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${var.name}-final"

  tags = local.tags
}
