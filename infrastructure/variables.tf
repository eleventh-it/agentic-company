variable "environment" {
  type        = string
  description = "The environment (staging or production)"

  validation {
    condition     = contains(["staging", "production"], var.environment)
    error_message = "Environment must be either 'staging' or 'production'."
  }
}

variable "bedrock_region" {
  type        = string
  description = "AWS region where n8n will invoke Bedrock models."
  default     = "eu-west-1"
}
