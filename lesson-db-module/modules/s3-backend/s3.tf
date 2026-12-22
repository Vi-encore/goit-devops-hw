# Бакет для стейт-файлів Terraform
resource "aws_s3_bucket" "this" {
  bucket = var.bucket_name

  # Дозволяє terraform destroy видалити бакет разом з усіма версіями файлів
  force_destroy = true

  tags = {
    Name = var.bucket_name
  }
}

# Версіювання — зберігає історію кожного стейту
resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Шифрування файлів у бакеті
resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Повністю закриваємо публічний доступ — у стейті можуть бути секрети
resource "aws_s3_bucket_public_access_block" "this" {
  bucket = aws_s3_bucket.this.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
