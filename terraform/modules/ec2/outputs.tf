# EC2 Module — Outputs

output "monitoring_hub_id" {
  description = "Instance ID of the monitoring hub"
  value       = aws_instance.monitoring_hub.id
}

output "monitoring_hub_public_ip" {
  description = "Public IP of the monitoring hub"
  value       = aws_instance.monitoring_hub.public_ip
}

output "monitoring_hub_private_ip" {
  description = "Private IP of the monitoring hub"
  value       = aws_instance.monitoring_hub.private_ip
}

output "web_server_id" {
  description = "Instance ID of the web server"
  value       = aws_instance.web_server.id
}

output "web_server_private_ip" {
  description = "Private IP of the web server"
  value       = aws_instance.web_server.private_ip
}

output "bastion_id" {
  description = "Instance ID of the bastion host"
  value       = aws_instance.bastion.id
}

output "bastion_public_ip" {
  description = "Public IP of the bastion host"
  value       = aws_instance.bastion.public_ip
}

output "key_pair_name" {
  description = "Name of the created SSH key pair"
  value       = aws_key_pair.main.key_name
}

output "grafana_url" {
  description = "URL to access the Grafana dashboard"
  value       = "http://${aws_instance.monitoring_hub.public_ip}:3000"
}

output "prometheus_url" {
  description = "URL to access the Prometheus UI"
  value       = "http://${aws_instance.monitoring_hub.public_ip}:9090"
}