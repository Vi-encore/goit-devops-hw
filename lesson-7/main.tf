terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

# Регіон, у якому створюються всі ресурси
provider "aws" {
  region = "us-west-2"

  # Теги на всіх ресурсах — щоб у спільному акаунті було видно, чиї вони
  default_tags {
    tags = {
      Project   = "goit-devops-hw"
      Lesson    = "lesson-7"
      Owner     = "vm2026"
      ManagedBy = "terraform"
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
  vpc_name           = "lesson-7-vpc"
  cluster_name       = local.cluster_name
}

# Підключаємо модуль ECR
module "ecr" {
  source       = "./modules/ecr"
  ecr_name     = "lesson-7-ecr-vm2026"
  scan_on_push = true
}

# Підключаємо модуль EKS — кластер у тій самій VPC
module "eks" {
  source       = "./modules/eks"
  cluster_name = local.cluster_name
  subnet_ids   = module.vpc.private_subnet_ids # кластер і вузли — у приватних підмережах

  # EKS Auto Mode: вузли під поди створює AWS (див. README — чому так)
  auto_mode = true

  # Немає прав на iam:CreateRole — беремо готові ролі акаунта (лише читаємо, не змінюємо)
  existing_cluster_role_name = "focc-eks-cluster-role"
  existing_node_role_name    = "focc-eks-node-role"

  # Для звичайного режиму (auto_mode = false) — група вузлів:
  # node_subnet_ids    = module.vpc.private_subnet_ids
  # node_instance_type = "t3.small"
  # node_desired_size  = 2
  # node_min_size      = 2
  # node_max_size      = 3
}

# Ім'я кластера потрібне і модулю vpc (теги), і модулю eks
locals {
  cluster_name = "lesson-7-eks-vm2026"
}
