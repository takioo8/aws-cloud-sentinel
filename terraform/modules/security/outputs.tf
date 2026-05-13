# Security Module — Outputs

output "kms_key_arn" {
  description = "ARN of the KMS encryption key"
  value       = aws_kms_key.main.arn
}

output "kms_key_id" {
  description = "ID of the KMS encryption key"
  value       = aws_kms_key.main.key_id
}

output "monitoring_sg_id" {
  description = "Security group ID for the monitoring hub"
  value       = aws_security_group.monitoring_hub.id
}

output "web_sg_id" {
  description = "Security group ID for the web server"
  value       = aws_security_group.web_server.id
}

output "bastion_sg_id" {
  description = "Security group ID for the bastion host"
  value       = aws_security_group.bastion.id
}

output "db_sg_id" {
  description = "Security group ID for the RDS instance"
  value       = aws_security_group.rds.id
}

output "monitoring_instance_profile_name" {
  description = "IAM instance profile name for the monitoring hub"
  value       = aws_iam_instance_profile.monitoring_hub.name
}

output "web_instance_profile_name" {
  description = "IAM instance profile name for the web server"
  value       = aws_iam_instance_profile.web_server.name
}

output "sns_topic_arn" {
  description = "ARN of the SNS alert topic"
  value       = aws_sns_topic.alerts.arn
}

output "guardduty_detector_id" {
  description = "ID of the GuardDuty detector"
  value       = aws_guardduty_detector.main.id
}