output "namespace" {
  description = "Namespace Argo CD"
  value       = helm_release.argo_cd.namespace
}

output "url" {
  description = "Адреса UI Argo CD (LoadBalancer)"
  value       = try("http://${data.kubernetes_service_v1.argocd_server.status[0].load_balancer[0].ingress[0].hostname}", "ще не готова — kubectl get svc -n argocd")
}

output "admin_password_command" {
  description = "Команда, що показує початковий пароль користувача admin"
  value       = "kubectl get secret -n ${helm_release.argo_cd.namespace} argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo"
}
