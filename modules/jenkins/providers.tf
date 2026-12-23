# Модуль лише оголошує, які провайдери йому потрібні.
# Самі провайдери (адреса кластера, авторизація) налаштовані в кореневому main.tf —
# так модуль можна підключати з depends_on, а кластер створюється в тому ж apply.
terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
    helm = {
      source = "hashicorp/helm"
    }
    kubernetes = {
      source = "hashicorp/kubernetes"
    }
  }
}
