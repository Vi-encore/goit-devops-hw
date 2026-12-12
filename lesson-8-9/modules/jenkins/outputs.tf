output "namespace" {
  description = "Namespace Jenkins"
  value       = helm_release.jenkins.namespace
}

output "url" {
  description = "Адреса Jenkins (LoadBalancer)"
  value       = try("http://${data.kubernetes_service_v1.jenkins.status[0].load_balancer[0].ingress[0].hostname}", "ще не готова — kubectl get svc -n jenkins")
}

output "admin_password_command" {
  description = "Команда, що показує пароль користувача admin"
  value       = "kubectl get secret -n ${helm_release.jenkins.namespace} jenkins -o jsonpath='{.data.jenkins-admin-password}' | base64 -d; echo"
}
