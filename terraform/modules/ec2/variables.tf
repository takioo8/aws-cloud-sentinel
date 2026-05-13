# EC2 Module — Input Variables

variable "project_name" {
  description = "Project name used for resource naming and tagging"
  type        = string
}

variable "aws_region" {
  description = "AWS region for deployment"
  type        = string
}

variable "ssh_public_key" {
  description = "SSH public key content for EC2 key pair"
  type        = string
  sensitive   = true
}

variable "monitoring_instance_type" {
  description = "EC2 instance type for the monitoring hub"
  type        = string
  default     = "t3.medium"
}

variable "web_instance_type" {
  description = "EC2 instance type for the web server"
  type        = string
  default     = "t3.micro"
}

variable "bastion_instance_type" {
  description = "EC2 instance type for the bastion host"
  type        = string
  default     = "t3.micro"
}

variable "public_subnet_id" {
  description = "ID of the public subnet"
  type        = string
}

variable "private_subnet_id" {
  description = "ID of the private subnet"
  type        = string
}

variable "monitoring_sg_id" {
  description = "Security group ID for the monitoring hub"
  type        = string
}

variable "web_sg_id" {
  description = "Security group ID for the web server"
  type        = string
}

variable "bastion_sg_id" {
  description = "Security group ID for the bastion host"
  type        = string
}

variable "monitoring_instance_profile_name" {
  description = "IAM instance profile name for the monitoring hub"
  type        = string
}

variable "web_instance_profile_name" {
  description = "IAM instance profile name for the web server"
  type        = string
}

# Software versions
variable "prometheus_version" {
  description = "Prometheus version to install"
  type        = string
  default     = "2.52.0"
}

variable "grafana_version" {
  description = "Grafana version to install"
  type        = string
  default     = "11.0.0"
}

variable "alertmanager_version" {
  description = "Alertmanager version to install"
  type        = string
  default     = "0.27.0"
}

variable "node_exporter_version" {
  description = "Node Exporter version to install"
  type        = string
  default     = "1.8.1"
}

variable "cloudwatch_exporter_version" {
  description = "CloudWatch Exporter version to install"
  type        = string
  default     = "0.16.0"
}

# Alerting
variable "sns_topic_arn" {
  description = "ARN of the SNS topic for alert notifications"
  type        = string
  default     = ""
}

variable "ses_sender_email" {
  description = "Verified SES sender email address"
  type        = string
  default     = ""
}

variable "alert_email" {
  description = "Email address to receive alerts"
  type        = string
  default     = ""
}

variable "common_tags" {
  description = "Common tags applied to all resources"
  type        = map(string)
  default     = {}
}