# --- EBS CSI driver: дає Kubernetes диски EBS для PersistentVolume ---
# Драйверу потрібні права EC2 (CreateVolume, AttachVolume...). Зазвичай це окрема
# IAM-роль через IRSA, але в навчальному акаунті немає iam:CreateRole.
# Тому роль передається готова (ebs_csi_role_arn). Без неї контролер падає в CrashLoopBackOff:
# "no EC2 IMDS role found" — і аддон ніколи не стає ACTIVE (перевірено, див. README).

resource "aws_eks_addon" "ebs_csi_driver" {
  count = var.enable_ebs_csi_driver ? 1 : 0

  cluster_name             = aws_eks_cluster.this.name
  addon_name               = "aws-ebs-csi-driver"
  service_account_role_arn = var.ebs_csi_role_arn # null — без окремої ролі

  # Контролеру драйвера потрібні вузли
  depends_on = [aws_eks_node_group.this]
}
