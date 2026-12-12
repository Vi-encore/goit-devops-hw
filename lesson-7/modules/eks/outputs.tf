output "cluster_name" {
  description = "Ім'я EKS-кластера"
  value       = aws_eks_cluster.this.name
}

output "cluster_endpoint" {
  description = "Адреса API-сервера Kubernetes"
  value       = aws_eks_cluster.this.endpoint
}

output "cluster_version" {
  description = "Версія Kubernetes"
  value       = aws_eks_cluster.this.version
}

output "node_group_name" {
  description = "Ім'я групи вузлів"
  value       = aws_eks_node_group.this.node_group_name
}

output "cluster_role_arn" {
  description = "ARN ролі кластера (створеної або наявної)"
  value       = local.cluster_role_arn
}

output "node_role_arn" {
  description = "ARN ролі вузлів (створеної або наявної)"
  value       = local.node_role_arn
}
