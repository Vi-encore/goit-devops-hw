terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.38"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}

locals {
  region       = "us-west-2"
  cluster_name = "final-project-eks-vm2026" # потрібне і модулю vpc (теги), і модулю eks
}

# Регіон, у якому створюються всі ресурси
provider "aws" {
  region = local.region

  # Теги на всіх ресурсах — щоб у спільному акаунті було видно, чиї вони
  default_tags {
    tags = {
      Project   = "goit-devops-hw"
      Lesson    = "final-project"
      Owner     = "vm2026"
      ManagedBy = "terraform"
    }
  }
}

# --- Доступ до кластера для Helm і Kubernetes ---
# Токен бере AWS CLI (aws eks get-token) у момент кожного запиту —
# тож він не протухає під час довгого apply.
provider "kubernetes" {
  host                   = module.eks.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", module.eks.cluster_name, "--region", local.region]
  }
}

provider "helm" {
  kubernetes = {
    host                   = module.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority)

    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", module.eks.cluster_name, "--region", local.region]
    }
  }
}

# Підключаємо модуль S3 та DynamoDB
module "s3_backend" {
  source      = "./modules/s3-backend"
  bucket_name = "goit-devops-tfstate-vm2026"
  table_name  = "terraform-locks-vm2026"
}

# Підключаємо модуль VPC
module "vpc" {
  source             = "./modules/vpc"
  vpc_cidr_block     = "10.0.0.0/16"
  public_subnets     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  private_subnets    = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"]
  availability_zones = ["us-west-2a", "us-west-2b", "us-west-2c"]
  vpc_name           = "final-project-vpc"
  cluster_name       = local.cluster_name
}

# Підключаємо модуль ECR
module "ecr" {
  source       = "./modules/ecr"
  ecr_name     = "final-project-ecr-vm2026"
  scan_on_push = true
}

# Підключаємо модуль EKS — кластер у тій самій VPC
module "eks" {
  source       = "./modules/eks"
  cluster_name = local.cluster_name
  subnet_ids   = module.vpc.private_subnet_ids # кластер і вузли — у приватних підмережах

  # null — модуль створює ролі сам; у навчальному акаунті беремо готові (terraform.tfvars)
  existing_cluster_role_name = var.eks_cluster_role_name
  existing_node_role_name    = var.eks_node_role_name

  # Jenkins + Argo CD + Prometheus + застосунок не вміщаються в t3.small
  node_subnet_ids    = module.vpc.private_subnet_ids
  node_instance_type = "t3.medium"
  node_desired_size  = 3
  node_min_size      = 2
  node_max_size      = 4

  # IAM-ролі для подів і диски EBS
  enable_irsa           = var.enable_irsa
  enable_ebs_csi_driver = var.enable_persistence
  ebs_csi_role_arn      = var.ebs_csi_role_arn
}

# StorageClass для дисків Jenkins і Prometheus: зашифровані gp3
resource "kubernetes_storage_class_v1" "gp3" {
  count = var.enable_persistence ? 1 : 0

  metadata {
    name = "gp3"
  }

  storage_provisioner = "ebs.csi.aws.com"
  reclaim_policy      = "Delete"               # диск видаляється разом із PVC
  volume_binding_mode = "WaitForFirstConsumer" # диск створюється в зоні вузла, де стартує под

  parameters = {
    type      = "gp3"
    encrypted = "true"
  }

  depends_on = [module.eks]
}

# --- Паролі застосунку: випадкові, у коді їх немає (зберігаються у стейті) ---
# Без спецсимволів: RDS забороняє в паролі / @ " і пробіл
resource "random_password" "db" {
  length  = 24
  special = false
}

resource "random_password" "django_secret_key" {
  length  = 50
  special = false
}

# Підключаємо модуль RDS — звичайна база або Aurora-кластер
module "rds" {
  source = "./modules/rds"

  name       = "final-project-db-vm2026"
  use_aurora = var.use_aurora

  engine         = "postgres"
  engine_version = "17.7"
  multi_az       = false

  db_name  = "goit"
  username = "goit"
  password = random_password.db.result

  # БД у приватних підмережах, доступ лише з вузлів кластера
  vpc_id                     = module.vpc.vpc_id
  subnet_ids                 = module.vpc.private_subnet_ids
  allowed_security_group_ids = [module.eks.cluster_security_group_id]

  # Навчальне середовище: щоб terraform destroy видаляв усе без залишку.
  # Для продакшену приберіть ці рядки — у модулі за замовчуванням увімкнений захист.
  deletion_protection     = false
  skip_final_snapshot     = true
  backup_retention_period = 1
  apply_immediately       = true
}

# Підключаємо модуль Jenkins (CI)
module "jenkins" {
  source = "./modules/jenkins"

  # Звідки брати код і куди пушити новий тег
  app_repo_url     = var.app_repo_url
  app_repo_branch  = var.app_repo_branch
  jenkinsfile_path = "Django/Jenkinsfile"
  gitops_repo_url  = var.gitops_repo_url
  gitops_branch    = var.gitops_branch
  github_username  = var.github_username
  github_token     = var.github_token

  # Доступ агентів до ECR
  ecr_repository_url = module.ecr.repository_url
  ecr_repository_arn = module.ecr.repository_arn
  cluster_name       = local.cluster_name
  enable_irsa        = var.enable_irsa
  oidc_provider_arn  = module.eks.oidc_provider_arn
  oidc_provider      = module.eks.oidc_provider

  service_type        = var.ui_service_type
  allowed_cidrs       = var.ui_allowed_cidrs
  persistence_enabled = var.enable_persistence

  # Спершу кластер, вузли і StorageClass
  depends_on = [module.eks, kubernetes_storage_class_v1.gp3]
}

# Підключаємо модуль Argo CD (CD)
module "argo_cd" {
  source = "./modules/argo_cd"

  gitops_repo_url = var.gitops_repo_url
  gitops_branch   = var.gitops_branch

  service_type  = var.ui_service_type
  allowed_cidrs = var.ui_allowed_cidrs

  # Значення, яких немає в Git: адреса образу, підключення до RDS і паролі
  app_parameters = {
    "image.repository"     = module.ecr.repository_url
    "config.POSTGRES_HOST" = module.rds.endpoint
    "config.POSTGRES_DB"   = module.rds.db_name
    "config.POSTGRES_USER" = module.rds.username
  }
  app_secrets = {
    POSTGRES_PASSWORD = random_password.db.result
    DJANGO_SECRET_KEY = random_password.django_secret_key.result
  }

  depends_on = [module.eks]
}

# Підключаємо модуль моніторингу (Prometheus + Grafana)
module "monitoring" {
  source = "./modules/monitoring"

  service_type        = var.ui_service_type
  allowed_cidrs       = var.ui_allowed_cidrs
  persistence_enabled = var.enable_persistence

  depends_on = [module.eks, kubernetes_storage_class_v1.gp3]
}
