# AWS Cloud Sentinel — Deployment Guide

## Document Information

| Field | Value |
|-------|-------|
| **Document Version** | 2.0 |
| **Last Updated** | 2026-05-13 |
| **Status** | Production |
| **Audience** | DevOps Engineers, SREs, Cloud Administrators |
| **Difficulty** | Beginner to Advanced |
| **Estimated Time** | 45–60 minutes (first deployment) |
| **Related Docs** | [Architecture](architecture.md) · [Operational Runbook](operational-runbook.md) · [Methodology](methodology.md) · [Feature Plan](feature-plan.md) |

---

## Table of Contents

1. [Prerequisites](#prerequisites)
   - [1.1 Local Machine Requirements](#11-local-machine-requirements)
   - [1.2 AWS Account Requirements](#12-aws-account-requirements)
   - [1.3 Quick Prerequisite Check](#13-quick-prerequisite-check)
   - [1.4 Environment Variable Setup](#14-environment-variable-setup)
2. [Configuration File Walkthrough](#configuration-file-walkthrough)
   - [2.1 terraform.tfvars — Infrastructure Variables](#21-terraformtfvars--infrastructure-variables)
   - [2.2 prometheus.yml — Scrape Configuration](#22-prometheusyml--scrape-configuration)
   - [2.3 alert.rules.yml — Alert Definitions](#23-alertrulesyml--alert-definitions)
   - [2.4 alertmanager.yml — Notification Routing](#24-alertmanageryml--notification-routing)
   - [2.5 cloudwatch-exporter.yml — AWS Metrics](#25-cloudwatch-exporteryml--aws-metrics)
3. [Stage 1: Infrastructure Provisioning](#stage-1-infrastructure-provisioning)
   - [3.1 Clone Repository & Generate SSH Key](#31-clone-repository--generate-ssh-key)
   - [3.2 Create and Populate terraform.tfvars](#32-create-and-populate-terraformtfvars)
   - [3.3 Initialize Terraform](#33-initialize-terraform)
   - [3.4 Review Execution Plan](#34-review-execution-plan)
   - [3.5 Apply Infrastructure](#35-apply-infrastructure)
   - [3.6 Capture Terraform Outputs](#36-capture-terraform-outputs)
4. [Stage 2: Prometheus & Exporters Configuration](#stage-2-prometheus--exporters-configuration)
   - [4.1 Verify Bootstrap Completion](#41-verify-bootstrap-completion)
   - [4.2 Deploy Prometheus Configuration](#42-deploy-prometheus-configuration)
   - [4.3 Deploy Alert Rules & Recording Rules](#43-deploy-alert-rules--recording-rules)
   - [4.4 Deploy CloudWatch Exporter Configuration](#44-deploy-cloudwatch-exporter-configuration)
   - [4.5 Verify All Prometheus Targets](#45-verify-all-prometheus-targets)
5. [Stage 3: Grafana Dashboards Deployment](#stage-3-grafana-dashboards-deployment)
   - [5.1 Deploy Dashboard JSON Files](#51-deploy-dashboard-json-files)
   - [5.2 Verify Grafana Provisioning](#52-verify-grafana-provisioning)
   - [5.3 Initial Grafana Login & Password Change](#53-initial-grafana-login--password-change)
6. [Stage 4: Alerting Pipeline Setup](#stage-4-alerting-pipeline-setup)
   - [6.1 Deploy Alertmanager Configuration](#61-deploy-alertmanager-configuration)
   - [6.2 Verify SES Email Delivery](#62-verify-ses-email-delivery)
   - [6.3 Trigger a Test Alert](#63-trigger-a-test-alert)
7. [Stage 5: Post-Deployment Validation](#stage-5-post-deployment-validation)
   - [7.1 Automated Health Check Script](#71-automated-health-check-script)
   - [7.2 Manual Verification Checklist](#72-manual-verification-checklist)
   - [7.3 Network Throughput Test (iPerf3)](#73-network-throughput-test-iperf3)
   - [7.4 CPU Stress Test (Alert Validation)](#74-cpu-stress-test-alert-validation)
   - [7.5 RDS Connectivity Test](#75-rds-connectivity-test)
8. [Troubleshooting](#troubleshooting)
   - [8.1 Terraform Errors](#81-terraform-errors)
   - [8.2 EC2 Bootstrap Failures](#82-ec2-bootstrap-failures)
   - [8.3 Prometheus Target Issues](#83-prometheus-target-issues)
   - [8.4 Grafana Dashboard Issues](#84-grafana-dashboard-issues)
   - [8.5 Alerting Issues](#85-alerting-issues)
   - [8.6 SSH Connectivity Issues](#86-ssh-connectivity-issues)
   - [8.7 RDS Connectivity Issues](#87-rds-connectivity-issues)
9. [Rollback & Recovery](#rollback--recovery)
   - [9.1 Full Teardown](#91-full-teardown)
   - [9.2 Partial Rollback](#92-partial-rollback)
   - [9.3 State Recovery](#93-state-recovery)
10. [Post-Deployment Validation Checklist](#post-deployment-validation-checklist)

---

## Prerequisites

### 1.1 Local Machine Requirements

| Software | Minimum Version | Why Needed | Install Command / Guide |
|----------|----------------|------------|------------------------|
| **Terraform** | ≥ 1.5.0 | Infrastructure provisioning (VPC, EC2, RDS, IAM) | [hashicorp.com/terraform/downloads](https://developer.hashicorp.com/terraform/downloads) |
| **AWS CLI** | ≥ 2.0 | AWS API interaction, credential management | [docs.aws.amazon.com/cli](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) |
| **Git** | ≥ 2.30 | Clone the repository | [git-scm.com/downloads](https://git-scm.com/downloads) |
| **jq** | ≥ 1.6 | Parse JSON outputs from Terraform and AWS CLI | [stedolan.github.io/jq](https://stedolan.github.io/jq/) |
| **OpenSSH** | ≥ 8.0 | SSH access to EC2 instances | Pre-installed on macOS/Linux; [Windows OpenSSH](https://docs.microsoft.com/en-us/windows-server/administration/openssh/openssh_install_firstuse) |
| **curl** | ≥ 7.0 | HTTP requests for health checks | Pre-installed on macOS/Linux |
| **Python 3** | ≥ 3.9 | AIOps inference engine (optional, Horizon 1+) | [python.org/downloads](https://www.python.org/downloads/) |

> **Note on kubectl:** This project does **not** use Kubernetes in v1.0. The [`feature-plan.md`](feature-plan.md) includes Kubernetes monitoring (F-15) as a Horizon 3 feature. If you are deploying the optional EKS module, install `kubectl ≥ 1.28` from [kubernetes.io/docs/tasks/tools](https://kubernetes.io/docs/tasks/tools/).

### 1.2 AWS Account Requirements

#### Required IAM Permissions

Your AWS principal (user or role) must have permissions to create and manage these services:

| Service | Resources Created | Purpose |
|---------|-------------------|---------|
| **EC2** | 3 instances, 1 key pair, security groups | Compute (monitoring hub, web server, bastion) |
| **VPC** | VPC, 2 subnets, IGW, NAT Gateway, EIP, route tables | Networking |
| **RDS** | 1 MySQL 8.0 instance, parameter group, subnet group | Database |
| **S3** | 1 bucket (Flow Logs) | VPC Flow Log storage |
| **IAM** | 2 roles, 4 instance profiles, 4 policies | Least-privilege access |
| **KMS** | 1 symmetric key | Encryption (RDS, S3, SNS) |
| **SNS** | 1 topic | Alert notifications |
| **SES** | Email identity verification | Alert email delivery |
| **GuardDuty** | 1 detector | Threat detection |
| **CloudWatch** | Log groups (via Flow Logs) | Log aggregation |

**Minimum IAM policy:** Attach the AWS-managed `AdministratorAccess` policy for initial deployment, then scope down using the IAM roles created by the security module. For production, create a custom policy with the exact permissions listed above.

#### SES Email Verification (Required for Alerting)

Alerting via email requires verified identities in Amazon SES:

```bash
# Verify sender email
aws ses verify-email-identity --email-address alerts@yourdomain.com

# Verify recipient email
aws ses verify-email-identity --email-address admin@yourdomain.com

# Check verification status
aws ses get-identity-verification-attributes \
  --identities alerts@yourdomain.com admin@yourdomain.com
```

**Expected output:**
```json
{
    "VerificationAttributes": {
        "alerts@yourdomain.com": {"VerificationStatus": "Success"},
        "admin@yourdomain.com": {"VerificationStatus": "Success"}
    }
}
```

> **SES Sandbox Mode:** New AWS accounts are in the SES sandbox. You must verify **both** sender and recipient emails. To move out of the sandbox (production access), open a support case via the AWS SES Console → **Sending Statistics** → **Request Production Access**.

### 1.3 Quick Prerequisite Check

Run this one-liner to verify all prerequisites at once:

```bash
echo "=== Checking Prerequisites ===" && \
echo -n "Terraform:   " && terraform version 2>/dev/null | head -1 || echo "❌ NOT INSTALLED" && \
echo -n "AWS CLI:     " && aws --version 2>/dev/null || echo "❌ NOT INSTALLED" && \
echo -n "Git:         " && git --version 2>/dev/null || echo "❌ NOT INSTALLED" && \
echo -n "jq:          " && jq --version 2>/dev/null || echo "❌ NOT INSTALLED" && \
echo -n "SSH:         " && ssh -V 2>&1 | head -1 || echo "❌ NOT INSTALLED" && \
echo -n "curl:        " && curl --version 2>/dev/null | head -1 || echo "❌ NOT INSTALLED" && \
echo -n "Python:      " && python3 --version 2>/dev/null || echo "❌ NOT INSTALLED" && \
echo "" && \
echo "=== AWS Configuration ===" && \
aws sts get-caller-identity 2>/dev/null && echo "✅ AWS credentials valid" || echo "❌ AWS CLI not configured — run 'aws configure'" && \
echo "" && \
echo "=== Prerequisite Check Complete ==="
```

**Expected output (all passing):**
```
=== Checking Prerequisites ===
Terraform:   Terraform v1.7.4 on linux_amd64
AWS CLI:     aws-cli/2.15.30 Python/3.11.8 Linux/6.5.0 exe/x86_64
Git:         git version 2.43.0
jq:          jq-1.7.1
SSH:         OpenSSH_9.6p1, OpenSSL 3.2.1
curl:        curl 8.5.0 (x86_64-pc-linux-gnu)
Python:      Python 3.12.2

=== AWS Configuration ===
{
    "UserId": "AIDA...",
    "Account": "123456789012",
    "Arn": "arn:aws:iam::123456789012:user/admin"
}
✅ AWS credentials valid

=== Prerequisite Check Complete ===
```

### 1.4 Environment Variable Setup

Set these environment variables to simplify the deployment commands throughout this guide:

```bash
# Core paths
export CS_HOME="$HOME/aws-cloud-sentinel"
export CS_KEY="$HOME/.ssh/aws-cloud-sentinel"

# AWS configuration
export AWS_REGION="us-east-1"
export AWS_PROFILE="default"          # Change if using a named profile

# Project identifiers
export CS_PROJECT="aws-cloud-sentinel"
export CS_ENV="demo"

# Alerting (must match SES verified emails)
export CS_SENDER="alerts@yourdomain.com"
export CS_ALERT_EMAIL="admin@yourdomain.com"

# Database (choose a strong password)
export CS_DB_PASSWORD="YourStr0ng!Passw0rd2024"

# Your public IP for security group restrictions (find it with: curl ifconfig.me)
export CS_MY_IP="$(curl -s ifconfig.me)/32"

echo "✅ Environment variables set. Your IP: $CS_MY_IP"
```

> **Security Note:** Never commit these environment variables to version control. Add `export CS_*` lines to your `~/.bashrc` or `~/.zshrc` for persistence, or use a `.env` file excluded by `.gitignore`.

---

## Configuration File Walkthrough

Before deploying, understand what each configuration file controls. This section explains every key file you'll interact with.

### 2.1 terraform.tfvars — Infrastructure Variables

**File:** [`terraform/terraform.tfvars`](../terraform/terraform.tfvars.example)
**Purpose:** Controls all AWS resource sizing, networking, security, and alerting parameters.

```hcl
# =============================================================================
# SECTION 1: General Settings
# =============================================================================
project_name      = "aws-cloud-sentinel"   # Prefix for all resource names
aws_region        = "us-east-1"            # AWS region (us-east-1, eu-west-1, etc.)
availability_zone = "us-east-1a"           # Single AZ for v1.0 (Multi-AZ in Horizon 2)

# =============================================================================
# SECTION 2: SSH Key (REQUIRED)
# =============================================================================
# Generate: ssh-keygen -t rsa -b 4096 -f ~/.ssh/aws-cloud-sentinel
# Then paste the contents of the .pub file:
ssh_public_key = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQ..."

# =============================================================================
# SECTION 3: Networking
# =============================================================================
vpc_cidr            = "10.0.0.0/16"        # VPC address space
public_subnet_cidr  = "10.0.1.0/24"        # Bastion + Monitoring Hub
private_subnet_cidr = "10.0.2.0/24"        # Web Server + RDS

# =============================================================================
# SECTION 4: Compute Sizing
# =============================================================================
monitoring_instance_type = "t3.medium"      # Prometheus + Grafana + Alertmanager
web_instance_type        = "t3.micro"       # Nginx + Node Exporter
bastion_instance_type    = "t3.micro"       # SSH jump box only

# =============================================================================
# SECTION 5: Database (REQUIRED)
# =============================================================================
db_engine         = "mysql"                # Database engine
db_engine_version = "8.0.35"               # MySQL version
db_instance_class = "db.t3.micro"           # Instance size
db_name           = "cloudsentinel"         # Initial database name
db_username       = "admin"                 # Master username
db_password       = "YourStr0ng!Passw0rd"  # Master password (REQUIRED, sensitive)

# =============================================================================
# SECTION 6: Security (CRITICAL — restrict in production!)
# =============================================================================
allowed_ssh_cidrs     = ["203.0.113.5/32"]  # Restrict to YOUR IP
allowed_grafana_cidrs = ["203.0.113.5/32"]  # Restrict to YOUR IP
enable_guardduty      = true                 # Enable threat detection

# =============================================================================
# SECTION 7: Alerting (REQUIRED for email alerts)
# =============================================================================
ses_sender_email = "alerts@yourdomain.com"  # Must be SES-verified
alert_email      = "admin@yourdomain.com"   # Must be SES-verified
```

**Critical fields you MUST change:**
| Field | Why | Consequence of Default |
|-------|-----|----------------------|
| `ssh_public_key` | Authentication to all EC2 instances | Cannot SSH without it |
| `db_password` | RDS master password | Deployment fails if weak/empty |
| `allowed_ssh_cidrs` | Restrict SSH access | `0.0.0.0/0` exposes SSH to the internet |
| `allowed_grafana_cidrs` | Restrict Grafana access | `0.0.0.0/0` exposes dashboards publicly |
| `ses_sender_email` | Alert sender identity | Alerts silently fail |
| `alert_email` | Alert recipient | Alerts silently fail |

### 2.2 prometheus.yml — Scrape Configuration

**File:** [`prometheus/prometheus.yml`](../prometheus/prometheus.yml)
**Purpose:** Defines what Prometheus scrapes, how often, and where to send alerts.

```yaml
global:
  scrape_interval: 15s        # How often to collect metrics
  evaluation_interval: 15s    # How often to evaluate alert rules
  external_labels:
    environment: "aws-cloud-sentinel"
    region: "us-east-1"

alerting:
  alertmanagers:
    - static_configs:
        - targets: ['localhost:9093']   # Alertmanager address

rule_files:
  - /etc/prometheus/alert.rules.yml     # Alert definitions
  - /etc/prometheus/recording.rules.yml # Pre-computed metrics

scrape_configs:
  - job_name: 'prometheus'              # Self-monitoring
    static_configs:
      - targets: ['localhost:9090']

  - job_name: 'node_exporter_monitoring' # Monitoring hub host metrics
    static_configs:
      - targets: ['localhost:9100']

  - job_name: 'node_exporter_web'       # Web server host metrics
    static_configs:
      - targets: ['WEB_SERVER_PLACEHOLDER:9100']  # ← Replaced at deploy time

  - job_name: 'cloudwatch_exporter'     # AWS service metrics
    scrape_interval: 60s                # Longer interval (CloudWatch API rate limits)
    static_configs:
      - targets: ['localhost:9106']

  - job_name: 'blackbox_http'           # HTTP health probe
    scrape_interval: 30s
    params:
      module: ['http_2xx']
    static_configs:
      - targets: ['http://WEB_SERVER_PLACEHOLDER:80']

  - job_name: 'blackbox_tcp'            # TCP connectivity probe
    scrape_interval: 30s
    params:
      module: ['tcp_connect']
    static_configs:
      - targets: ['RDS_ENDPOINT_PLACEHOLDER:3306']
```

**Placeholders to replace during deployment:**
| Placeholder | Replaced With | When |
|-------------|---------------|------|
| `WEB_SERVER_PLACEHOLDER` | Web server private IP (e.g., `10.0.2.10`) | Stage 2 |
| `RDS_ENDPOINT_PLACEHOLDER` | RDS endpoint hostname | Stage 2 |

### 2.3 alert.rules.yml — Alert Definitions

**File:** [`prometheus/alert.rules.yml`](../prometheus/alert.rules.yml)
**Purpose:** 20 alert rules across 5 groups. Each rule defines a condition, severity, and runbook reference.

**Alert Groups Summary:**

| Group | Rule Count | Example Rule | Severity |
|-------|-----------|-------------|----------|
| `host_alerts` | 7 | `HighCPUUsage` — CPU > 80% for 5 min | warning → critical |
| `network_alerts` | 3 | `NetworkReceiveErrors` — errors > 0 | warning |
| `service_alerts` | 5 | `InstanceDown` — target unreachable for 5 min | critical |
| `rds_alerts` | 6 | `RDSHighCPU` — RDS CPU > 80% for 5 min | warning → critical |
| `prometheus_alerts` | 3 | `AlertmanagerDown` — Alertmanager unreachable | critical |

**Example alert rule structure:**
```yaml
- alert: HighCPUUsage
  expr: 100 - (avg by(instance)(rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100) > 80
  for: 5m
  labels:
    severity: warning
    category: resource
  annotations:
    summary: "High CPU usage on {{ $labels.instance }}"
    description: "CPU usage is {{ $value | humanize }}% for 5 minutes"
    runbook_url: "https://github.com/your-org/aws-cloud-sentinel/blob/main/docs/operational-runbook.md#highcpuusage"
```

> **Cross-reference:** Full alert response procedures are documented in the [Operational Runbook](operational-runbook.md).

### 2.4 alertmanager.yml — Notification Routing

**File:** [`prometheus/alertmanager.yml`](../prometheus/alertmanager.yml)
**Purpose:** Routes alerts to email (SES) and SNS, groups related alerts, and prevents alert storms via inhibition rules.

```yaml
global:
  smtp_smarthost: 'email-smtp.us-east-1.amazonaws.com:587'
  smtp_from: 'alerts@yourdomain.com'
  smtp_require_tls: true

route:
  receiver: 'email-alerts'
  group_by: ['alertname', 'severity']
  group_wait: 30s           # Wait to collect related alerts
  group_interval: 5m        # Interval between group notifications
  repeat_interval: 4h       # Don't spam — repeat only every 4h

  routes:
    - match:
        severity: critical
      receiver: 'email-alerts'
      repeat_interval: 1h   # Critical alerts repeat more often

inhibit_rules:
  - source_match:
      alertname: 'InstanceDown'
    target_match_re:
      alertname: '.+'       # InstanceDown suppresses ALL other alerts for that instance
    equal: ['instance']
```

### 2.5 cloudwatch-exporter.yml — AWS Metrics

**File:** [`exporters/cloudwatch-exporter.yml`](../exporters/cloudwatch-exporter.yml)
**Purpose:** Pulls RDS and EC2 metrics from AWS CloudWatch into Prometheus.

**Metrics collected:**

| AWS Namespace | Metrics | Interval |
|---------------|---------|----------|
| `AWS/RDS` | CPUUtilization, DatabaseConnections, FreeStorageSpace, FreeableMemory, ReadLatency, WriteLatency, ReadIOPS, WriteIOPS, CPUCreditBalance, DiskQueueDepth | 60s |
| `AWS/EC2` | CPUUtilization, StatusCheckFailed, NetworkIn, NetworkOut, CPUCreditBalance | 60s |

> **Note:** CloudWatch metrics have a 5–15 minute delay. Don't expect real-time RDS metrics — this is an AWS limitation, not a Cloud Sentinel issue.

---

## Stage 1: Infrastructure Provisioning

**Goal:** Create all AWS resources — VPC, subnets, EC2 instances, RDS database, IAM roles, security groups, GuardDuty detector.

**Estimated time:** 10–15 minutes

### 3.1 Clone Repository & Generate SSH Key

```bash
# Clone the repository
git clone https://github.com/your-org/aws-cloud-sentinel.git
cd aws-cloud-sentinel

# Generate a dedicated SSH key pair (4096-bit RSA)
ssh-keygen -t rsa -b 4096 -f ~/.ssh/aws-cloud-sentinel -N "" -C "aws-cloud-sentinel"

# Verify the key was created
ls -la ~/.ssh/aws-cloud-sentinel*
# Expected: aws-cloud-sentinel (private key) and aws-cloud-sentinel.pub (public key)

# Display the public key (you'll paste this into terraform.tfvars)
cat ~/.ssh/aws-cloud-sentinel.pub
```

### 3.2 Create and Populate terraform.tfvars

```bash
# Copy the example file
cp terraform/terraform.tfvars.example terraform/terraform.tfvars

# Set restrictive permissions (contains secrets)
chmod 600 terraform/terraform.tfvars
```

Now edit [`terraform/terraform.tfvars`](../terraform/terraform.tfvars) with your values. Use the environment variables set in [Section 1.4](#14-environment-variable-setup):

```bash
# Quick population using environment variables (Linux/macOS)
cat > terraform/terraform.tfvars << EOF
project_name      = "${CS_PROJECT}"
aws_region        = "${AWS_REGION}"
availability_zone = "${AWS_REGION}a"

ssh_public_key = "$(cat ~/.ssh/aws-cloud-sentinel.pub)"

vpc_cidr            = "10.0.0.0/16"
public_subnet_cidr  = "10.0.1.0/24"
private_subnet_cidr = "10.0.2.0/24"

monitoring_instance_type = "t3.medium"
web_instance_type        = "t3.micro"
bastion_instance_type    = "t3.micro"

db_engine         = "mysql"
db_engine_version = "8.0.35"
db_instance_class = "db.t3.micro"
db_name           = "cloudsentinel"
db_username       = "admin"
db_password       = "${CS_DB_PASSWORD}"

allowed_ssh_cidrs     = ["${CS_MY_IP}"]
allowed_grafana_cidrs = ["${CS_MY_IP}"]
enable_guardduty      = true

ses_sender_email = "${CS_SENDER}"
alert_email      = "${CS_ALERT_EMAIL}"
EOF

echo "✅ terraform.tfvars created"
```

> **Windows users:** Use Notepad or VS Code to edit `terraform.tfvars` manually. Paste your SSH public key and set the required values.

### 3.3 Initialize Terraform

```bash
cd terraform

# Initialize Terraform — downloads providers and modules
terraform init
```

**Expected output:**
```
Initializing the backend...
Initializing provider plugins...
- Finding hashicorp/aws versions matching "~> 5.0"...
- Installing hashicorp/aws v5.42.0...
- Installed hashicorp/aws v5.42.0 (signed by HashiCorp)

Initializing modules...
- ec2 in modules/ec2
- rds in modules/rds
- security in modules/security
- vpc in modules/vpc

Terraform has been successfully initialized!

You may now begin working with Terraform. Try running "terraform plan" to see
any changes that are required for your infrastructure.
```

**Troubleshooting `terraform init` failures:**
| Error | Cause | Solution |
|-------|-------|----------|
| `Failed to query available provider packages` | No internet / firewall | Check network; configure proxy with `HTTPS_PROXY` |
| `Error: Invalid provider version` | Old Terraform version | Upgrade to ≥ 1.5.0 |
| `Permission denied` | Cannot write `.terraform/` | Check directory permissions |

### 3.4 Review Execution Plan

```bash
# Generate and review the execution plan
terraform plan -out=tfplan

# Save a human-readable plan for review
terraform show -no-color tfplan > plan-review.txt
```

**What to look for in the plan:**

```
Plan: 25 to add, 0 to change, 0 to destroy.
```

**Key resources being created:**

| Resource | Count | Module | Estimated Create Time |
|----------|-------|--------|----------------------|
| `aws_vpc` | 1 | vpc | < 5 seconds |
| `aws_subnet` | 2 | vpc | < 5 seconds |
| `aws_internet_gateway` | 1 | vpc | < 5 seconds |
| `aws_nat_gateway` | 1 | vpc | 1–2 minutes |
| `aws_eip` | 1 | vpc | < 5 seconds |
| `aws_route_table` | 2 | vpc | < 5 seconds |
| `aws_s3_bucket` | 1 | vpc | < 5 seconds |
| `aws_kms_key` | 1 | security | < 10 seconds |
| `aws_iam_role` | 2 | security | < 10 seconds |
| `aws_security_group` | 4 | security | < 10 seconds |
| `aws_guardduty_detector` | 1 | security | < 5 seconds |
| `aws_sns_topic` | 1 | security | < 5 seconds |
| `aws_key_pair` | 1 | ec2 | < 5 seconds |
| `aws_instance` | 3 | ec2 | 2–4 minutes |
| `aws_db_instance` | 1 | rds | 5–8 minutes |

**Total: ~25 resources**

> **Cross-reference:** For a detailed explanation of each resource and how they interconnect, see the [Architecture document](architecture.md).

### 3.5 Apply Infrastructure

```bash
# Apply the saved plan (recommended — avoids re-planning)
terraform apply tfplan

# Or apply interactively (re-plans before applying)
terraform apply
```

**What happens during apply:**

1. **T+0–30s:** VPC, subnets, IGW, route tables created
2. **T+30s–2min:** NAT Gateway provisions (takes longest of networking resources)
3. **T+2–3min:** IAM roles, security groups, KMS key, SNS topic, GuardDuty created
4. **T+3–5min:** EC2 instances launch; user-data bootstrap scripts begin executing
5. **T+5–12min:** RDS instance provisions (longest single resource)
6. **T+12–15min:** All resources ready; Terraform outputs displayed

**Expected final output:**
```
Apply complete! Resources: 25 added, 0 changed, 0 destroyed.

Outputs:

bastion_public_ip = "54.123.45.68"
db_endpoint = "aws-cloud-sentinel-db.xxxxx.us-east-1.rds.amazonaws.com:3306"
db_name = "cloudsentinel"
flow_log_bucket_name = "aws-cloud-sentinel-flow-logs-xxxxx"
grafana_url = "http://54.123.45.67:3000"
guardduty_detector_id = "xxxxx"
key_pair_name = "aws-cloud-sentinel-key"
kms_key_arn = "arn:aws:kms:us-east-1:123456789012:key/xxxxx"
monitoring_hub_private_ip = "10.0.1.10"
monitoring_hub_public_ip = "54.123.45.67"
private_subnet_id = "subnet-xxxxx"
prometheus_url = "http://54.123.45.67:9090"
public_subnet_id = "subnet-xxxxx"
sns_topic_arn = "arn:aws:sns:us-east-1:123456789012:aws-cloud-sentinel-alerts"
ssh_bastion_command = "ssh -i ~/.ssh/aws-cloud-sentinel ec2-user@54.123.45.68"
ssh_web_server_command = "ssh -i ~/.ssh/aws-cloud-sentinel -J ec2-user@54.123.45.68 ec2-user@10.0.2.10"
vpc_id = "vpc-xxxxx"
web_server_private_ip = "10.0.2.10"
```

### 3.6 Capture Terraform Outputs

Save outputs to files for use in subsequent stages:

```bash
# Save all outputs as JSON
terraform output -json > outputs.json

# Extract key values as shell variables
export CS_GRAFANA_URL="$(terraform output -raw grafana_url)"
export CS_PROMETHEUS_URL="$(terraform output -raw prometheus_url)"
export CS_BASTION_IP="$(terraform output -raw bastion_public_ip)"
export CS_MONITORING_IP="$(terraform output -raw monitoring_hub_public_ip)"
export CS_MONITORING_PRIV="$(terraform output -raw monitoring_hub_private_ip)"
export CS_WEB_PRIV="$(terraform output -raw web_server_private_ip)"
export CS_DB_ENDPOINT="$(terraform output -raw db_endpoint)"
export CS_DB_HOST="$(echo $CS_DB_ENDPOINT | cut -d: -f1)"

echo "=== Captured Outputs ==="
echo "Grafana:     $CS_GRAFANA_URL"
echo "Prometheus:  $CS_PROMETHEUS_URL"
echo "Bastion:     $CS_BASTION_IP"
echo "Web Server:  $CS_WEB_PRIV"
echo "RDS:         $CS_DB_ENDPOINT"
```

---

## Stage 2: Prometheus & Exporters Configuration

**Goal:** Deploy the full Prometheus configuration with correct target IPs, alert rules, recording rules, and CloudWatch Exporter config.

**Estimated time:** 5–10 minutes

### 4.1 Verify Bootstrap Completion

The EC2 user-data script runs on first boot. Verify it completed successfully before proceeding:

```bash
# SSH to the monitoring hub via bastion
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_MONITORING_PRIV} \
    "sudo tail -30 /var/log/user-data.log"
```

**Expected output (last lines):**
```
Monitoring Hub bootstrap complete.
Grafana: http://54.123.45.67:3000
Prometheus: http://54.123.45.67:9090
============================================
Bootstrap finished for role: monitoring-hub
============================================
```

**Check service status:**
```bash
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_MONITORING_PRIV} \
    "sudo systemctl is-active prometheus alertmanager grafana-server node_exporter cloudwatch_exporter"
```

**Expected:** All five services should return `active`.

### 4.2 Deploy Prometheus Configuration

Replace the placeholder values and upload the full Prometheus configuration:

```bash
# Create a temporary copy with placeholders replaced
cp prometheus/prometheus.yml prometheus/prometheus.deploy.yml

# Replace placeholders with actual values
sed -i "s/WEB_SERVER_PLACEHOLDER/${CS_WEB_PRIV}/g" prometheus/prometheus.deploy.yml
sed -i "s/RDS_ENDPOINT_PLACEHOLDER/${CS_DB_HOST}/g" prometheus/prometheus.deploy.yml

# Verify replacements
echo "=== Placeholder Check ==="
grep -n "PLACEHOLDER" prometheus/prometheus.deploy.yml && echo "❌ Placeholders remain!" || echo "✅ All placeholders replaced"

# Show the replaced lines for verification
echo ""
echo "Web server target:"
grep "WEB_SERVER_PLACEHOLDER\|${CS_WEB_PRIV}" prometheus/prometheus.deploy.yml | head -3
echo ""
echo "RDS target:"
grep "RDS_ENDPOINT_PLACEHOLDER\|${CS_DB_HOST}" prometheus/prometheus.deploy.yml | head -3
```

**Upload to monitoring hub:**
```bash
# SCP the config via bastion proxy jump
scp -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -o ProxyJump=ec2-user@${CS_BASTION_IP} \
    prometheus/prometheus.deploy.yml \
    ec2-user@${CS_MONITORING_PRIV}:/tmp/prometheus.yml

# Move to final location and set permissions
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_MONITORING_PRIV} \
    "sudo mv /tmp/prometheus.yml /etc/prometheus/prometheus.yml && \
     sudo chown root:root /etc/prometheus/prometheus.yml && \
     sudo chmod 644 /etc/prometheus/prometheus.yml"

# Reload Prometheus to pick up the new config
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_MONITORING_PRIV} \
    "sudo systemctl reload prometheus"

echo "✅ Prometheus configuration deployed and reloaded"
```

### 4.3 Deploy Alert Rules & Recording Rules

```bash
# Upload alert rules
scp -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -o ProxyJump=ec2-user@${CS_BASTION_IP} \
    prometheus/alert.rules.yml \
    ec2-user@${CS_MONITORING_PRIV}:/tmp/alert.rules.yml

# Upload recording rules
scp -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -o ProxyJump=ec2-user@${CS_BASTION_IP} \
    prometheus/recording.rules.yml \
    ec2-user@${CS_MONITORING_PRIV}:/tmp/recording.rules.yml

# Move both files to final location
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_MONITORING_PRIV} \
    "sudo mv /tmp/alert.rules.yml /etc/prometheus/alert.rules.yml && \
     sudo mv /tmp/recording.rules.yml /etc/prometheus/recording.rules.yml && \
     sudo chown root:root /etc/prometheus/alert.rules.yml /etc/prometheus/recording.rules.yml && \
     sudo chmod 644 /etc/prometheus/alert.rules.yml /etc/prometheus/recording.rules.yml && \
     sudo systemctl reload prometheus"

echo "✅ Alert rules and recording rules deployed"
```

### 4.4 Deploy CloudWatch Exporter Configuration

```bash
# Upload CloudWatch Exporter config
scp -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -o ProxyJump=ec2-user@${CS_BASTION_IP} \
    exporters/cloudwatch-exporter.yml \
    ec2-user@${CS_MONITORING_PRIV}:/tmp/cloudwatch-exporter.yml

# Move to final location and restart
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_MONITORING_PRIV} \
    "sudo mv /tmp/cloudwatch-exporter.yml /etc/cloudwatch_exporter/config.yml && \
     sudo chown root:root /etc/cloudwatch_exporter/config.yml && \
     sudo chmod 644 /etc/cloudwatch_exporter/config.yml && \
     sudo systemctl restart cloudwatch_exporter"

echo "✅ CloudWatch Exporter configuration deployed"
```

### 4.5 Verify All Prometheus Targets

```bash
# Query Prometheus API for target status
curl -s "${CS_PROMETHEUS_URL}/api/v1/targets" | jq '.data.activeTargets[] | {job: .labels.job, instance: .labels.instance, health: .health, lastError: .lastError}'
```

**Expected output (all targets UP):**
```json
{"job":"prometheus","instance":"localhost:9090","health":"up","lastError":""}
{"job":"node_exporter_monitoring","instance":"localhost:9100","health":"up","lastError":""}
{"job":"node_exporter_web","instance":"10.0.2.10:9100","health":"up","lastError":""}
{"job":"cloudwatch_exporter","instance":"localhost:9106","health":"up","lastError":""}
{"job":"blackbox_http","instance":"http://10.0.2.10:80","health":"up","lastError":""}
{"job":"blackbox_tcp","instance":"aws-cloud-sentinel-db.xxxxx.us-east-1.rds.amazonaws.com:3306","health":"up","lastError":""}
```

**Quick health check one-liner:**
```bash
# Count UP vs DOWN targets
curl -s "${CS_PROMETHEUS_URL}/api/v1/targets" | jq '[.data.activeTargets[] | .health] | group_by(.) | map({status: .[0], count: length})'
```

**Expected:**
```json
[{"status":"up","count":6}]
```

> **If any target shows `"health":"down"`:** See [Section 8.3 — Prometheus Target Issues](#83-prometheus-target-issues).

---

## Stage 3: Grafana Dashboards Deployment

**Goal:** Deploy all 6 Grafana dashboard JSON files and verify they load correctly.

**Estimated time:** 5 minutes

### 5.1 Deploy Dashboard JSON Files

```bash
# Upload all 6 dashboard JSONs in one command
scp -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -o ProxyJump=ec2-user@${CS_BASTION_IP} \
    grafana/dashboards/*.json \
    ec2-user@${CS_MONITORING_PRIV}:/tmp/

# Move to Grafana provisioning directory
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_MONITORING_PRIV} \
    "sudo mv /tmp/home-summary.json /var/lib/grafana/dashboards/ && \
     sudo mv /tmp/network-performance.json /var/lib/grafana/dashboards/ && \
     sudo mv /tmp/ec2-host-metrics.json /var/lib/grafana/dashboards/ && \
     sudo mv /tmp/rds-metrics.json /var/lib/grafana/dashboards/ && \
     sudo mv /tmp/security-overview.json /var/lib/grafana/dashboards/ && \
     sudo mv /tmp/alerting-overview.json /var/lib/grafana/dashboards/ && \
     sudo chown -R grafana:grafana /var/lib/grafana/dashboards/ && \
     sudo chmod 644 /var/lib/grafana/dashboards/*.json"

# Restart Grafana to pick up new dashboards
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_MONITORING_PRIV} \
    "sudo systemctl restart grafana-server"

echo "✅ All 6 Grafana dashboards deployed"

# Wait for Grafana to restart
sleep 5
```

### 5.2 Verify Grafana Provisioning

```bash
# Check Grafana health endpoint
curl -s "${CS_GRAFANA_URL}/api/health"
```

**Expected output:**
```json
{
  "database": "ok",
  "version": "11.0.0",
  "commit": "xxxxx"
}
```

**List provisioned dashboards via API:**
```bash
curl -s -u admin:admin "${CS_GRAFANA_URL}/api/search?type=dash-db" | jq '.[] | {title: .title, uid: .uid}'
```

**Expected output:**
```json
{"title":"Home / Summary","uid":"home-summary"}
{"title":"Network Performance","uid":"network-performance"}
{"title":"EC2 Host Metrics","uid":"ec2-host-metrics"}
{"title":"RDS Metrics","uid":"rds-metrics"}
{"title":"Security Overview","uid":"security-overview"}
{"title":"Alerting Overview","uid":"alerting-overview"}
```

### 5.3 Initial Grafana Login & Password Change

1. Open `${CS_GRAFANA_URL}` in your browser (e.g., `http://54.123.45.67:3000`)
2. Login with default credentials: **Username:** `admin` **Password:** `admin`
3. You will be prompted to set a new password — **choose a strong password immediately**
4. Navigate to **Dashboards** → browse the **Cloud Sentinel** folder
5. Verify each dashboard shows data (may take 1–2 minutes for initial metric population)

> **Security Note:** The default `admin/admin` credentials are a significant security risk. Change the password immediately. For production, integrate Grafana SSO with AWS IAM Identity Center (see [Feature Plan F-13](feature-plan.md#f-13-grafana-sso-with-aws-iam-identity-center)).

---

## Stage 4: Alerting Pipeline Setup

**Goal:** Deploy Alertmanager configuration, verify SES email delivery, and trigger a test alert.

**Estimated time:** 5–10 minutes

### 6.1 Deploy Alertmanager Configuration

```bash
# Upload Alertmanager config
scp -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -o ProxyJump=ec2-user@${CS_BASTION_IP} \
    prometheus/alertmanager.yml \
    ec2-user@${CS_MONITORING_PRIV}:/tmp/alertmanager.yml

# Move to final location and reload
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_MONITORING_PRIV} \
    "sudo mv /tmp/alertmanager.yml /etc/alertmanager/alertmanager.yml && \
     sudo chown root:root /etc/alertmanager/alertmanager.yml && \
     sudo chmod 644 /etc/alertmanager/alertmanager.yml && \
     sudo systemctl reload alertmanager"

echo "✅ Alertmanager configuration deployed"
```

### 6.2 Verify SES Email Delivery

```bash
# Check Alertmanager status
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_MONITORING_PRIV} \
    "sudo systemctl status alertmanager --no-pager"

# Check Alertmanager API
curl -s "${CS_MONITORING_IP}:9093/api/v2/status" | jq '.'
```

**Expected output:**
```json
{
  "cluster": {
    "name": "alertmanager",
    "status": "ready"
  },
  "config": {
    "original": "..."
  }
}
```

### 6.3 Trigger a Test Alert

The fastest way to verify the full alerting pipeline is to temporarily stop Node Exporter on the web server:

```bash
# SSH to web server and stop Node Exporter
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_WEB_PRIV} \
    "sudo systemctl stop node_exporter"

echo "Node Exporter stopped. Waiting for InstanceDown alert..."
echo "Check ${CS_GRAFANA_URL} → Alerting Overview dashboard in ~5 minutes"

# Wait 6 minutes for the alert to fire (scrape_interval 15s × for: 5m)
sleep 360

# Check firing alerts
curl -s "${CS_PROMETHEUS_URL}/api/v1/alerts" | jq '.data.alerts[] | select(.state=="firing") | {alertname: .labels.alertname, severity: .labels.severity, instance: .labels.instance}'

# Restart Node Exporter to resolve the alert
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_WEB_PRIV} \
    "sudo systemctl start node_exporter"

echo "✅ Node Exporter restarted. Alert should resolve within 5 minutes."
```

**Expected alert timeline:**
| Time | Event |
|------|-------|
| T+0 | Node Exporter stopped |
| T+5min | `NodeExporterDown` alert fires (warning) |
| T+6min | `InstanceDown` alert fires (critical) — suppresses all other alerts for web server |
| T+6min | Email sent to `alert_email` |
| T+11min (after restart) | Alerts resolve; resolution email sent |

---

## Stage 5: Post-Deployment Validation

**Goal:** Run a comprehensive suite of tests to verify every component is functioning correctly.

**Estimated time:** 15–20 minutes

### 7.1 Automated Health Check Script

Create and run this health check script on your local machine:

```bash
#!/bin/bash
# save as: validate-deployment.sh
set -e

echo "============================================"
echo "AWS Cloud Sentinel — Deployment Validation"
echo "============================================"
echo ""

# Load outputs
CS_GRAFANA_URL="${CS_GRAFANA_URL:-$(terraform -chdir=terraform output -raw grafana_url)}"
CS_PROMETHEUS_URL="${CS_PROMETHEUS_URL:-$(terraform -chdir=terraform output -raw prometheus_url)}"
CS_BASTION_IP="${CS_BASTION_IP:-$(terraform -chdir=terraform output -raw bastion_public_ip)}"
CS_MONITORING_PRIV="${CS_MONITORING_PRIV:-$(terraform -chdir=terraform output -raw monitoring_hub_private_ip)}"
CS_WEB_PRIV="${CS_WEB_PRIV:-$(terraform -chdir=terraform output -raw web_server_private_ip)}"

PASS=0
FAIL=0

check() {
    local desc="$1"
    local cmd="$2"
    echo -n "  [$desc] ... "
    if eval "$cmd" > /dev/null 2>&1; then
        echo "✅ PASS"
        ((PASS++))
    else
        echo "❌ FAIL"
        ((FAIL++))
    fi
}

echo "--- Grafana ---"
check "Grafana HTTP 200"            "curl -s -o /dev/null -w '%{http_code}' ${CS_GRAFANA_URL}/api/health | grep -q 200"
check "Grafana datasource exists"   "curl -s -u admin:admin ${CS_GRAFANA_URL}/api/datasources | jq -e '.[] | select(.type==\"prometheus\")'"
check "6 dashboards provisioned"   "test \$(curl -s -u admin:admin ${CS_GRAFANA_URL}/api/search?type=dash-db | jq '[.[] | select(.title | test(\"Home|Network|EC2|RDS|Security|Alerting\"))] | length') -ge 6"

echo ""
echo "--- Prometheus ---"
check "Prometheus HTTP 200"        "curl -s -o /dev/null -w '%{http_code}' ${CS_PROMETHEUS_URL}/-/healthy | grep -q 200"
check "Prometheus targets UP"      "test \$(curl -s ${CS_PROMETHEUS_URL}/api/v1/targets | jq '[.data.activeTargets[] | select(.health==\"up\")] | length') -ge 5"
check "Alert rules loaded"         "test \$(curl -s ${CS_PROMETHEUS_URL}/api/v1/rules | jq '.data.groups | length') -gt 0"

echo ""
echo "--- Alertmanager ---"
check "Alertmanager HTTP 200"      "curl -s -o /dev/null -w '%{http_code}' ${CS_MONITORING_PRIV}:9093/-/healthy 2>/dev/null || ssh -i ~/.ssh/aws-cloud-sentinel -o StrictHostKeyChecking=no -J ec2-user@${CS_BASTION_IP} ec2-user@${CS_MONITORING_PRIV} 'curl -s -o /dev/null -w \"%{http_code}\" localhost:9093/-/healthy' | grep -q 200"

echo ""
echo "--- SSH Connectivity ---"
check "Bastion reachable"          "ssh -i ~/.ssh/aws-cloud-sentinel -o StrictHostKeyChecking=no -o ConnectTimeout=5 ec2-user@${CS_BASTION_IP} 'echo ok' | grep -q ok"

echo ""
echo "============================================"
echo "Results: $PASS passed, $FAIL failed"
echo "============================================"
```

Run it:
```bash
bash validate-deployment.sh
```

### 7.2 Manual Verification Checklist

| # | Check | Command / Action | Expected Result |
|---|-------|-----------------|-----------------|
| 1 | Grafana accessible | Open `${CS_GRAFANA_URL}` in browser | Login page appears |
| 2 | Default credentials work | Login `admin`/`admin` | Prompted to change password |
| 3 | Home dashboard populates | Navigate to Home / Summary | Stats show CPU, memory, network data |
| 4 | All 6 dashboards present | Browse Dashboards menu | 6 dashboards listed |
| 5 | Prometheus targets all UP | Open `${CS_PROMETHEUS_URL}/targets` | All targets green (UP) |
| 6 | Prometheus rules loaded | Open `${CS_PROMETHEUS_URL}/rules` | 20 alerting rules + 15 recording rules |
| 7 | Alertmanager healthy | Open `http://<monitoring-ip>:9093` | Alertmanager UI loads |
| 8 | SSH to bastion works | `ssh -i ~/.ssh/aws-cloud-sentinel ec2-user@<bastion-ip>` | Shell prompt appears |
| 9 | SSH to web server works | From bastion: `ssh ec2-user@<web-private-ip>` | Shell prompt appears |
| 10 | RDS endpoint resolves | `nslookup <rds-endpoint>` | Returns private IP |
| 11 | GuardDuty active | AWS Console → GuardDuty | Detector shows "Active" |
| 12 | Flow Logs delivering | AWS Console → S3 → flow log bucket | Objects present |

### 7.3 Network Throughput Test (iPerf3)

```bash
# SSH to monitoring hub via bastion
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_MONITORING_PRIV} << 'EOF'

# Run iPerf3 client against web server (iPerf3 server runs on port 5201)
echo "=== TCP Throughput Test ==="
iperf3 -c ${CS_WEB_PRIV} -p 5201 -t 30

echo ""
echo "=== TCP Reverse Throughput Test ==="
iperf3 -c ${CS_WEB_PRIV} -p 5201 -t 30 -R

echo ""
echo "=== UDP Test ==="
iperf3 -c ${CS_WEB_PRIV} -p 5201 -u -b 100M -t 10

echo ""
echo "=== Parallel Streams Test ==="
iperf3 -c ${CS_WEB_PRIV} -p 5201 -P 4 -t 20

echo ""
echo "✅ iPerf3 tests complete. Check Network Performance dashboard."
EOF
```

**Expected:** Throughput should be 1–5 Gbps within the same VPC. Check the **Network Performance** dashboard in Grafana to see the throughput spike during the test.

### 7.4 CPU Stress Test (Alert Validation)

```bash
# SSH to web server and run CPU stress
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_WEB_PRIV} << 'EOF'

echo "Installing stress-ng..."
sudo dnf install -y stress-ng

echo "Starting CPU stress test (2 CPUs, 10 minutes)..."
echo "Monitor alerts at: ${CS_GRAFANA_URL} → Alerting Overview"
sudo stress-ng --cpu 2 --timeout 600s

echo "Stress test complete."
EOF
```

**Expected alert timeline:**
| Time | Event | Dashboard |
|------|-------|-----------|
| T+0 | Stress begins | EC2 Host Metrics shows CPU spike to ~100% |
| T+5min | `HighCPUUsage` fires (warning) | Alerting Overview shows 1 firing |
| T+7min | `CriticalCPUUsage` fires (critical) | Alerting Overview shows 2 firing |
| T+7min | Email alert received | Check inbox for `alert_email` |
| T+10min | Stress ends | CPU returns to normal |
| T+15min | Alerts resolve | Resolution email received |

### 7.5 RDS Connectivity Test

```bash
# SSH to web server and test MySQL connectivity
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_WEB_PRIV} << EOF

echo "Installing MySQL client..."
sudo dnf install -y mysql

echo "Testing RDS connectivity..."
mysql -h ${CS_DB_HOST} -u admin -p${CS_DB_PASSWORD} -e "SELECT VERSION(); SHOW DATABASES;"

echo "✅ RDS connectivity verified"
EOF
```

**Expected output:**
```
+-----------+
| VERSION() |
+-----------+
| 8.0.35    |
+-----------+
+--------------------+
| Database           |
+--------------------+
| cloudsentinel      |
| information_schema |
| mysql              |
| performance_schema |
| sys                |
+--------------------+
```

---

## Troubleshooting

### 8.1 Terraform Errors

| Error | Likely Cause | Solution |
|-------|-------------|----------|
| `Error: configuring Terraform AWS Provider: no valid credential sources` | AWS CLI not configured | Run `aws configure` with valid credentials |
| `Error: creating EC2 Instance: VPCIdNotSpecified` | VPC module dependency issue | Run `terraform init -upgrade` then retry |
| `Error: error creating RDS instance: InvalidParameterCombination` | DB password doesn't meet requirements | Use 8+ chars with uppercase, lowercase, number, special char |
| `Error: error creating S3 bucket: BucketAlreadyExists` | S3 bucket names are globally unique | Change `project_name` in `terraform.tfvars` |
| `Error: Provider produced inconsistent final plan` | Provider version mismatch | Run `terraform init -upgrade` |
| `Error: timeout while waiting for state to become 'available'` | RDS creation taking too long | Wait up to 15 minutes; check AWS RDS console |
| `Error: error waiting for NAT Gateway: ResourceNotReady` | NAT Gateway provisioning delay | Retry; NAT Gateways can take 2–3 minutes |

### 8.2 EC2 Bootstrap Failures

**Symptom:** Services not running after instance launch.

```bash
# Check bootstrap log
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_MONITORING_PRIV} \
    "sudo tail -100 /var/log/user-data.log"

# Check individual service status
ssh -i ~/.ssh/aws-cloud-sentinel \
    -o StrictHostKeyChecking=no \
    -J ec2-user@${CS_BASTION_IP} \
    ec2-user@${CS_MONITORING_PRIV} \
    "sudo systemctl status prometheus --no-pager -l"
```

| Symptom | Cause | Solution |
|---------|-------|----------|
| `prometheus.service: Failed to start` | Binary download failed (network) | Check VPC has internet access via NAT Gateway |
| `grafana-server.service: not found` | Grafana repo not added | Run `sudo dnf install -y grafana` manually |
| `cloudwatch_exporter: connection refused` | IAM role missing CloudWatch permissions | Verify IAM role has `cloudwatch:GetMetricStatistics` |
| Bootstrap log shows `wget: unable to resolve host address` | DNS issue in VPC | Check `enable_dns_hostnames = true` on VPC |

### 8.3 Prometheus Target Issues

**Symptom:** One or more targets showing **DOWN** in Prometheus.

```bash
# Get detailed target status
curl -s "${CS_PROMETHEUS_URL}/api/v1/targets" | jq '.data.activeTargets[] | select(.health=="down") | {job: .labels.job, lastError: .lastError, lastScrape: .lastScrape}'
```

| Target | Common Error | Solution |
|--------|-------------|----------|
| `node_exporter_web` | `connection refused` | Node Exporter not running on web server. SSH and run `sudo systemctl start node_exporter` |
| `node_exporter_web` | `no route to host` | Security group blocking port 9100. Verify monitoring SG allows inbound from web SG on 9100 |
| `cloudwatch_exporter` | `context deadline exceeded` | CloudWatch API throttling. Increase `scrape_interval` to 120s |
| `blackbox_http` | `server returned HTTP status 502` | Nginx not running on web server. SSH and run `sudo systemctl start nginx` |
| `blackbox_tcp` | `dial tcp: connection refused` | RDS not ready or security group issue. Verify RDS status in AWS Console |
| Any target | `server returned HTTP status 404` | Wrong metrics path. Verify exporter is running on correct port |

### 8.4 Grafana Dashboard Issues

| Symptom | Cause | Solution |
|---------|-------|----------|
| "No data" on all panels | Prometheus datasource not configured | Check datasource at `${CS_GRAFANA_URL}/datasources` |
| "No data" on specific panels | Metric names don't match | Verify Prometheus is scraping the required exporter |
| Dashboard not appearing | JSON not in provisioning directory | Check `/var/lib/grafana/dashboards/` has all 6 JSON files |
| "Dashboard init failed" | Invalid JSON syntax | Validate JSON: `cat dashboard.json | python3 -m json.tool > /dev/null` |
| Grafana shows "Too many outstanding requests" | Prometheus overloaded | Increase scrape intervals or upgrade to `t3.large` |

### 8.5 Alerting Issues

| Symptom | Cause | Solution |
|---------|-------|----------|
| Alerts firing but no email | SES not configured | Verify SES emails are verified; check SES sandbox status |
| Alerts firing but no email | Alertmanager config wrong | Check `sudo journalctl -u alertmanager -f` on monitoring hub |
| Alertmanager shows "No SMTP auth" | SES uses IAM roles, not SMTP auth | Ensure `smtp_auth_username` and `smtp_auth_password` are empty strings |
| Alerts not firing when expected | `for:` duration not met | Wait full duration (e.g., 5 minutes for `HighCPUUsage`) |
| Too many alerts (alert storm) | Inhibition rules not working | Verify `inhibit_rules` in `alertmanager.yml` |

### 8.6 SSH Connectivity Issues

| Symptom | Cause | Solution |
|---------|-------|----------|
| `Connection timed out` | Security group blocking your IP | Verify `allowed_ssh_cidrs` includes your current IP |
| `Permission denied (publickey)` | Wrong key or username | Use `ec2-user` (Amazon Linux 2023); verify key path |
| `ssh: connect to host port 22: Connection refused` | SSHD not running | Instance may still be booting; wait 2 minutes |
| `kex_exchange_identification: Connection closed` | IP not in security group | Update `allowed_ssh_cidrs` and re-apply Terraform |

### 8.7 RDS Connectivity Issues

| Symptom | Cause | Solution |
|---------|-------|----------|
| `Can't connect to MySQL server on '...' (110)` | Security group blocking port 3306 | Verify RDS SG allows inbound from web SG on 3306 |
| `Access denied for user 'admin'@'...'` | Wrong password | Check `db_password` in `terraform.tfvars` |
| `Unknown database 'cloudsentinel'` | DB not created | Verify `db_name = "cloudsentinel"` in `terraform.tfvars` |

---

## Rollback & Recovery

### 9.1 Full Teardown

To destroy all resources and start fresh:

```bash
cd terraform

# Check what will be destroyed
terraform plan -destroy

# Destroy all resources
terraform destroy -auto-approve

# Clean up local files
rm -f terraform.tfvars outputs.json tfplan
rm -f prometheus/prometheus.deploy.yml

echo "✅ All resources destroyed. Local state cleaned."
```

**Destroy time:** 10–15 minutes (RDS deletion takes longest at 5–8 minutes).

**Resources NOT destroyed by `terraform destroy`:**
- S3 bucket for Flow Logs (if it contains objects and `force_destroy_buckets = false`)
- KMS key (scheduled for deletion in 7–30 days per AWS policy)
- SES verified identities (persist in SES; manually delete if needed)

### 9.2 Partial Rollback

To redeploy only a specific module:

```bash
# Example: Recreate only the EC2 instances
terraform apply -replace=module.ec2.aws_instance.monitoring_hub \
                -replace=module.ec2.aws_instance.web_server \
                -replace=module.ec2.aws_instance.bastion

# Example: Recreate only RDS
terraform apply -replace=module.rds.aws_db_instance.this
```

### 9.3 State Recovery

If Terraform state is lost or corrupted:

```bash
# If using local state (default), restore from backup
cp terraform/terraform.tfstate.backup terraform/terraform.tfstate

# If state is completely lost, import existing resources
terraform import module.vpc.aws_vpc.this <vpc-id>
terraform import module.ec2.aws_instance.monitoring_hub <instance-id>
# ... repeat for all resources

# Refresh state from AWS (if state exists but is stale)
terraform refresh
```

> **Production recommendation:** Configure remote state with S3 backend and DynamoDB locking. Uncomment the `backend "s3"` block in [`terraform/main.tf`](../terraform/main.tf) and run `terraform init -migrate-state`.

---

## Post-Deployment Validation Checklist

Use this checklist to confirm a successful deployment before handing off to operations.

### Infrastructure

- [ ] `terraform output` returns all 15 expected outputs
- [ ] VPC created with CIDR `10.0.0.0/16`
- [ ] Public subnet (`10.0.1.0/24`) has route to Internet Gateway
- [ ] Private subnet (`10.0.2.0/24`) has route to NAT Gateway
- [ ] VPC Flow Logs delivering to S3 bucket
- [ ] All 3 EC2 instances in `running` state
- [ ] RDS instance in `available` state
- [ ] GuardDuty detector active in AWS Console

### Security

- [ ] SSH access restricted to `allowed_ssh_cidrs` (not `0.0.0.0/0`)
- [ ] Grafana access restricted to `allowed_grafana_cidrs` (not `0.0.0.0/0`)
- [ ] KMS key enabled and rotating annually
- [ ] RDS encrypted with KMS key
- [ ] S3 Flow Log bucket encrypted with KMS key
- [ ] IAM roles follow least-privilege (separate roles per instance type)
- [ ] Security groups allow only required ports

### Observability

- [ ] Prometheus UI accessible at `${CS_PROMETHEUS_URL}`
- [ ] All 6 Prometheus targets show **UP** (green)
- [ ] 20 alert rules loaded and evaluating
- [ ] 15 recording rules loaded and evaluating
- [ ] Grafana UI accessible at `${CS_GRAFANA_URL}`
- [ ] Default admin password changed
- [ ] All 6 dashboards provisioned and showing data
- [ ] Home / Summary dashboard shows health stats
- [ ] Network Performance dashboard shows bandwidth data
- [ ] EC2 Host Metrics dashboard shows CPU/memory/disk
- [ ] RDS Metrics dashboard shows connections/storage/IOPS
- [ ] Security Overview dashboard shows alert counts
- [ ] Alerting Overview dashboard shows firing alerts (0 expected)

### Alerting

- [ ] Alertmanager UI accessible on port 9093
- [ ] SES sender email verified
- [ ] SES recipient email verified
- [ ] Test alert (Node Exporter stop) triggers within 6 minutes
- [ ] Alert email received at `alert_email`
- [ ] Alert resolution email received after service restored
- [ ] Inhibition rules working (InstanceDown suppresses other alerts)

### Connectivity

- [ ] SSH to bastion host works
- [ ] SSH from bastion to monitoring hub works
- [ ] SSH from bastion to web server works
- [ ] Web server Nginx responds on port 80 (from within VPC)
- [ ] RDS reachable from web server on port 3306
- [ ] iPerf3 test between monitoring hub and web server succeeds

### Validation Tests

- [ ] iPerf3 TCP throughput test completed (> 1 Gbps expected)
- [ ] CPU stress test triggered `HighCPUUsage` alert
- [ ] CPU stress test triggered `CriticalCPUUsage` alert
- [ ] Alerts resolved after stress test ended
- [ ] RDS MySQL connectivity test successful

---

## Next Steps After Deployment

1. **Change default passwords** — Grafana `admin` password and RDS `admin` password
2. **Set up remote Terraform state** — Configure S3 backend with DynamoDB locking (see [`terraform/main.tf`](../terraform/main.tf))
3. **Configure Grafana SMTP** — Enable Grafana's own email notifications (see [Feature Plan F-03](feature-plan.md#f-03-grafana-smtp-and-external-notification-channels))
4. **Integrate Slack alerts** — Add Slack webhook to Alertmanager (see [Feature Plan F-05](feature-plan.md#f-05-slack-and-chatops-alerting-integration))
5. **Review the Operational Runbook** — Familiarize the team with alert response procedures in [`operational-runbook.md`](operational-runbook.md)
6. **Plan for AIOps** — Review the [Feature Plan](feature-plan.md) for ML-driven anomaly detection, forecasting, and self-healing capabilities

---

> **Cross-references:**
> - System design and data flow: [Architecture document](architecture.md)
> - Alert response procedures: [Operational Runbook](operational-runbook.md)
> - IaC and observability methodologies: [Methodology document](methodology.md)
> - AIOps roadmap: [Feature Plan](feature-plan.md)
> - Quick reference: [README](../README.md)