# Security Module: IAM, Security Groups, KMS, GuardDuty
#
# Implements least-privilege IAM roles, tiered security groups,
# KMS encryption keys, and GuardDuty threat detection.

# =============================================================================
# KMS Key — Multi-purpose encryption key
# =============================================================================
resource "aws_kms_key" "main" {
  description             = "KMS key for AWS Cloud Sentinel encryption (RDS, S3, Flow Logs)"
  deletion_window_in_days = 7
  enable_key_rotation     = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "Enable IAM User Permissions"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },
      {
        Sid    = "Allow CloudWatch Logs to encrypt"
        Effect = "Allow"
        Principal = {
          Service = "logs.${var.aws_region}.amazonaws.com"
        }
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*",
          "kms:DescribeKey"
        ]
        Resource = "*"
      }
    ]
  })

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-kms-key"
    }
  )
}

resource "aws_kms_alias" "main" {
  name          = "alias/${var.project_name}-key"
  target_key_id = aws_kms_key.main.key_id
}

# =============================================================================
# IAM Instance Profile — Monitoring Hub
# =============================================================================
resource "aws_iam_role" "monitoring_hub" {
  name = "${var.project_name}-monitoring-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-monitoring-role"
    }
  )
}

resource "aws_iam_policy" "monitoring_hub" {
  name        = "${var.project_name}-monitoring-policy"
  description = "Least-privilege policy for the Prometheus/Grafana monitoring hub"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "CloudWatchReadOnly"
        Effect = "Allow"
        Action = [
          "cloudwatch:GetMetricData",
          "cloudwatch:GetMetricStatistics",
          "cloudwatch:ListMetrics",
          "cloudwatch:DescribeAlarms"
        ]
        Resource = "*"
      },
      {
        Sid    = "RDSMonitoring"
        Effect = "Allow"
        Action = [
          "rds:DescribeDBInstances",
          "rds:ListTagsForResource"
        ]
        Resource = "*"
      },
      {
        Sid    = "EC2Describe"
        Effect = "Allow"
        Action = [
          "ec2:DescribeInstances",
          "ec2:DescribeTags",
          "ec2:DescribeRegions"
        ]
        Resource = "*"
      },
      {
        Sid    = "GuardDutyRead"
        Effect = "Allow"
        Action = [
          "guardduty:GetFindings",
          "guardduty:ListFindings",
          "guardduty:ListDetectors",
          "guardduty:GetDetector"
        ]
        Resource = "*"
      },
      {
        Sid    = "SNSPublish"
        Effect = "Allow"
        Action = [
          "sns:Publish"
        ]
        Resource = var.sns_topic_arn != "" ? var.sns_topic_arn : "*"
      },
      {
        Sid    = "SESSendEmail"
        Effect = "Allow"
        Action = [
          "ses:SendEmail",
          "ses:SendRawEmail"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "monitoring_hub" {
  role       = aws_iam_role.monitoring_hub.name
  policy_arn = aws_iam_policy.monitoring_hub.arn
}

resource "aws_iam_instance_profile" "monitoring_hub" {
  name = "${var.project_name}-monitoring-profile"
  role = aws_iam_role.monitoring_hub.name
}

# =============================================================================
# IAM Instance Profile — Web Server
# =============================================================================
resource "aws_iam_role" "web_server" {
  name = "${var.project_name}-web-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-web-role"
    }
  )
}

