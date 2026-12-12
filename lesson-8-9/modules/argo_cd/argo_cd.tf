# Argo CD у Kubernetes: Helm-чарт argo/argo-cd + власний чарт charts/
# з Application і Repository, які кажуть Argo CD, за чим стежити.

# --- 1. Сам Argo CD ---
resource "helm_release" "argo_cd" {
  name             = "argocd"
  namespace        = var.namespace
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.chart_version # null — остання версія чарта

  values = [file("${path.module}/values.yaml")]

  timeout = 600
}

# --- 2. Applications і Repositories (потрібні CRD з першого релізу) ---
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
      namespace      = var.app_namespace
      helm = {
        # URL ECR не зберігаємо в публічному Git — Argo CD передає його чарту сам
        parameters = [{
          name  = "image.repository"
          value = var.ecr_repository_url
        }]
      }
    }]
  })]

  depends_on = [helm_release.argo_cd]
}

# Адреса LoadBalancer сервера Argo CD
data "kubernetes_service_v1" "argocd_server" {
  metadata {
    name      = "argocd-server"
    namespace = helm_release.argo_cd.namespace
  }

  depends_on = [helm_release.argo_cd]
}
