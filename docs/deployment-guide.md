# AWS Cloud Sentinel — Deployment Guide

## Prerequisites

### Local Machine
- **Terraform** ≥ 1.5.0 ([install guide](https://developer.hashicorp.com/terraform/downloads))
- **AWS CLI** ≥ 2.0 ([install guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html))
- **Git** (for cloning the repository)
- **jq** (for parsing JSON outputs, optional)
- **SSH Key Pair** (RSA 4096-bit recommended)

### AWS Account
- An AWS account with **administrator-level access** (or a role with sufficient permissions to create VPCs, EC2, RDS, IAM, S3, SNS, SES, GuardDuty, KMS)
- **AWS CLI configured** with credentials:
  ```bash
  aws configure
  # AWS Access Key ID: AKIA...
  # AWS Secret Access Key: ...
  # Default region: us-east-1
  # Output format: json
  ```

### AWS SES Verification (for alerting)
If you plan to use email alerting, verify your sender and recipient email addresses in SES:
1. Navigate to **AWS SES Console** → **Verified identities**
2. Click **Create identity** → add `alerts@yourdomain.com`
3. Click the verification link sent to that email
4. Repeat for the recipient email (`admin@yourdomain.com`)
5. If your account is in the SES sandbox, also verify the recipient email

---

## Step 1: Clone and Configure

```bash
git clone https://github.com/your-org/aws-cloud-sentinel.git
cd aws-cloud-sentinel
```

### Generate SSH Key Pair

```bash
ssh-keygen -t rsa -b 4096 -f ~/.ssh/aws-cloud-sentinel -N ""
```

### Create Terraform Variables File

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
```

Edit [`terraform/terraform.tfvars`](terraform/terraform.tfvars) with your values:

```hcl
# REQUIRED: Paste your public key content
ssh_public_key = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQ..."

# REQUIRED: Set a strong database password
db_password = "YourStr0ng!Passw0rd"

# REQUIRED (for alerting): Verified SES emails
ses_sender_email = "alerts@yourdomain.com"
alert_email      = "admin@yourdomain.com"

# RECOMMENDED: Restrict SSH and Grafana access to your IP
allowed_ssh_cidrs     = ["203.0.113.5/32"]
allowed_grafana_cidrs = ["203.0.113.5/32"]
```

---

## Step 2: Initialize Terraform

```bash
cd terraform
terraform init
```

Expected output:
```
Initializing modules...
- ec2 in modules/ec2
- rds in modules/rds
- security in modules/security
- vpc in modules/vpc

Terraform has been successfully initialized!
```

---

## Step 3: Review the Plan

```bash
terraform plan
```

Review the resources that will be created:

| Resource Type | Count | Module |
|--------------|-------|--------|
| `aws_vpc` | 1 | vpc |
| `aws_subnet` | 2 | vpc |
| `aws_internet_gateway` | 1 | vpc |
| `aws_nat_gateway` | 1 | vpc |
| `aws_instance` | 3 | ec2 |
| `aws_db_instance` | 1 | rds |
| `aws_kms_key` | 1 | security |
| `aws_iam_role` | 2 | security |
| `aws_security_group` | 4 | security |
| `aws_guardduty_detector` | 1 | security |
| `aws_sns_topic` | 1 | security |
| `aws_s3_bucket` | 1 | vpc |

**Total: ~25 resources**

---

## Step 4: Deploy

```bash
terraform apply
```

Review the plan output and type `yes` to confirm.

**Estimated deployment time:** 8–12 minutes
- VPC + networking: ~2 min
- RDS instance: ~5–7 min
- EC2 instances + bootstrap: ~3–5 min

---

## Step 5: Verify Deployment

### Check Terraform Outputs

```bash
terraform output
```

Key outputs:
```
grafana_url = "http://54.123.45.67:3000"
prometheus_url = "http://54.123.45.67:9090"
db_endpoint = "aws-cloud-sentinel-db.xxxxx.us-east-1.rds.amazonaws.com:3306"
bastion_public_ip = "54.123.45.68"
web_server_private_ip = "10.0.2.10"
```

### Access Grafana

1. Open `grafana_url` in your browser
2. Login with default credentials: `admin` / `admin`
3. Set a new password when prompted
4. Navigate to **Dashboards** → **Cloud Sentinel** folder
5. You should see all 6 dashboards populated with data

### Verify Prometheus Targets

1. Open `prometheus_url` in your browser
2. Navigate to **Status** → **Targets**
3. All targets should show **State: UP** (green)

Expected targets:
```
prometheus (localhost:9090)          — UP
node_exporter_monitoring (localhost:9100) — UP
node_exporter_web (10.0.2.x:9100)    — UP
cloudwatch_exporter (localhost:9106) — UP
```

### SSH Connectivity Test

```bash
# SSH to bastion
ssh -i ~/.ssh/aws-cloud-sentinel ec2-user@<bastion_public_ip>

# From bastion, SSH to web server
ssh ec2-user@<web_server_private_ip>

# From bastion, SSH to monitoring hub
ssh ec2-user@<monitoring_hub_private_ip>
```

---

## Step 6: Run Validation Tests

### iPerf3 Network Test

From the monitoring hub (SSH via bastion):

```bash
cd /home/ec2-user
# Copy the test script or recreate it
./iperf3-test.sh <web_server_private_ip>
```

Check the **Network Performance** dashboard in Grafana to see the throughput spike.

### CPU Stress Test (Alert Validation)

From the web server (SSH via bastion):

```bash
# Install stress-ng if not already present
sudo dnf install -y stress-ng

# Run CPU stress for 10 minutes
sudo stress-ng --cpu 2 --timeout 600s
```

Expected behavior:
1. After ~5 minutes: `HighCPUUsage` alert fires (warning)
2. After ~7 minutes: `CriticalCPUUsage` alert fires (critical)
3. Check **Alerting Overview** dashboard for firing alerts
4. Check email for alert notifications
5. After stress ends: alerts resolve, resolution emails sent

---

## Step 7: Post-Deployment Configuration

### Update Prometheus Web Server Target

The user-data script uses a placeholder `WEB_SERVER_PLACEHOLDER`. After deployment, update the actual IP:

```bash
# SSH to monitoring hub
ssh -i ~/.ssh/aws-cloud-sentinel -J ec2-user@<bastion_public_ip> ec2-user@<monitoring_hub_private_ip>

# Get the web server private IP from Terraform output
WEB_IP=$(terraform output -raw web_server_private_ip)

# Update Prometheus config
sudo sed -i "s/WEB_SERVER_PLACEHOLDER/$WEB_IP/g" /etc/prometheus/prometheus.yml

# Reload Prometheus
sudo systemctl reload prometheus
```

### Configure Grafana Notification Channel (Optional)

1. In Grafana, go to **Alerting** → **Contact points**
2. Add **Email** contact point with SES SMTP settings
3. Add **Slack** or **PagerDuty** if needed

---

## Cleanup

To destroy all resources:

```bash
cd terraform
terraform destroy
```

Type `yes` to confirm.

**Note:** If `deletion_protection` is enabled on RDS, disable it first or set `deletion_protection = false` in `terraform.tfvars`.

---

## Troubleshooting

### RDS takes too long to create
- RDS creation typically takes 5–7 minutes. If it exceeds 15 minutes, check the AWS RDS console for errors.

### Grafana shows "No data" on dashboards
- Verify Prometheus targets are UP: `http://<monitoring-hub-ip>:9090/targets`
- Check that the web server's Node Exporter is reachable from the monitoring hub
- Verify the `WEB_SERVER_PLACEHOLDER` was replaced with the actual IP

### Cannot SSH to bastion
- Verify your IP is in `allowed_ssh_cidrs`
- Check the security group rules in AWS Console
- Ensure the key pair matches: `ssh -i ~/.ssh/aws-cloud-sentinel ec2-user@<ip>`

### Alertmanager not sending emails
- Verify SES emails are verified (both sender and recipient)
- Check if your SES account is still in sandbox mode
- Review Alertmanager logs: `sudo journalctl -u alertmanager -f`

### Prometheus using too much memory
- Reduce retention time: edit `--storage.tsdb.retention.time=15d` in the systemd unit
- Reduce scrape interval from 15s to 30s
- Consider upgrading to `t3.large` for production workloads