resource "aws_iam_policy" "web_server" {
  name        = "${var.project_name}-web-policy"
  description = "Least-privilege policy for the web server"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "CloudWatchWrite"
        Effect = "Allow"
        Action = [
          "cloudwatch:PutMetricData",
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "web_server" {
  role       = aws_iam_role.web_server.name
  policy_arn = aws_iam_policy.web_server.arn
}

resource "aws_iam_instance_profile" "web_server" {
  name = "${var.project_name}-web-profile"
  role = aws_iam_role.web_server.name
}

# =============================================================================
# Security Groups
# =============================================================================

# --- Monitoring Hub SG ---
resource "aws_security_group" "monitoring_hub" {
  name        = "${var.project_name}-monitoring-sg"
  description = "Security group for the Prometheus/Grafana monitoring hub"
  vpc_id      = var.vpc_id

  # SSH from bastion only
  ingress {
    description     = "SSH from bastion"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.bastion.id]
  }

  # Grafana HTTP
  ingress {
    description = "Grafana web UI"
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = var.allowed_grafana_cidrs
  }

  # Prometheus HTTP
  ingress {
    description = "Prometheus web UI"
    from_port   = 9090
    to_port     = 9090
    protocol    = "tcp"
    cidr_blocks = var.allowed_grafana_cidrs
  }

  # Alertmanager HTTP
  ingress {
    description = "Alertmanager web UI"
    from_port   = 9093
    to_port     = 9093
    protocol    = "tcp"
    cidr_blocks = var.allowed_grafana_cidrs
  }

  # Node Exporter (scraped by Prometheus locally)
  ingress {
    description = "Node Exporter metrics"
    from_port   = 9100
    to_port     = 9100
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  # CloudWatch Exporter (scraped by Prometheus locally)
  ingress {
    description = "CloudWatch Exporter metrics"
    from_port   = 9106
    to_port     = 9106
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  # iPerf3 testing
  ingress {
    description = "iPerf3 test port"
    from_port   = 5201
    to_port     = 5201
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-monitoring-sg"
    }
  )
}

# --- Web Server SG ---
resource "aws_security_group" "web_server" {
  name        = "${var.project_name}-web-sg"
  description = "Security group for the web application server"
  vpc_id      = var.vpc_id

  # SSH from bastion only
  ingress {
    description     = "SSH from bastion"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.bastion.id]
  }

  # HTTP from monitoring hub (for health checks)
  ingress {
    description     = "HTTP from monitoring hub"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.monitoring_hub.id]
  }

  # Node Exporter (scraped by monitoring hub)
  ingress {
    description     = "Node Exporter from monitoring hub"
    from_port       = 9100
    to_port         = 9100
    protocol        = "tcp"
    security_groups = [aws_security_group.monitoring_hub.id]
  }

  # iPerf3 (from monitoring hub for testing)
  ingress {
    description     = "iPerf3 from monitoring hub"
    from_port       = 5201
    to_port         = 5201
    protocol        = "tcp"
    security_groups = [aws_security_group.monitoring_hub.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-web-sg"
    }
  )
}

# --- Bastion SG ---
resource "aws_security_group" "bastion" {
  name        = "${var.project_name}-bastion-sg"
  description = "Security group for the bastion/jump host"
  vpc_id      = var.vpc_id

  ingress {
    description = "SSH from allowed IPs"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = var.allowed_ssh_cidrs
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-bastion-sg"
    }
  )
}

# --- RDS SG ---
resource "aws_security_group" "rds" {
  name        = "${var.project_name}-rds-sg"
  description = "Security group for the RDS database"
  vpc_id      = var.vpc_id

  ingress {
    description     = "MySQL from web server"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.web_server.id]
  }

  ingress {
    description     = "MySQL from monitoring hub (health checks)"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.monitoring_hub.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-rds-sg"
    }
  )
}

# =============================================================================
# AWS GuardDuty
# =============================================================================
resource "aws_guardduty_detector" "main" {
  enable = var.enable_guardduty

  finding_publishing_frequency = "FIFTEEN_MINUTES"

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-guardduty"
    }
  )
}

# =============================================================================
# SNS Topic for Alerting
# =============================================================================
resource "aws_sns_topic" "alerts" {
  name = "${var.project_name}-alerts"

  kms_master_key_id = aws_kms_key.main.arn

  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-sns-topic"
    }
  )
}

data "aws_caller_identity" "current" {}