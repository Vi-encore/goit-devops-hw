output "namespace" {
  description = "Namespace Argo CD"
  value       = helm_release.argo_cd.namespace
}

output "access" {
  description = "Як відкрити UI Argo CD"
  value = var.service_type == "LoadBalancer" ? "kubectl get svc -n ${helm_release.argo_cd.namespace} argocd-server" : (
    "kubectl port-forward -n ${helm_release.argo_cd.namespace} svc/argocd-server 8081:443 -> https://localhost:8081"
  )
}

output "admin_password_command" {
  description = "Команда, що показує початковий пароль користувача admin"
  value       = "kubectl get secret -n ${helm_release.argo_cd.namespace} argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo"
}

output "app_namespace" {
  description = "Namespace застосунку"
  value       = kubernetes_namespace_v1.app.metadata[0].name
}
