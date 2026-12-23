output "namespace" {
  description = "Namespace моніторингу"
  value       = helm_release.monitoring.namespace
}

output "grafana_access" {
  description = "Як відкрити Grafana"
  value = var.service_type == "LoadBalancer" ? "kubectl get svc -n ${helm_release.monitoring.namespace} grafana" : (
    "kubectl port-forward -n ${helm_release.monitoring.namespace} svc/grafana 3000:80 -> http://localhost:3000"
  )
}

output "prometheus_access" {
  description = "Як відкрити Prometheus (публічної адреси не має)"
  value       = "kubectl port-forward -n ${helm_release.monitoring.namespace} svc/kube-prometheus-stack-prometheus 9090:9090 -> http://localhost:9090"
}

output "grafana_password_command" {
  description = "Команда, що показує пароль користувача admin"
  value       = "kubectl get secret -n ${helm_release.monitoring.namespace} grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo"
}
