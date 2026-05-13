# EC2 Module: Compute Layer
#
# Provisions the Monitoring Hub (Prometheus + Grafana + Alertmanager),
# Web Server (Node Exporter + CloudWatch Exporter), and Bastion Host.

# =============================================================================
# Latest Amazon Linux 2023 AMI
# =============================================================================
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# =============================================================================
# SSH Key Pair
# =============================================================================
resource "aws_key_pair" "main" {
  key_name   = "${var.project_name}-key"
  public_key = var.ssh_public_key

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-keypair"
    }
  )
}

# =============================================================================
# Monitoring Hub — Prometheus + Grafana + Alertmanager
# =============================================================================
resource "aws_instance" "monitoring_hub" {
  ami                    = data.aws_ami.amazon_linux_2023.id
  instance_type          = var.monitoring_instance_type
  subnet_id              = var.public_subnet_id
  vpc_security_group_ids = [var.monitoring_sg_id]
  key_name               = aws_key_pair.main.key_name
  iam_instance_profile   = var.monitoring_instance_profile_name

  root_block_device {
    volume_type = "gp3"
    volume_size = 30
    encrypted   = true
  }

  user_data = templatefile("${path.module}/templates/user-data.sh.tpl", {
    role                = "monitoring-hub"
    prometheus_version  = var.prometheus_version
    grafana_version     = var.grafana_version
    alertmanager_version = var.alertmanager_version
    node_exporter_version = var.node_exporter_version
    cloudwatch_exporter_version = var.cloudwatch_exporter_version
    aws_region          = var.aws_region
    sns_topic_arn       = var.sns_topic_arn
    ses_sender_email    = var.ses_sender_email
    alert_email         = var.alert_email
  })

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-monitoring-hub"
      Role = "monitoring"
    }
  )
}

# =============================================================================
# Web Server — Application + Node Exporter + CloudWatch Exporter
# =============================================================================
resource "aws_instance" "web_server" {
  ami                    = data.aws_ami.amazon_linux_2023.id
  instance_type          = var.web_instance_type
  subnet_id              = var.private_subnet_id
  vpc_security_group_ids = [var.web_sg_id]
  key_name               = aws_key_pair.main.key_name
  iam_instance_profile   = var.web_instance_profile_name

  root_block_device {
    volume_type = "gp3"
    volume_size = 20
    encrypted   = true
  }

  user_data = templatefile("${path.module}/templates/user-data.sh.tpl", {
    role                = "web-server"
    prometheus_version  = var.prometheus_version
    grafana_version     = var.grafana_version
    alertmanager_version = var.alertmanager_version
    node_exporter_version = var.node_exporter_version
    cloudwatch_exporter_version = var.cloudwatch_exporter_version
    aws_region          = var.aws_region
    sns_topic_arn       = var.sns_topic_arn
    ses_sender_email    = var.ses_sender_email
    alert_email         = var.alert_email
  })

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-web-server"
      Role = "application"
    }
  )
}

# =============================================================================
# Bastion Host — SSH Jump Box
# =============================================================================
resource "aws_instance" "bastion" {
  ami                    = data.aws_ami.amazon_linux_2023.id
  instance_type          = var.bastion_instance_type
  subnet_id              = var.public_subnet_id
  vpc_security_group_ids = [var.bastion_sg_id]
  key_name               = aws_key_pair.main.key_name

  root_block_device {
    volume_type = "gp3"
    volume_size = 10
    encrypted   = true
  }

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-bastion"
      Role = "bastion"
    }
  )
}