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
  }
}

locals {
  region       = "us-west-2"
  cluster_name = "lesson-db-module-eks-vm2026" # потрібне і модулю vpc (теги), і модулю eks
  vpc_cidr     = "10.0.0.0/16"                 # потрібен модулям vpc і rds
}

# Регіон, у якому створюються всі ресурси
provider "aws" {
  region = local.region

  # Теги на всіх ресурсах — щоб у спільному акаунті було видно, чиї вони
  default_tags {
    tags = {
      Project   = "goit-devops-hw"
      Lesson    = "lesson-db-module"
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
  vpc_cidr_block     = local.vpc_cidr
  public_subnets     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  private_subnets    = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"]
  availability_zones = ["us-west-2a", "us-west-2b", "us-west-2c"]
  vpc_name           = "lesson-db-module-vpc"
  cluster_name       = local.cluster_name
}

# Підключаємо модуль ECR
module "ecr" {
  source       = "./modules/ecr"
  ecr_name     = "lesson-db-module-ecr-vm2026"
  scan_on_push = true
}

# Підключаємо модуль EKS — кластер у тій самій VPC
module "eks" {
  source       = "./modules/eks"
  cluster_name = local.cluster_name
  subnet_ids   = module.vpc.private_subnet_ids # кластер і вузли — у приватних підмережах

  # Звичайна керована група вузлів (Auto Mode у цьому акаунті не працює — див. README lesson-7)
  auto_mode = false

  # Немає прав на iam:CreateRole — беремо готові ролі акаунта (лише читаємо, не змінюємо)
  existing_cluster_role_name = "focc-eks-cluster-role"
  existing_node_role_name    = "focc-eks-managed-node-role"

  # Група вузлів: Jenkins + Argo CD + застосунок не вміщаються в t3.small
  node_subnet_ids    = module.vpc.private_subnet_ids
  node_instance_type = "t3.medium"
  node_desired_size  = 3
  node_min_size      = 2
  node_max_size      = 4

  # EBS CSI driver — лише з IAM-роллю: без неї контролер падає (немає креденшелів).
  # У навчальному акаунті такої ролі немає, тож аддон вимкнений, поки не задано ebs_csi_role_arn.
  enable_ebs_csi_driver = var.ebs_csi_role_arn != null
  ebs_csi_role_arn      = var.ebs_csi_role_arn
}

# Підключаємо модуль RDS — звичайна база або Aurora-кластер
module "rds" {
  source = "./modules/rds"

  name       = "lesson-db-module-db-vm2026"
  use_aurora = var.use_aurora

  engine         = "postgres"
  engine_version = "17.7"
  multi_az       = false

  db_name  = "goit"
  username = "goit"
  password = var.db_password

  # БД у приватних підмережах, доступ лише зсередини VPC
  vpc_id              = module.vpc.vpc_id
  subnet_ids          = module.vpc.private_subnet_ids
  allowed_cidr_blocks = [local.vpc_cidr]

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

  app_repo_url       = var.app_repo_url
  app_repo_branch    = var.app_repo_branch
  jenkinsfile_path   = "lesson-db-module/Jenkinsfile"
  ecr_repository_url = module.ecr.repository_url
  gitops_repo_url    = var.gitops_repo_url
  github_username    = var.github_username
  github_token       = var.github_token

  depends_on = [module.eks] # спершу кластер і вузли
}

# Підключаємо модуль Argo CD (CD)
module "argo_cd" {
  source = "./modules/argo_cd"

  gitops_repo_url    = var.gitops_repo_url
  ecr_repository_url = module.ecr.repository_url

  depends_on = [module.eks]
}
