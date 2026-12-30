variable "environment" {
  type        = string
  description = "The environment. Only production is deployed today."
  default     = "production"

  validation {
    condition     = contains(["staging", "production"], var.environment)
    error_message = "Environment must be either 'staging' or 'production'."
  }
}

variable "region" {
  type        = string
  description = "AWS region for every resource."
  default     = "eu-west-1"
}

variable "availability_zone" {
  type        = string
  description = "AZ for the instance and its data volume, which must share one."
  default     = "eu-west-1a"
}

variable "instance_type" {
  type        = string
  description = "Hermes needs 2-4 GB of RAM and 2 cores; browser tools need the upper end."
  default     = "t3.medium"
}

variable "hermes_image" {
  type        = string
  description = "Hermes Agent image. Pin a version: changing it replaces the instance, the data volume stays."
  default     = "nousresearch/hermes-agent:v1.1.2"
}

variable "data_volume_size_gb" {
  type        = number
  description = "Size of the EBS volume mounted at /opt/data (config, keys, sessions, memories, skills)."
  default     = 20
}
