# IRSA (IAM Roles for Service Accounts) і EBS CSI driver.
# IRSA дає окремому поду власну IAM-роль: кластер підписує токен ServiceAccount,
# а IAM довіряє цьому підпису через OIDC-провайдер. Ключі AWS у кластері не потрібні.

locals {
  oidc_issuer   = aws_eks_cluster.this.identity[0].oidc[0].issuer
  oidc_provider = replace(local.oidc_issuer, "https://", "")

  create_ebs_csi_role = var.enable_ebs_csi_driver && var.enable_irsa && var.ebs_csi_role_arn == null
  ebs_csi_role_arn    = local.create_ebs_csi_role ? aws_iam_role.ebs_csi[0].arn : var.ebs_csi_role_arn
}

# IAM починає довіряти токенам, які видає цей кластер
resource "aws_iam_openid_connect_provider" "this" {
  count = var.enable_irsa ? 1 : 0

  url            = local.oidc_issuer
  client_id_list = ["sts.amazonaws.com"]
}

# --- Роль драйвера: створювати, підключати й видаляти диски EBS ---

resource "aws_iam_role" "ebs_csi" {
  count = local.create_ebs_csi_role ? 1 : 0
  name  = "${var.cluster_name}-ebs-csi-role"

  # Роль може взяти лише ServiceAccount контролера драйвера
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.this[0].arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.oidc_provider}:aud" = "sts.amazonaws.com"
          "${local.oidc_provider}:sub" = "system:serviceaccount:kube-system:ebs-csi-controller-sa"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ebs_csi" {
  count = local.create_ebs_csi_role ? 1 : 0

  role       = aws_iam_role.ebs_csi[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

# --- Сам драйвер: дає Kubernetes диски EBS для PersistentVolume ---

resource "aws_eks_addon" "ebs_csi_driver" {
  count = var.enable_ebs_csi_driver ? 1 : 0

  cluster_name             = aws_eks_cluster.this.name
  addon_name               = "aws-ebs-csi-driver"
  service_account_role_arn = local.ebs_csi_role_arn

  lifecycle {
    # Без ролі контролер падає в CrashLoopBackOff ("no EC2 IMDS role found"),
    # а apply чекає на аддон до таймауту (перевірено) — краще зупинитися одразу
    precondition {
      condition     = var.enable_irsa || var.ebs_csi_role_arn != null
      error_message = "Для EBS CSI driver потрібна IAM-роль: enable_irsa = true або ebs_csi_role_arn."
    }
  }

  # Контролеру драйвера потрібні вузли
  depends_on = [
    aws_eks_node_group.this,
    aws_iam_role_policy_attachment.ebs_csi,
  ]
}
