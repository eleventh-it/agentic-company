output "n8n_access_key_id" {
  description = "Access Key ID for the n8n AWS (IAM) credential."
  value       = aws_iam_access_key.n8n.id
}

output "n8n_secret_access_key" {
  description = "Secret Access Key for the n8n AWS (IAM) credential."
  value       = aws_iam_access_key.n8n.secret
  sensitive   = true
}

output "bedrock_region" {
  description = "Region to select in the n8n credential and on the Bedrock node."
  value       = var.bedrock_region
}
