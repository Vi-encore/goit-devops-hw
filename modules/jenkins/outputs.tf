output "namespace" {
  description = "Namespace Jenkins"
  value       = helm_release.jenkins.namespace
}

output "access" {
  description = "Як відкрити Jenkins"
  value = var.service_type == "LoadBalancer" ? "kubectl get svc -n ${helm_release.jenkins.namespace} jenkins" : (
    "kubectl port-forward -n ${helm_release.jenkins.namespace} svc/jenkins 8080:8080 -> http://localhost:8080"
  )
}

output "admin_password_command" {
  description = "Команда, що показує пароль користувача admin"
  value       = "kubectl get secret -n ${helm_release.jenkins.namespace} jenkins -o jsonpath='{.data.jenkins-admin-password}' | base64 -d; echo"
}

output "agent_role_arn" {
  description = "ARN ролі агентів для push в ECR (null, якщо IRSA вимкнено)"
  value       = one(aws_iam_role.agent[*].arn)
}
