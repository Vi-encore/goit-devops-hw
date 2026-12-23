output "s3_bucket_name" {
  description = "Ім'я S3-бакета"
  value       = aws_s3_bucket.this.id
}

output "s3_bucket_url" {
  description = "URL S3-бакета"
  value       = "https://${aws_s3_bucket.this.bucket_regional_domain_name}"
}

output "dynamodb_table_name" {
  description = "Ім'я DynamoDB-таблиці"
  value       = aws_dynamodb_table.this.name
}
