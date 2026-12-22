output "endpoint" {
  description = "Адреса для підключення (в Aurora — writer)"
  value       = var.use_aurora ? aws_rds_cluster.this[0].endpoint : aws_db_instance.this[0].address
}

output "reader_endpoint" {
  description = "Адреса лише для читання (null для звичайної RDS)"
  value       = one(aws_rds_cluster.this[*].reader_endpoint)
}

output "port" {
  description = "Порт БД"
  value       = local.port
}

output "db_name" {
  description = "Ім'я бази"
  value       = var.db_name
}

output "username" {
  description = "Головний користувач"
  value       = var.username
}

output "engine" {
  description = "Фактичний engine в AWS"
  value       = local.engine
}

output "engine_version" {
  description = "Фактична версія СУБД"
  value       = var.use_aurora ? aws_rds_cluster.this[0].engine_version_actual : aws_db_instance.this[0].engine_version_actual
}

output "master_user_secret_arn" {
  description = "ARN секрету з паролем у Secrets Manager (null, якщо пароль задано вручну)"
  value = local.manage_password ? (
    var.use_aurora ? aws_rds_cluster.this[0].master_user_secret[0].secret_arn : aws_db_instance.this[0].master_user_secret[0].secret_arn
  ) : null
}

output "security_group_id" {
  description = "ID security group БД"
  value       = aws_security_group.this.id
}

output "subnet_group_name" {
  description = "Ім'я DB subnet group"
  value       = aws_db_subnet_group.this.name
}

output "parameter_group_name" {
  description = "Ім'я parameter group"
  value       = var.use_aurora ? aws_rds_cluster_parameter_group.this[0].name : aws_db_parameter_group.this[0].name
}
