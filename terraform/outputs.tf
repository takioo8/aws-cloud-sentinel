# =============================================================================
# AWS Cloud Sentinel — Root Outputs
# =============================================================================

# --- Networking ---
output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "public_subnet_id" {
  description = "Public subnet ID"
  value       = module.vpc.public_subnet_id
}

output "private_subnet_id" {
  description = "Private subnet ID"
  value       = module.vpc.private_subnet_id
}

output "flow_log_bucket_name" {
  description = "S3 bucket for VPC Flow Logs"
  value       = module.vpc.flow_log_bucket_name
}

# --- Compute ---
output "monitoring_hub_public_ip" {
  description = "Public IP of the monitoring hub"
  value       = module.ec2.monitoring_hub_public_ip
}

output "monitoring_hub_private_ip" {
  description = "Private IP of the monitoring hub"
  value       = module.ec2.monitoring_hub_private_ip
}

output "web_server_private_ip" {
  description = "Private IP of the web server"
  value       = module.ec2.web_server_private_ip
}

output "bastion_public_ip" {
  description = "Public IP of the bastion host"
  value       = module.ec2.bastion_public_ip
}

output "key_pair_name" {
  description = "SSH key pair name"
  value       = module.ec2.key_pair_name
}

# --- Access URLs ---
output "grafana_url" {
  description = "Grafana dashboard URL"
  value       = module.ec2.grafana_url
}

output "prometheus_url" {
  description = "Prometheus UI URL"
  value       = module.ec2.prometheus_url
}

# --- Database ---
output "db_endpoint" {
  description = "RDS endpoint (hostname:port)"
  value       = module.rds.db_endpoint
}

output "db_name" {
  description = "Database name"
  value       = module.rds.db_name
}

# --- Security ---
output "kms_key_arn" {
  description = "KMS encryption key ARN"
  value       = module.security.kms_key_arn
}

output "sns_topic_arn" {
  description = "SNS alert topic ARN"
  value       = module.security.sns_topic_arn
}

output "guardduty_detector_id" {
  description = "GuardDuty detector ID"
  value       = module.security.guardduty_detector_id
}

# --- SSH Instructions ---
output "ssh_bastion_command" {
  description = "Command to SSH into the bastion host"
  value       = "ssh -i ~/.ssh/${var.project_name}.pem ec2-user@${module.ec2.bastion_public_ip}"
}

output "ssh_web_server_command" {
  description = "Command to SSH into the web server via bastion (proxy jump)"
  value       = "ssh -i ~/.ssh/${var.project_name}.pem -J ec2-user@${module.ec2.bastion_public_ip} ec2-user@${module.ec2.web_server_private_ip}"
}