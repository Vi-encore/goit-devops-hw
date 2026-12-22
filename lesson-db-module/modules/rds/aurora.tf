# Aurora: кластер зі спільним сховищем + сервери (writer і readers).
# Створюється, якщо use_aurora = true.

resource "aws_rds_cluster_parameter_group" "this" {
  count = var.use_aurora ? 1 : 0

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

  lifecycle {
    create_before_destroy = true
  }
}

# Кластер: сховище, база, пароль, бекапи. Розмір диска не задаємо — росте автоматично.
resource "aws_rds_cluster" "this" {
  count = var.use_aurora ? 1 : 0

  cluster_identifier = var.name
  engine             = local.engine
  engine_version     = var.engine_version
  storage_encrypted  = true

  database_name               = var.db_name
  master_username             = var.username
  master_password             = var.password
  manage_master_user_password = local.manage_password ? true : null
  port                        = local.port

  db_subnet_group_name            = aws_db_subnet_group.this.name
  vpc_security_group_ids          = [aws_security_group.this.id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.this[0].name

  allow_major_version_upgrade = var.allow_major_version_upgrade
  apply_immediately           = var.apply_immediately

  backup_retention_period   = var.backup_retention_period
  copy_tags_to_snapshot     = true
  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${var.name}-final"

  tags = local.tags
}

# Сервери кластера: перший створений стає writer, решта — readers.
# multi_az = true гарантує хоча б один reader: якщо writer впаде, reader його замінить.
resource "aws_rds_cluster_instance" "this" {
  count = var.use_aurora ? 1 + max(var.aurora_replica_count, var.multi_az ? 1 : 0) : 0

  identifier         = "${var.name}-${count.index + 1}"
  cluster_identifier = aws_rds_cluster.this[0].id
  engine             = aws_rds_cluster.this[0].engine
  engine_version     = aws_rds_cluster.this[0].engine_version
  instance_class     = local.instance_class
  promotion_tier     = count.index # менше число — вищий пріоритет стати writer

  db_subnet_group_name       = aws_db_subnet_group.this.name
  publicly_accessible        = false
  auto_minor_version_upgrade = false
  apply_immediately          = var.apply_immediately

  tags = merge(local.tags, { Name = "${var.name}-${count.index + 1}" })
}
