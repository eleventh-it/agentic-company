output "instance_id" {
  description = "EC2 instance running Hermes Agent."
  value       = aws_instance.hermes.id
}

output "web_ui_tunnel_command" {
  description = "Forward the Hermes web UI to http://localhost:9120 on your machine."
  value       = "aws ssm start-session --region ${var.region} --target ${aws_instance.hermes.id} --document-name AWS-StartPortForwardingSession --parameters '{\"portNumber\":[\"9120\"],\"localPortNumber\":[\"9120\"]}'"
}

output "ssm_env_path" {
  description = "Put LLM API keys here as SecureString parameters, one per environment variable."
  value       = local.ssm_env_path
}
