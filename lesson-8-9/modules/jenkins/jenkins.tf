# Jenkins у Kubernetes: Helm-чарт jenkins/jenkins.
# Налаштування (джоба, креденшели) — через JCasC у values.yaml, тож після apply
# Jenkins одразу готовий, вручну нічого клікати не треба.

resource "kubernetes_namespace_v1" "jenkins" {
  metadata {
    name = var.namespace
  }
}

# --- Доступ Kaniko до ECR ---
# Без iam:CreateRole не можна дати поду роль з правом push (IRSA), а роль вузлів
# уміє лише pull. Тому беремо тимчасовий токен ECR (діє 12 год) і кладемо його
# в config.json для Kaniko. Новий токен — повторний terraform apply.
data "aws_ecr_authorization_token" "this" {}

locals {
  ecr_registry = split("/", var.ecr_repository_url)[0] # <акаунт>.dkr.ecr.<регіон>.amazonaws.com
}

resource "kubernetes_secret_v1" "ecr_docker_config" {
  metadata {
    name      = "ecr-docker-config"
    namespace = kubernetes_namespace_v1.jenkins.metadata[0].name
  }

  data = {
    "config.json" = jsonencode({
      auths = {
        (local.ecr_registry) = {
          auth = data.aws_ecr_authorization_token.this.authorization_token # base64("AWS:<пароль>")
        }
      }
    })
  }
}

# --- GitHub-токен для push у GitOps-репозиторій ---
# Jenkins читає його через JCasC як ${github-credentials-token}
resource "kubernetes_secret_v1" "github_credentials" {
  metadata {
    name      = "github-credentials"
    namespace = kubernetes_namespace_v1.jenkins.metadata[0].name
  }

  data = {
    username = var.github_username
    token    = var.github_token
  }
}

# --- Сам Jenkins ---
resource "helm_release" "jenkins" {
  name       = "jenkins"
  namespace  = kubernetes_namespace_v1.jenkins.metadata[0].name
  repository = "https://charts.jenkins.io"
  chart      = "jenkins"
  version    = var.chart_version # null — остання версія чарта

  values = [templatefile("${path.module}/values.yaml", {
    app_repo_url       = var.app_repo_url
    app_repo_branch    = var.app_repo_branch
    jenkinsfile_path   = var.jenkinsfile_path
    ecr_repository_url = var.ecr_repository_url
    gitops_repo_url    = var.gitops_repo_url
    gitops_branch      = var.gitops_branch
    chart_path         = var.chart_path
  })]

  timeout = 900 # перший старт з установкою плагінів — кілька хвилин

  depends_on = [
    kubernetes_secret_v1.ecr_docker_config,
    kubernetes_secret_v1.github_credentials,
  ]
}

# Адреса LoadBalancer з'являється після встановлення чарта
data "kubernetes_service_v1" "jenkins" {
  metadata {
    name      = helm_release.jenkins.name
    namespace = helm_release.jenkins.namespace
  }
}
