# Таблиця для блокування стейту: поки хтось виконує apply, інший не зможе
resource "aws_dynamodb_table" "this" {
  name         = var.table_name
  billing_mode = "PAY_PER_REQUEST" # платимо лише за запити
  hash_key     = "LockID"          # саме це ім'я ключа очікує Terraform

  attribute {
    name = "LockID"
    type = "S"
  }

  tags = {
    Name = var.table_name
  }
}
