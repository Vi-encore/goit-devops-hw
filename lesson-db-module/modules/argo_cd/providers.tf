# Як і в модулі jenkins: лише перелік провайдерів, налаштування — у кореневому main.tf
terraform {
  required_providers {
    helm = {
      source = "hashicorp/helm"
    }
    kubernetes = {
      source = "hashicorp/kubernetes"
    }
  }
}
