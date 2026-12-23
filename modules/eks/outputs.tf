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
  description = "Ім'я групи вузлів (null в Auto Mode)"
  value       = one(aws_eks_node_group.this[*].node_group_name)
}

output "auto_mode" {
  description = "Чи увімкнено EKS Auto Mode"
  value       = var.auto_mode
}

output "cluster_role_arn" {
  description = "ARN ролі кластера (створеної або наявної)"
  value       = local.cluster_role_arn
}

output "node_role_arn" {
  description = "ARN ролі вузлів (створеної або наявної)"
  value       = local.node_role_arn
}

output "cluster_certificate_authority" {
  description = "CA-сертифікат кластера (base64) — для провайдерів kubernetes і helm"
  value       = aws_eks_cluster.this.certificate_authority[0].data
}

output "cluster_security_group_id" {
  description = "Security group кластера — її мають вузли, а отже і поди"
  value       = aws_eks_cluster.this.vpc_config[0].cluster_security_group_id
}

output "oidc_provider_arn" {
  description = "ARN OIDC-провайдера (null, якщо IRSA вимкнено)"
  value       = one(aws_iam_openid_connect_provider.this[*].arn)
}

output "oidc_provider" {
  description = "OIDC issuer без https:// — для умов у trust policy"
  value       = local.oidc_provider
}

output "ebs_csi_role_arn" {
  description = "ARN ролі EBS CSI driver (null, якщо драйвер вимкнено)"
  value       = local.ebs_csi_role_arn
}
