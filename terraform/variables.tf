# =============================================================================
# AWS Cloud Sentinel — Root Variables
# =============================================================================

# --- General ---
variable "project_name" {
  description = "Project name used for resource naming and tagging"
  type        = string
  default     = "aws-cloud-sentinel"
}

variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
  default     = "us-east-1"
}

variable "availability_zone" {
  description = "AWS availability zone for subnet placement"
  type        = string
  default     = "us-east-1a"
}

variable "common_tags" {
  description = "Tags applied to all taggable resources"
  type        = map(string)
  default = {
    Project     = "aws-cloud-sentinel"
    Environment = "demo"
    ManagedBy   = "terraform"
  }
}

# --- Networking ---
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

variable "flow_log_retention_days" {
  description = "Days to retain VPC Flow Logs in S3"
  type        = number
  default     = 30
}

variable "force_destroy_buckets" {
  description = "Force-destroy S3 buckets on terraform destroy"
  type        = bool
  default     = false
}

# --- Compute ---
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

# --- Software Versions ---
variable "prometheus_version" {
  description = "Prometheus version"
  type        = string
  default     = "2.52.0"
}

variable "grafana_version" {
  description = "Grafana version"
  type        = string
  default     = "11.0.0"
}

variable "alertmanager_version" {
  description = "Alertmanager version"
  type        = string
  default     = "0.27.0"
}

variable "node_exporter_version" {
  description = "Node Exporter version"
  type        = string
  default     = "1.8.1"
}

variable "cloudwatch_exporter_version" {
  description = "CloudWatch Exporter version"
  type        = string
  default     = "0.16.0"
}

# --- Database ---
variable "db_engine" {
  description = "RDS database engine"
  type        = string
  default     = "mysql"
}

variable "db_engine_version" {
  description = "RDS engine version"
  type        = string
  default     = "8.0.35"
}

variable "db_instance_class" {
  description = "RDS instance class"
  type        = string
  default     = "db.t3.micro"
}

variable "db_allocated_storage" {
  description = "RDS allocated storage (GB)"
  type        = number
  default     = 20
}

variable "db_max_allocated_storage" {
  description = "RDS max autoscaling storage (GB)"
  type        = number
  default     = 100
}

variable "db_name" {
  description = "Initial database name"
  type        = string
  default     = "cloudsentinel"
}

variable "db_username" {
  description = "Master database username"
  type        = string
  default     = "admin"
}

variable "db_password" {
  description = "Master database password"
  type        = string
  sensitive   = true
}

variable "db_port" {
  description = "Database port"
  type        = number
  default     = 3306
}

variable "skip_final_snapshot" {
  description = "Skip final RDS snapshot on destroy"
  type        = bool
  default     = false
}

variable "deletion_protection" {
  description = "Enable RDS deletion protection"
  type        = bool
  default     = false
}

variable "backup_retention_period" {
  description = "RDS backup retention in days"
  type        = number
  default     = 7
}

# --- Security ---
variable "allowed_ssh_cidrs" {
  description = "CIDR blocks allowed to SSH to bastion"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "allowed_grafana_cidrs" {
  description = "CIDR blocks allowed to access Grafana/Prometheus UIs"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "enable_guardduty" {
  description = "Enable AWS GuardDuty threat detection"
  type        = bool
  default     = true
}

# --- Alerting ---
variable "ses_sender_email" {
  description = "Verified SES sender email address"
  type        = string
  default     = ""
}

variable "alert_email" {
  description = "Email address to receive Prometheus alerts"
  type        = string
  default     = ""
}