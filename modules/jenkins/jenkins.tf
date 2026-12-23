# Jenkins у Kubernetes: Helm-чарт jenkins/jenkins.
# Налаштування (джоба, креденшели) — через JCasC у values.yaml, тож після apply
# Jenkins одразу готовий, вручну нічого клікати не треба.

resource "kubernetes_namespace_v1" "jenkins" {
  metadata {
    name = var.namespace
  }
}

# --- Доступ Kaniko до ECR ---
# enable_irsa = true  — под агента отримує IAM-роль з правом push лише в наш репозиторій;
# enable_irsa = false — запасний варіант без iam:CreateRole: тимчасовий токен ECR
#                       (діє 12 год, новий — повторний terraform apply).

locals {
  agent_service_account = "jenkins-agent"
  ecr_registry          = split("/", var.ecr_repository_url)[0] # <акаунт>.dkr.ecr.<регіон>.amazonaws.com
}

resource "aws_iam_role" "agent" {
  count = var.enable_irsa ? 1 : 0
  name  = "${var.cluster_name}-jenkins-agent-role"

  # Роль може взяти лише ServiceAccount агентів Jenkins
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = var.oidc_provider_arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${var.oidc_provider}:aud" = "sts.amazonaws.com"
          "${var.oidc_provider}:sub" = "system:serviceaccount:${var.namespace}:${local.agent_service_account}"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "agent_ecr_push" {
  count = var.enable_irsa ? 1 : 0
  name  = "ecr-push"
  role  = aws_iam_role.agent[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*" # ця дія не підтримує обмеження за репозиторієм
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
        ]
        Resource = var.ecr_repository_arn
      },
    ]
  })
}

data "aws_ecr_authorization_token" "this" {
  count = var.enable_irsa ? 0 : 1
}

# config.json для Kaniko. Jenkinsfile однаковий в обох режимах, відрізняється лише цей файл:
# з IRSA — helper ecr-login сам бере токен від імені ролі, без IRSA — готовий токен.
resource "kubernetes_secret_v1" "ecr_docker_config" {
  metadata {
    name      = "ecr-docker-config"
    namespace = kubernetes_namespace_v1.jenkins.metadata[0].name
  }

  data = {
    "config.json" = var.enable_irsa ? jsonencode({
      credHelpers = { (local.ecr_registry) = "ecr-login" }
      }) : jsonencode({
      auths = {
        (local.ecr_registry) = {
          auth = data.aws_ecr_authorization_token.this[0].authorization_token # base64("AWS:<пароль>")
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
  version    = var.chart_version

  values = [templatefile("${path.module}/values.yaml", {
    service_type          = var.service_type
    allowed_cidrs         = jsonencode(var.allowed_cidrs)
    agent_service_account = local.agent_service_account
    agent_annotations     = jsonencode(var.enable_irsa ? { "eks.amazonaws.com/role-arn" = aws_iam_role.agent[0].arn } : {})
    persistence_enabled   = var.persistence_enabled
    storage_class         = var.storage_class
    app_repo_url          = var.app_repo_url
    app_repo_branch       = var.app_repo_branch
    jenkinsfile_path      = var.jenkinsfile_path
    ecr_repository_url    = var.ecr_repository_url
    gitops_repo_url       = var.gitops_repo_url
    gitops_branch         = var.gitops_branch
    chart_path            = var.chart_path
  })]

  timeout = 900 # перший старт з установкою плагінів — кілька хвилин

  depends_on = [
    aws_iam_role_policy.agent_ecr_push,
    kubernetes_secret_v1.ecr_docker_config,
    kubernetes_secret_v1.github_credentials,
  ]
}
