# VPC Module — Input Variables

variable "project_name" {
  description = "Project name used for resource naming and tagging"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public subnet"
  type        = string
  default     = "10.0.1.0/24"
}

variable "private_subnet_cidr" {
  description = "CIDR block for the private subnet"
  type        = string
  default     = "10.0.2.0/24"
}

variable "availability_zone" {
  description = "AWS availability zone for subnet placement"
  type        = string
  default     = "us-east-1a"
}

variable "flow_log_kms_key_arn" {
  description = "ARN of the KMS key used to encrypt VPC Flow Logs in S3"
  type        = string
}

variable "flow_log_retention_days" {
  description = "Number of days to retain VPC Flow Logs in S3"
  type        = number
  default     = 30
}

variable "force_destroy_buckets" {
  description = "Whether to force-destroy S3 buckets on terraform destroy (set false for production)"
  type        = bool
  default     = false
}

variable "common_tags" {
  description = "Common tags applied to all resources"
  type        = map(string)
  default     = {}
}