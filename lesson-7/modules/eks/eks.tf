# --- IAM-ролі: створюємо свої або беремо готові ---
# Якщо задано existing_*_role_name — роль не створюється (потрібне лише iam:PassRole)

data "aws_iam_role" "existing_cluster" {
  count = var.existing_cluster_role_name != null ? 1 : 0
  name  = var.existing_cluster_role_name
}

data "aws_iam_role" "existing_node" {
  count = var.existing_node_role_name != null ? 1 : 0
  name  = var.existing_node_role_name
}

locals {
  # one() повертає null для порожнього списку — тож береться та роль, що існує
  cluster_role_arn = coalesce(one(data.aws_iam_role.existing_cluster[*].arn), one(aws_iam_role.cluster[*].arn))
  node_role_arn    = coalesce(one(data.aws_iam_role.existing_node[*].arn), one(aws_iam_role.node[*].arn))
}

# --- IAM-роль кластера: від її імені EKS керує ресурсами AWS ---

resource "aws_iam_role" "cluster" {
  count = var.existing_cluster_role_name == null ? 1 : 0
  name  = "${var.cluster_name}-cluster-role"

  # Хто може "вдягнути" роль — сервіс EKS
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "eks.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "cluster_policy" {
  count      = var.existing_cluster_role_name == null ? 1 : 0
  role       = aws_iam_role.cluster[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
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

  depends_on = [aws_iam_role_policy_attachment.cluster_policy]
}

# --- IAM-роль вузлів (EC2-машин, на яких працюють поди) ---

resource "aws_iam_role" "node" {
  count = var.existing_node_role_name == null ? 1 : 0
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

# Вузол у кластері, мережа подів (CNI) і pull образів з ECR
resource "aws_iam_role_policy_attachment" "node" {
  for_each = var.existing_node_role_name == null ? toset([
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
    "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly",
  ]) : toset([])

  role       = aws_iam_role.node[0].name
  policy_arn = each.value
}

# --- Група вузлів, якою керує AWS ---

resource "aws_eks_node_group" "this" {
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

  # Аддону потрібні вузли, щоб запустити свої поди
  depends_on = [aws_eks_node_group.this]
}
