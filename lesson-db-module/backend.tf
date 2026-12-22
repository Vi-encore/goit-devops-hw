# Стейт зберігається в S3, блокування — через DynamoDB.
# Бакет і таблицю створює модуль s3-backend цього ж проєкту, тому під час
# першого запуску цей блок треба закоментувати (див. README).
# Змінні тут використовувати не можна — лише фіксовані значення.
terraform {
  backend "s3" {
    bucket         = "goit-devops-tfstate-vm2026"
    key            = "lesson-db-module/terraform.tfstate"
    region         = "us-west-2"
    dynamodb_table = "terraform-locks-vm2026"
    encrypt        = true
  }
}
