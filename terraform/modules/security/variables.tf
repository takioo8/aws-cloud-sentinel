# Security Module — Input Variables

variable "project_name" {
  description = "Project name used for resource naming and tagging"
  type        = string
}

variable "aws_region" {
  description = "AWS region for deployment"
  type        = string
}

variable "vpc_id" {
  description = "ID of the VPC"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC"
  type        = string
}

variable "allowed_ssh_cidrs" {
  description = "CIDR blocks allowed to SSH to the bastion host"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "allowed_grafana_cidrs" {
  description = "CIDR blocks allowed to access Grafana and Prometheus UIs"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "sns_topic_arn" {
  description = "ARN of an existing SNS topic (leave empty to create one)"
  type        = string
  default     = ""
}

variable "enable_guardduty" {
  description = "Whether to enable AWS GuardDuty"
  type        = bool
  default     = true
}

variable "common_tags" {
  description = "Common tags applied to all resources"
  type        = map(string)
  default     = {}
}