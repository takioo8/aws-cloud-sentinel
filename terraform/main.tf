# =============================================================================
# AWS Cloud Sentinel — Root Terraform Configuration
# =============================================================================
# Wires together the VPC, EC2, RDS, and Security modules into a cohesive
# hub-and-spoke monitoring architecture.

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Optional: Uncomment to use S3 backend for state management
  # backend "s3" {
  #   bucket         = "aws-cloud-sentinel-tfstate"
  #   key            = "terraform.tfstate"
  #   region         = "us-east-1"
  #   encrypt        = true
  #   dynamodb_table = "aws-cloud-sentinel-tf-lock"
  # }
}

# =============================================================================
# AWS Provider
# =============================================================================
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = var.common_tags
  }
}

# =============================================================================
# Data Sources
# =============================================================================
data "aws_availability_zones" "available" {
  state = "available"
}

# =============================================================================
# VPC Module
# =============================================================================
module "vpc" {
  source = "./modules/vpc"

  project_name          = var.project_name
  vpc_cidr              = var.vpc_cidr
  public_subnet_cidr    = var.public_subnet_cidr
  private_subnet_cidr   = var.private_subnet_cidr
  availability_zone     = var.availability_zone
  flow_log_kms_key_arn  = module.security.kms_key_arn
  flow_log_retention_days = var.flow_log_retention_days
  force_destroy_buckets = var.force_destroy_buckets
  common_tags           = var.common_tags
}

# =============================================================================
# Security Module
# =============================================================================
module "security" {
  source = "./modules/security"

  project_name         = var.project_name
  aws_region           = var.aws_region
  vpc_id               = module.vpc.vpc_id
  vpc_cidr             = var.vpc_cidr
  allowed_ssh_cidrs    = var.allowed_ssh_cidrs
  allowed_grafana_cidrs = var.allowed_grafana_cidrs
  enable_guardduty     = var.enable_guardduty
  common_tags          = var.common_tags
}

# =============================================================================
# EC2 Module
# =============================================================================
module "ec2" {
  source = "./modules/ec2"

  project_name                   = var.project_name
  aws_region                     = var.aws_region
  ssh_public_key                 = var.ssh_public_key
  monitoring_instance_type       = var.monitoring_instance_type
  web_instance_type              = var.web_instance_type
  bastion_instance_type          = var.bastion_instance_type
  public_subnet_id               = module.vpc.public_subnet_id
  private_subnet_id              = module.vpc.private_subnet_id
  monitoring_sg_id               = module.security.monitoring_sg_id
  web_sg_id                      = module.security.web_sg_id
  bastion_sg_id                  = module.security.bastion_sg_id
  monitoring_instance_profile_name = module.security.monitoring_instance_profile_name
  web_instance_profile_name      = module.security.web_instance_profile_name
  prometheus_version             = var.prometheus_version
  grafana_version                = var.grafana_version
  alertmanager_version           = var.alertmanager_version
  node_exporter_version          = var.node_exporter_version
  cloudwatch_exporter_version    = var.cloudwatch_exporter_version
  sns_topic_arn                  = module.security.sns_topic_arn
  ses_sender_email               = var.ses_sender_email
  alert_email                    = var.alert_email
  common_tags                    = var.common_tags
}

# =============================================================================
# RDS Module
# =============================================================================
module "rds" {
  source = "./modules/rds"

  project_name           = var.project_name
  private_subnet_id      = module.vpc.private_subnet_id
  db_sg_id               = module.security.db_sg_id
  kms_key_arn            = module.security.kms_key_arn
  db_engine              = var.db_engine
  db_engine_version      = var.db_engine_version
  db_instance_class      = var.db_instance_class
  db_allocated_storage   = var.db_allocated_storage
  db_max_allocated_storage = var.db_max_allocated_storage
  db_name                = var.db_name
  db_username            = var.db_username
  db_password            = var.db_password
  db_port                = var.db_port
  skip_final_snapshot    = var.skip_final_snapshot
  deletion_protection    = var.deletion_protection
  backup_retention_period = var.backup_retention_period
  common_tags            = var.common_tags
}