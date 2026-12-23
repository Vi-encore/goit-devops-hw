# Argo CD у Kubernetes: Helm-чарт argo/argo-cd + власний чарт charts/
# з Application і Repository, які кажуть Argo CD, за чим стежити.

# --- 1. Сам Argo CD ---
resource "helm_release" "argo_cd" {
  name             = "argocd"
  namespace        = var.namespace
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.chart_version

  values = [templatefile("${path.module}/values.yaml", {
    service_type  = var.service_type
    allowed_cidrs = jsonencode(var.allowed_cidrs)
  })]

  timeout = 600
}

# --- 2. Паролі застосунку ---
# У Git їх немає: чарт лише посилається на цей Secret за іменем
resource "kubernetes_namespace_v1" "app" {
  metadata {
    name = var.app_namespace
  }
}

resource "kubernetes_secret_v1" "app" {
  metadata {
    name      = var.app_secret_name
    namespace = kubernetes_namespace_v1.app.metadata[0].name
  }

  data = var.app_secrets
}

# --- 3. Applications і Repositories (потрібні CRD з першого релізу) ---
resource "helm_release" "argo_apps" {
  name      = "argocd-apps"
  namespace = helm_release.argo_cd.namespace
  chart     = "${path.module}/charts"

  # Списки з charts/values.yaml замінюються значеннями з Terraform
  values = [yamlencode({
    repositories = [{
      name = "gitops-repo"
      url  = var.gitops_repo_url
    }]

    applications = [{
      name           = var.app_name
      repoURL        = var.gitops_repo_url
      targetRevision = var.gitops_branch
      path           = var.chart_path
      namespace      = kubernetes_namespace_v1.app.metadata[0].name
      helm = {
        # URL ECR і адресу БД не зберігаємо в публічному Git — Argo CD передає їх чарту сам
        parameters = [for name, value in var.app_parameters : { name = name, value = value }]
      }
    }]
  })]

  depends_on = [helm_release.argo_cd, kubernetes_secret_v1.app]
}
