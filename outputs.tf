# --- S3 + DynamoDB ---
output "s3_bucket_name" {
  description = "Ім'я S3-бакета для стейтів"
  value       = module.s3_backend.s3_bucket_name
}

output "s3_bucket_url" {
  description = "URL S3-бакета для стейтів"
  value       = module.s3_backend.s3_bucket_url
}

output "dynamodb_table_name" {
  description = "Ім'я DynamoDB-таблиці для блокування"
  value       = module.s3_backend.dynamodb_table_name
}

# --- VPC ---
output "vpc_id" {
  description = "ID VPC"
  value       = module.vpc.vpc_id
}

output "public_subnet_ids" {
  description = "ID публічних підмереж"
  value       = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  description = "ID приватних підмереж"
  value       = module.vpc.private_subnet_ids
}

output "internet_gateway_id" {
  description = "ID Internet Gateway"
  value       = module.vpc.internet_gateway_id
}

output "nat_gateway_id" {
  description = "ID NAT Gateway"
  value       = module.vpc.nat_gateway_id
}

# --- ECR ---
output "ecr_repository_url" {
  description = "URL ECR-репозиторію"
  value       = module.ecr.repository_url
}

# --- EKS ---
output "eks_cluster_name" {
  description = "Ім'я EKS-кластера"
  value       = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  description = "Адреса API-сервера Kubernetes"
  value       = module.eks.cluster_endpoint
}

output "kubeconfig_command" {
  description = "Команда, що налаштовує kubectl на цей кластер"
  value       = "aws eks update-kubeconfig --region us-west-2 --name ${module.eks.cluster_name}"
}

# --- RDS ---
output "db_endpoint" {
  description = "Адреса БД (в Aurora — writer)"
  value       = module.rds.endpoint
}

output "db_reader_endpoint" {
  description = "Адреса Aurora лише для читання (для звичайної RDS не виводиться)"
  value       = module.rds.reader_endpoint
}

output "db_port" {
  description = "Порт БД"
  value       = module.rds.port
}

output "db_engine" {
  description = "Engine і фактична версія БД"
  value       = "${module.rds.engine} ${module.rds.engine_version}"
}

# --- Jenkins ---
output "jenkins_access" {
  description = "Як відкрити Jenkins"
  value       = module.jenkins.access
}

output "jenkins_admin_password_command" {
  description = "Пароль користувача admin у Jenkins"
  value       = module.jenkins.admin_password_command
}

# --- Argo CD ---
output "argocd_access" {
  description = "Як відкрити UI Argo CD"
  value       = module.argo_cd.access
}

output "argocd_admin_password_command" {
  description = "Початковий пароль користувача admin в Argo CD"
  value       = module.argo_cd.admin_password_command
}

# --- Моніторинг ---
output "grafana_access" {
  description = "Як відкрити Grafana"
  value       = module.monitoring.grafana_access
}

output "prometheus_access" {
  description = "Як відкрити Prometheus"
  value       = module.monitoring.prometheus_access
}

output "grafana_admin_password_command" {
  description = "Пароль користувача admin у Grafana"
  value       = module.monitoring.grafana_password_command
}

# --- Застосунок ---
output "app_url_command" {
  description = "Публічна адреса Django (з'явиться після першого білда Jenkins)"
  value       = "kubectl get svc -n ${module.argo_cd.app_namespace} django-app-django -o jsonpath='http://{.status.loadBalancer.ingress[0].hostname}'; echo"
}
