output "role_arn" {
  description = "IAM role ARN for the GPU pricing exporter service account"
  value       = aws_iam_role.pricing_exporter.arn
}

output "role_name" {
  description = "IAM role name"
  value       = aws_iam_role.pricing_exporter.name
}
