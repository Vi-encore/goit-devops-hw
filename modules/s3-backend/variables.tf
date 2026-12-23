variable "bucket_name" {
  description = "Ім'я S3-бакета для стейтів (унікальне в усьому AWS, малими літерами)"
  type        = string
}

variable "table_name" {
  description = "Ім'я DynamoDB-таблиці для блокування стейтів"
  type        = string
}
