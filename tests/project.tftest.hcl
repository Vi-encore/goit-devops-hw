# terraform test: перевірка логіки без AWS — усі провайдери замінені на mock.
# Перевіряємо обидва режими: повний (IRSA + диски) і навчальний акаунт (готові ролі).

mock_provider "aws" {
  mock_resource "aws_eks_cluster" {
    defaults = {
      arn                   = "arn:aws:eks:us-west-2:111122223333:cluster/test"
      endpoint              = "https://example.eks.amazonaws.com"
      certificate_authority = [{ data = "dGVzdA==" }]
      identity              = [{ oidc = [{ issuer = "https://oidc.eks.us-west-2.amazonaws.com/id/TEST" }] }]
    }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/created" }
  }
  mock_data "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/existing" }
  }
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = { arn = "arn:aws:iam::111122223333:oidc-provider/oidc.eks.us-west-2.amazonaws.com/id/TEST" }
  }
  mock_resource "aws_ecr_repository" {
    defaults = {
      arn            = "arn:aws:ecr:us-west-2:111122223333:repository/test"
      repository_url = "111122223333.dkr.ecr.us-west-2.amazonaws.com/test"
    }
  }
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }
}

mock_provider "helm" {}
mock_provider "kubernetes" {}
mock_provider "random" {}

# Значення за замовчуванням задані явно, щоб локальний terraform.tfvars не впливав на тести
variables {
  github_token          = "test"
  enable_irsa           = true
  enable_persistence    = true
  eks_cluster_role_name = null
  eks_node_role_name    = null
  ui_service_type       = "ClusterIP"
  ui_allowed_cidrs      = []
}

# --- Режим за замовчуванням: акаунт з повними правами ---
run "full_mode" {
  assert {
    condition     = length(module.eks.oidc_provider_arn) > 0
    error_message = "З enable_irsa = true має створюватися OIDC-провайдер."
  }

  assert {
    condition     = module.eks.ebs_csi_role_arn == "arn:aws:iam::111122223333:role/created"
    error_message = "EBS CSI driver має отримати створену роль."
  }

  assert {
    condition     = module.jenkins.agent_role_arn == "arn:aws:iam::111122223333:role/created"
    error_message = "Агент Jenkins має отримати роль для push в ECR."
  }

  assert {
    condition     = length(kubernetes_storage_class_v1.gp3) == 1
    error_message = "Для дисків потрібен StorageClass."
  }
}

# --- Навчальний акаунт: готові ролі, без IRSA і дисків ---
run "course_account" {
  variables {
    enable_irsa           = false
    enable_persistence    = false
    eks_cluster_role_name = "existing-cluster"
    eks_node_role_name    = "existing-node"
  }

  assert {
    condition     = module.eks.oidc_provider_arn == null && module.eks.ebs_csi_role_arn == null && module.jenkins.agent_role_arn == null
    error_message = "Без IRSA модулі не мають створювати ролей."
  }

  assert {
    condition     = module.eks.cluster_role_arn == "arn:aws:iam::111122223333:role/existing"
    error_message = "Кластер має взяти готову роль."
  }

  assert {
    condition     = length(kubernetes_storage_class_v1.gp3) == 0
    error_message = "Без дисків StorageClass не потрібен."
  }
}

# --- Помилкові налаштування мають зупинятися ще на plan ---
run "public_ui_needs_cidrs" {
  command = plan

  variables {
    ui_service_type = "LoadBalancer"
  }

  expect_failures = [var.ui_allowed_cidrs]
}

run "persistence_needs_role" {
  command = plan

  variables {
    enable_irsa = false
  }

  expect_failures = [var.enable_persistence]
}

# --- Перемикач бази ---
run "aurora_mode" {
  variables {
    use_aurora = true
  }

  assert {
    condition     = module.rds.engine == "aurora-postgresql"
    error_message = "use_aurora = true має створювати Aurora."
  }
}
