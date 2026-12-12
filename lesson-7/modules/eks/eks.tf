# Два режими кластера:
# - auto_mode = false — звичайна керована група вузлів (aws_eks_node_group);
# - auto_mode = true  — EKS Auto Mode: вузли, мережу подів і балансувальники веде AWS.
# Ролі: створюються модулем або беруться готові (existing_*_role_name).

locals {
  # Політики ролей залежать від режиму
  cluster_policies = var.auto_mode ? [
    "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy",
    "arn:aws:iam::aws:policy/AmazonEKSComputePolicy",
    "arn:aws:iam::aws:policy/AmazonEKSBlockStoragePolicy",
    "arn:aws:iam::aws:policy/AmazonEKSLoadBalancingPolicy",
    "arn:aws:iam::aws:policy/AmazonEKSNetworkingPolicy",
    ] : [
    "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy",
  ]

  node_policies = var.auto_mode ? [
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodeMinimalPolicy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly",
    ] : [
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
    "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly",
  ]

  create_cluster_role = var.existing_cluster_role_name == null
  create_node_role    = var.existing_node_role_name == null

  # one() повертає null для порожнього списку — тож береться та роль, що існує
  cluster_role_arn = coalesce(one(data.aws_iam_role.existing_cluster[*].arn), one(aws_iam_role.cluster[*].arn))
  node_role_arn    = coalesce(one(data.aws_iam_role.existing_node[*].arn), one(aws_iam_role.node[*].arn))
}

# --- Готові ролі: лише читаємо, Terraform ними не керує і не видаляє ---

data "aws_iam_role" "existing_cluster" {
  count = local.create_cluster_role ? 0 : 1
  name  = var.existing_cluster_role_name
}

data "aws_iam_role" "existing_node" {
  count = local.create_node_role ? 0 : 1
  name  = var.existing_node_role_name
}

# --- IAM-роль кластера: від її імені EKS керує ресурсами AWS ---

resource "aws_iam_role" "cluster" {
  count = local.create_cluster_role ? 1 : 0
  name  = "${var.cluster_name}-cluster-role"

  # Хто може "вдягнути" роль — сервіс EKS (TagSession потрібен Auto Mode)
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })
}

resource "aws_iam_role_policy_attachment" "cluster" {
  for_each = local.create_cluster_role ? toset(local.cluster_policies) : toset([])

  role       = aws_iam_role.cluster[0].name
  policy_arn = each.value
}

# --- IAM-роль вузлів (EC2-машин, на яких працюють поди) ---

resource "aws_iam_role" "node" {
  count = local.create_node_role ? 1 : 0
  name  = "${var.cluster_name}-node-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "node" {
  for_each = local.create_node_role ? toset(local.node_policies) : toset([])

  role       = aws_iam_role.node[0].name
  policy_arn = each.value
}

# --- Сам кластер (control plane) ---

resource "aws_eks_cluster" "this" {
  name     = var.cluster_name
  version  = var.cluster_version # null — актуальна версія за замовчуванням
  role_arn = local.cluster_role_arn

  vpc_config {
    subnet_ids              = var.subnet_ids
    endpoint_public_access  = true # kubectl з CloudShell
    endpoint_private_access = true # вузли ходять до API всередині VPC
  }

  # Доступ через EKS access entries; хто створив кластер — одразу адмін
  access_config {
    authentication_mode                         = "API_AND_CONFIG_MAP"
    bootstrap_cluster_creator_admin_permissions = true
  }

  # В Auto Mode мережу (CNI), kube-proxy і CoreDNS дає сам AWS
  bootstrap_self_managed_addons = !var.auto_mode

  # --- Auto Mode: три блоки вмикаються лише разом ---
  dynamic "compute_config" {
    for_each = var.auto_mode ? [1] : []
    content {
      enabled       = true
      node_pools    = ["general-purpose"] # вбудований пул вузлів
      node_role_arn = local.node_role_arn
    }
  }

  dynamic "kubernetes_network_config" {
    for_each = var.auto_mode ? [1] : []
    content {
      elastic_load_balancing {
        enabled = true # Service LoadBalancer -> NLB
      }
    }
  }

  dynamic "storage_config" {
    for_each = var.auto_mode ? [1] : []
    content {
      block_storage {
        enabled = true # диски EBS для PersistentVolume
      }
    }
  }

  depends_on = [aws_iam_role_policy_attachment.cluster]
}

# --- Звичайний режим: група вузлів, якою керує AWS ---

resource "aws_eks_node_group" "this" {
  count = var.auto_mode ? 0 : 1

  cluster_name    = aws_eks_cluster.this.name
  node_group_name = "${var.cluster_name}-nodes"
  node_role_arn   = local.node_role_arn
  subnet_ids      = var.node_subnet_ids
  instance_types  = [var.node_instance_type]

  scaling_config {
    desired_size = var.node_desired_size
    min_size     = var.node_min_size
    max_size     = var.node_max_size
  }

  depends_on = [aws_iam_role_policy_attachment.node]
}

# --- metrics-server: дає HPA дані про CPU подів ---

resource "aws_eks_addon" "metrics_server" {
  cluster_name = aws_eks_cluster.this.name
  addon_name   = "metrics-server"

  # Аддону потрібні вузли (в Auto Mode AWS створить їх сам під поди аддону)
  depends_on = [aws_eks_node_group.this]
}
