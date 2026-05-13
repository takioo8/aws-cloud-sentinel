# VPC Module — Outputs

output "vpc_id" {
  description = "ID of the created VPC"
  value       = aws_vpc.main.id
}

output "public_subnet_id" {
  description = "ID of the public subnet"
  value       = aws_subnet.public.id
}

output "private_subnet_id" {
  description = "ID of the private subnet"
  value       = aws_subnet.private.id
}

output "public_subnet_cidr" {
  description = "CIDR block of the public subnet"
  value       = aws_subnet.public.cidr_block
}

output "private_subnet_cidr" {
  description = "CIDR block of the private subnet"
  value       = aws_subnet.private.cidr_block
}

output "nat_gateway_ip" {
  description = "Public IP of the NAT Gateway"
  value       = aws_eip.nat.public_ip
}

output "flow_log_bucket_arn" {
  description = "ARN of the S3 bucket storing VPC Flow Logs"
  value       = aws_s3_bucket.flow_logs.arn
}

output "flow_log_bucket_name" {
  description = "Name of the S3 bucket storing VPC Flow Logs"
  value       = aws_s3_bucket.flow_logs.id
}