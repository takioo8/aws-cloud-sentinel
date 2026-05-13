# AWS Cloud Sentinel

> **Proactive Network Monitoring and Security Visualization for SME Cloud Environments**

AWS Cloud Sentinel is a cloud-native, open-source network performance monitoring and security visualization system deployed on Amazon Web Services. It provides cost-effective, scalable, and secure observability for dynamic cloud infrastructures — addressing the critical gap where proprietary solutions are prohibitively expensive, operationally complex, and prone to vendor lock-in.

---

## Table of Contents

- [Project Overview](#project-overview)
- [Architecture at a Glance](#architecture-at-a-glance)
- [Prerequisites](#prerequisites)
- [Quickstart Deployment](#quickstart-deployment)
  - [Step 0 — Verify Prerequisites](#step-0--verify-prerequisites)
  - [Step 1 — Clone and Configure](#step-1--clone-and-configure)
  - [Step 2 — Provision Infrastructure with Terraform](#step-2--provision-infrastructure-with-terraform)
  - [Step 3 — Post-Provisioning Configuration with Ansible](#step-3--post-provisioning-configuration-with-ansible)
  - [Step 4 — Verify Deployment](#step-4--verify-deployment)
  - [Step 5 — Run Validation Tests](#step-5--run-validation-tests)
  - [Step 6 — Cleanup](#step-6--cleanup)
- [Prometheus Exporters](#prometheus-exporters)
- [Grafana Dashboards](#grafana-dashboards)
- [Alerting Pipeline](#alerting-pipeline)
- [Project Directory Tree](#project-directory-tree)
- [Documentation](#documentation)
- [Technology Stack](#technology-stack)
- [License](#license)

---

## Project Overview

| Aspect | Detail |
|--------|--------|
| **Problem** | SMEs lack visibility into cloud health; proprietary monitoring tools are expensive, complex, and create vendor lock-in |
| **Solution** | 100% open-source observability stack (Prometheus + Grafana) on AWS, provisioned via Terraform, secured with GuardDuty |
| **Scope** | Hub-and-spoke VPC topology: 1 monitoring hub, 1 web server, 1 RDS database, 1 bastion host |
| **Outcome** | Real-time dashboards, automated alerting via SES/SNS, reproducible IaC, reduced MTTR |

### Core Objectives

1. **Network Topology Design** — Provision a representative virtual enterprise network (VPCs, subnets, EC2) using Terraform
2. **Metric Collection** — Deploy Prometheus to aggregate data from EC2 instances and AWS-native services
3. **Dynamic Visualization** — Develop Grafana dashboards for real-time monitoring of KPIs (CPU, memory, latency, bandwidth)
4. **Automated Alerting** — Implement Prometheus Alertmanager to route notifications via AWS SES/SNS
5. **Security Integration** — Enforce robust security using IAM roles, Security Groups, VPC Flow Logs, and AWS GuardDuty
6. **System Validation** — Use iPerf3 and AWS Fault Injection Simulator (FIS) to test anomaly detection under stress
7. **Scalability Analysis** — Analyze the stack's performance efficiency under varying loads

---

## Architecture at a Glance

```
AWS Cloud (us-east-1)
├── VPC 10.0.0.0/16
│   ├── Public Subnet 10.0.1.0/24
│   │   ├── Internet Gateway ──── Internet
│   │   ├── NAT Gateway ──── Elastic IP
│   │   ├── Bastion Host (t3.micro) ──── SSH jump box
│   │   └── Monitoring Hub (t3.medium)
│   │       ├── Prometheus (:9090) ──── scrapes metrics every 15s
│   │       ├── Alertmanager (:9093) ──── routes alerts to SES/SNS
│   │       ├── Grafana (:3000) ──── 6 interactive dashboards
│   │       ├── CloudWatch Exporter (:9106) ──── AWS service metrics
│   │       └── Node Exporter (:9100) ──── host-level metrics
│   └── Private Subnet 10.0.2.0/24
│       ├── Web Server (t3.micro)
│       │   ├── Nginx (:80) ──── application serving
│       │   ├── Node Exporter (:9100) ──── host metrics
│       │   └── iPerf3 (:5201) ──── network testing
│       └── RDS MySQL 8.0 (db.t3.micro) ──── KMS-encrypted, single-AZ
├── Security Layer
│   ├── AWS GuardDuty ──── threat detection (15-min finding frequency)
│   ├── VPC Flow Logs ──── S3 bucket (KMS-encrypted, 30-day retention)
│   ├── IAM Least-Privilege Roles ──── separate profiles per instance
│   └── Security Groups ──── 4 tiered SGs (bastion, monitoring, web, RDS)
└── Alerting Pipeline
    ├── AWS SES ──── email notifications
    └── AWS SNS ──── SMS/chat integration
```

---

## Prerequisites

### Required Software

| Software | Minimum Version | Install Guide |
|----------|----------------|---------------|
| **Terraform** | ≥ 1.5.0 | [hashicorp.com/terraform/downloads](https://developer.hashicorp.com/terraform/downloads) |
| **AWS CLI** | ≥ 2.0 | [docs.aws.amazon.com/cli](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) |
| **Ansible** | ≥ 2.14 | [docs.ansible.com/install](https://docs.ansible.com/ansible/latest/installation_guide/intro_installation.html) |
| **Git** | ≥ 2.30 | [git-scm.com/downloads](https://git-scm.com/downloads) |
| **jq** | ≥ 1.6 | [stedolan.github.io/jq](https://stedolan.github.io/jq/) |
| **SSH client** | Any modern | System default |

### AWS Account Requirements

- AWS account with permissions to create: VPC, EC2, RDS, IAM, S3, SNS, SES, GuardDuty, KMS
- AWS CLI configured with credentials (`aws configure`)
- **SES verified emails** for both sender and recipient (required for alerting)

### Generate SSH Key Pair

```bash
ssh-keygen -t rsa -b 4096 -f ~/.ssh/aws-cloud-sentinel -N ""
```

---

## Quickstart Deployment

### Step 0 — Verify Prerequisites

Before deploying, ensure all required tools are installed and meet the minimum version requirements. Run the following one-liner to check everything at once:

```bash
# Check all prerequisite versions in a single command
echo "=== Checking Prerequisites ===" && \
echo -n "Terraform:   " && terraform version 2>/dev/null | head -1 || echo "❌ NOT INSTALLED — https://developer.hashicorp.com/terraform/downloads" && \
echo -n "AWS CLI:     " && aws --version 2>/dev/null || echo "❌ NOT INSTALLED — https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html" && \
echo -n "Ansible:     " && ansible --version 2>/dev/null | head -1 || echo "❌ NOT INSTALLED — https://docs.ansible.com/ansible/latest/installation_guide/intro_installation.html" && \
echo -n "Git:         " && git --version 2>/dev/null || echo "❌ NOT INSTALLED — https://git-scm.com/downloads" && \
echo -n "jq:          " && jq --version 2>/dev/null || echo "❌ NOT INSTALLED — https://stedolan.github.io/jq/" && \
echo -n "SSH:         " && ssh -V 2>&1 | head -1 || echo "❌ NOT INSTALLED" && \
echo "=== AWS Configuration ===" && \
aws sts get-caller-identity 2>/dev/null && echo "✅ AWS credentials valid" || echo "❌ AWS CLI not configured — run 'aws configure'" && \
echo "=== Prerequisite Check Complete ==="
```

**What this checks:**

| Check | Minimum Version | What "NOT INSTALLED" Means |
|-------|----------------|---------------------------|
| Terraform | ≥ 1.5.0 | Download from [hashicorp.com](https://developer.hashicorp.com/terraform/downloads) |
| AWS CLI | ≥ 2.0 | Install via [AWS docs](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) |
| Ansible | ≥ 2.14 | Install via [Ansible docs](https://docs.ansible.com/ansible/latest/installation_guide/intro_installation.html) |
| Git | ≥ 2.30 | Download from [git-scm.com](https://git-scm.com/downloads) |
| jq | ≥ 1.6 | Download from [stedolan.github.io/jq](https://stedolan.github.io/jq/) |
| SSH client | Any modern | Included with macOS/Linux; use [OpenSSH for Windows](https://docs.microsoft.com/en-us/windows-server/administration/openssh/openssh_install_firstuse) |
| AWS credentials | Valid session | Run `aws configure` with your Access Key ID and Secret Access Key |

> **All checks passed?** Proceed to Step 1. If any tool shows "NOT INSTALLED", follow the download link before continuing.

### Step 1 — Clone and Configure

```bash
git clone https://github.com/your-org/aws-cloud-sentinel.git
cd aws-cloud-sentinel

# Copy and edit the variable file
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
```

Edit `terraform/terraform.tfvars` with your values:

```hcl
# REQUIRED — paste your SSH public key
ssh_public_key = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQ..."

# REQUIRED — set a strong database password
db_password = "YourStr0ng!Passw0rd"

# REQUIRED (for alerting) — SES-verified emails
ses_sender_email = "alerts@yourdomain.com"
alert_email      = "admin@yourdomain.com"

# RECOMMENDED — restrict access to your IP
allowed_ssh_cidrs     = ["203.0.113.5/32"]   # Your public IP
allowed_grafana_cidrs = ["203.0.113.5/32"]   # Your public IP
```

### Step 2 — Provision Infrastructure with Terraform

```bash
cd terraform

# Initialize providers and modules
terraform init

# Review the execution plan (~25 resources)
terraform plan

# Deploy (takes 8–12 minutes)
terraform apply -auto-approve
```

### Step 3 — Post-Provisioning Configuration with Ansible

After Terraform creates the infrastructure, use Ansible to push the monitoring stack configuration files and dashboards to the monitoring hub:

```bash
cd ansible

# Create inventory from Terraform outputs
terraform output -json > inventory.json

# Run the full configuration playbook
ansible-playbook -i inventory.json playbook.yml \
  --private-key ~/.ssh/aws-cloud-sentinel \
  --user ec2-user \
  --ssh-common-args="-o StrictHostKeyChecking=no"
```

The Ansible playbook performs:
- Uploads `prometheus.yml`, `alert.rules.yml`, `recording.rules.yml` to `/etc/prometheus/`
- Uploads `alertmanager.yml` to `/etc/alertmanager/`
- Uploads `cloudwatch-exporter.yml` to `/etc/cloudwatch_exporter/`
- Uploads all 6 Grafana dashboard JSONs to `/var/lib/grafana/dashboards/`
- Replaces `WEB_SERVER_PLACEHOLDER` and `RDS_ENDPOINT_PLACEHOLDER` with actual IPs
- Reloads Prometheus and Alertmanager services

> **Note:** If you skip Ansible, the EC2 user-data bootstrap script installs all services with placeholder values. You must manually update the web server IP and RDS endpoint in Prometheus config and reload services.

### Step 4 — Verify Deployment

```bash
# Get key outputs
terraform output grafana_url
terraform output prometheus_url
terraform output bastion_public_ip
terraform output ssh_bastion_command
```

| Verification | Action |
|-------------|--------|
| **Grafana** | Open `grafana_url` in browser → login `admin/admin` → change password → check 6 dashboards |
| **Prometheus** | Open `prometheus_url` → **Status → Targets** → all targets should show **UP** |
| **SSH** | Run `terraform output ssh_bastion_command` → verify bastion connectivity |
| **Alerts** | Navigate to Grafana **Alerting Overview** dashboard → confirm no stale alerts |

### Step 5 — Run Validation Tests

```bash
# Network throughput test (from monitoring hub via SSH)
ssh -i ~/.ssh/aws-cloud-sentinel -J ec2-user@<bastion-ip> ec2-user@<monitoring-ip>
bash /path/to/iperf3-test.sh <web-server-private-ip>

# CPU stress test (from web server via SSH)
ssh -i ~/.ssh/aws-cloud-sentinel -J ec2-user@<bastion-ip> ec2-user@<web-server-ip>
sudo stress-ng --cpu 2 --timeout 600s
# Watch HighCPUUsage → CriticalCPUUsage alerts fire on Grafana
```

### Step 6 — Cleanup

```bash
cd terraform
terraform destroy    # Destroys all ~25 AWS resources
```

---

## Prometheus Exporters

| Exporter | Port | Target | Metrics Collected | Scrape Interval |
|----------|------|--------|-------------------|-----------------|
| **Node Exporter** | `:9100` | Monitoring Hub + Web Server | CPU, memory, disk I/O, network, filesystem, load, uptime | 15s |
| **CloudWatch Exporter** | `:9106` | Monitoring Hub (local) | RDS CPU, connections, free storage, latency, IOPS, credit balance; EC2 CPU, status checks, network | 60s |
| **Blackbox Exporter** | `:9115` | Monitoring Hub (local) | HTTP probe to web server, TCP probe to RDS endpoint | 30s |
| **Prometheus** | `:9090` | Self-monitoring | Rule evaluation time, TSDB stats, scrape duration | 15s |

### Node Exporter — Key Metrics

| Metric | Description | Used In |
|--------|-------------|---------|
| `node_cpu_seconds_total` | CPU time per mode | CPU utilization dashboards, HighCPUUsage alert |
| `node_memory_MemAvailable_bytes` | Available memory | Memory dashboards, HighMemoryUsage alert |
| `node_filesystem_avail_bytes` | Free disk space | Disk dashboards, HighDiskUsage alert |
| `node_disk_read/written_bytes_total` | Disk I/O | Disk I/O dashboard |
| `node_network_receive/transmit_bytes_total` | Network throughput | Network Performance dashboard |
| `node_network_receive/transmit_errs_total` | Network errors | Security Overview, NetworkReceiveErrors alert |
| `node_boot_time_seconds` | Boot timestamp | Uptime calculations |

### CloudWatch Exporter — Key Metrics

| Metric | AWS Namespace | Description | Used In |
|--------|--------------|-------------|---------|
| `CPUUtilization` | AWS/RDS | RDS CPU percentage | RDS Metrics dashboard, RDSHighCPU alert |
| `DatabaseConnections` | AWS/RDS | Active DB connections | RDS Metrics dashboard, RDSHighConnections alert |
| `FreeStorageSpace` | AWS/RDS | Free storage (bytes) | RDS Metrics dashboard, RDSLowStorage alert |
| `ReadLatency / WriteLatency` | AWS/RDS | Query latency (seconds) | RDS Metrics dashboard, RDSHighReadLatency alert |
| `ReadIOPS / WriteIOPS` | AWS/RDS | IOPS count | RDS Metrics dashboard |
| `CPUCreditBalance` | AWS/RDS, AWS/EC2 | Burst credit balance | RDS Metrics, EC2 dashboards |

---

## Grafana Dashboards

Six dashboards are provisioned automatically via Grafana's file-based provisioning system. All dashboards refresh every 10 seconds and are organized under the **Cloud Sentinel** folder.

| # | Dashboard | UID | Panels | Description |
|---|-----------|-----|--------|-------------|
| 1 | **Home / Summary** | `home-summary` | 9 | Overall health status, active alert count, avg CPU/memory, network bandwidth, RDS connections, firing alerts table |
| 2 | **Network Performance** | `network-performance` | 8 | Bandwidth (Mbps), throughput (Bps), packets/sec, network errors, packet drops, TCP retransmissions, established connections, probe latency |
| 3 | **EC2 Host Metrics** | `ec2-host-metrics` | 9 | CPU utilization, memory usage, memory (GB), disk usage %, disk I/O, system load, file descriptors, uptime hours, context switches |
| 4 | **RDS Metrics** | `rds-metrics` | 8 | RDS CPU, database connections, free storage (GB), freeable memory (GB), read/write latency, IOPS, disk queue depth, CPU credit balance |
| 5 | **Security Overview** | `security-overview` | 10 | Network/security alert counts, critical alerts, down targets, hosts with net errors, network errors, packet drops, TCP retransmissions, active connections, TIME_WAIT sockets, security alerts table |
| 6 | **Alerting Overview** | `alerting-overview` | 10 | Total firing, critical, warning, resource, availability, database counts; firing alerts timeline, alerts by severity, alerts by category, full alerts table |

---

## Alerting Pipeline

### Alert Rules (20 rules across 5 groups)

| Group | Rules | Severity Range |
|-------|-------|---------------|
| **Host Alerts** | HighCPUUsage, CriticalCPUUsage, HighMemoryUsage, CriticalMemoryUsage, HighDiskUsage, CriticalDiskUsage, HighDiskIO | Warning → Critical |
| **Network Alerts** | NetworkReceiveErrors, NetworkTransmitErrors, NetworkBandwidthSaturation | Warning |
| **Service Alerts** | InstanceDown, PrometheusScrapeFailure, NodeExporterDown, WebServerDown, RDSConnectivityFailure | Warning → Critical |
| **RDS Alerts** | RDSHighCPU, RDSLowStorage, RDSCriticalLowStorage, RDSHighConnections, RDSHighReadLatency, RDSHighWriteLatency | Warning → Critical |
| **Prometheus Alerts** | PrometheusHighMemory, PrometheusRuleEvaluationSlow, AlertmanagerDown | Warning → Critical |

### Inhibition Rules (prevent alert storms)

- `CriticalCPUUsage` suppresses `HighCPUUsage` for the same instance
- `CriticalMemoryUsage` suppresses `HighMemoryUsage` for the same instance
- `InstanceDown` suppresses **all** other alerts for that instance

### Notification Routing

| Severity | Receiver | Group Wait | Repeat Interval |
|----------|----------|------------|-----------------|
| Critical | Email (SES) + SNS | 10s | 1h |
| Warning | Email (SES) | 30s | 4h |

---

## Project Directory Tree

```
aws-cloud-sentinel/
├── README.md                              ← This file
├── index.html                             ← Landing page
├── css/
│   └ styles.css                           ← Landing page styles
├── js/
│   └ main.js                              ← Landing page scripts
├── aiops/
│   ├── inference-engine/                  ← AIOps ML inference engine (Flask)
│   │   ├── models/                        ← ML models (anomaly, forecast, RCA, NLP)
│   │   ├── requirements.txt               ← Python dependencies
│   │   └ systemd/                         ← Systemd unit for AIOps engine
│   ├── remediation-playbooks/             ← YAML-based self-healing playbooks
│   ├── chatops/                           ← Slack/Teams bot integration
│   ├── knowledge-graph/                   ← Neo4j topology & incident graph
│   └── config/                            ← SLO definitions, escalation policies
├── docs/
│   ├── architecture.md                    ← Full architecture with Mermaid diagrams
│   ├── deployment-guide.md                ← Step-by-step provisioning instructions
│   ├── operational-runbook.md             ← Alert response & troubleshooting
│   ├── methodology.md                     ← IaC, observability, security methodologies
│   └── feature-plan.md                    ← AIOps roadmap (18 features, 3 horizons)
├── exporters/
│   └ cloudwatch-exporter.yml              ← CloudWatch Exporter config (RDS + EC2 metrics)
├── grafana/
│   ├── provisioning/
│   │   ├── datasources/
│   │   │   └ prometheus.yml               ← Datasource auto-provisioning
│   │   └ dashboards/
│   │       └ dashboard-provider.yml       ← Dashboard auto-provisioning
│   └ dashboards/
│       ├── home-summary.json              ← Dashboard 1: Overall health & KPIs
│       ├── network-performance.json       ← Dashboard 2: Bandwidth, errors, latency
│       ├── ec2-host-metrics.json          ← Dashboard 3: CPU, memory, disk, load
│       ├── rds-metrics.json               ← Dashboard 4: RDS CPU, connections, IOPS
│       ├── security-overview.json         ← Dashboard 5: Threats, errors, connections
│       └ alerting-overview.json           ← Dashboard 6: Alert counts & timeline
├── prometheus/
│   ├── prometheus.yml                     ← Main Prometheus config (7 scrape jobs)
│   ├── alert.rules.yml                    ← 20 alert rules across 5 groups
│   ├── recording.rules.yml                ← 15 recording rules for dashboard perf
│   └ alertmanager.yml                     ← Alertmanager config (SES/SNS routing)
├── scripts/
│   ├── iperf3-test.sh                     ← 5-test network throughput validation
│   └ fis-experiment.json                  ← AWS FIS CPU stress experiment template
├── terraform/
│   ├── main.tf                            ← Root module: provider, module wiring
│   ├── variables.tf                       ← 30+ input variables
│   ├── outputs.tf                         ← 15 outputs (URLs, IPs, ARNs)
│   ├── terraform.tfvars.example           ← Example variable values
│   └ modules/
│       ├── vpc/
│       │   ├── main.tf                    ← VPC, subnets, IGW, NAT GW, Flow Logs
│       │   ├── variables.tf               ← VPC module inputs
│       │   └ outputs.tf                   ← VPC module outputs
│       ├── ec2/
│       │   ├── main.tf                    ← 3 EC2 instances + key pair
│       │   ├── variables.tf               ← EC2 module inputs
│       │   ├── outputs.tf                 ← EC2 module outputs (URLs, IPs)
│       │   └ templates/
│       │       └ user-data.sh.tpl         ← Bootstrap: Prometheus, Grafana, exporters
│       ├── rds/
│       │   ├── main.tf                    ← MySQL 8.0 RDS, parameter group, subnet group
│       │   ├── variables.tf               ← RDS module inputs
│       │   └ outputs.tf                   ← RDS module outputs (endpoint, ARN)
│       └ security/
│           ├── main.tf                    ← IAM roles, 4 SGs, KMS, GuardDuty, SNS
│           ├── variables.tf               ← Security module inputs
│           └ outputs.tf                   ← Security module outputs (ARNs, SG IDs)
```

**40+ files** across 5 layers: Infrastructure (Terraform), Observability (Prometheus), Visualization (Grafana), AIOps (ML engine, playbooks, knowledge graph), Documentation (docs).

---

## Documentation

| Document | Path | Content |
|----------|------|---------|
| **Architecture** | [`docs/architecture.md`](docs/architecture.md) | System overview, network topology, component architecture, data flow diagrams (Mermaid), security architecture, alerting pipeline, scalability analysis, version matrix |
| **Deployment Guide** | [`docs/deployment-guide.md`](docs/deployment-guide.md) | Prerequisites, 7-step deployment walkthrough, verification procedures, iPerf3/FIS testing, post-deployment config, cleanup, troubleshooting |
| **Operational Runbook** | [`docs/operational-runbook.md`](docs/operational-runbook.md) | Alert response procedures (7 alerts), 3 common incident scenarios, health check commands, log locations, backup/recovery, maintenance procedures, escalation matrix, post-incident review template |
| **Methodology** | [`docs/methodology.md`](docs/methodology.md) | Comprehensive technical methodologies: IaC (Terraform modular design), observability (Prometheus/Grafana/Alertmanager), security (defense-in-depth, IAM, KMS, GuardDuty), deployment (declarative pipeline), incident response (SRE-based triage and escalation) |
| **Feature Plan** | [`docs/feature-plan.md`](docs/feature-plan.md) | AIOps roadmap: 18 features across 3 horizons — Intelligent Observability (ML anomaly detection, forecasting, NLP), Automated Response (AI incident response, RCA, self-healing), Predictive Operations (cost intelligence, security prediction, SLO management) |

---

## Technology Stack

| Category | Tool | Version | Purpose |
|----------|------|---------|---------|
| **Cloud Provider** | AWS | — | Infrastructure hosting |
| **IaC** | Terraform | ≥ 1.5.0 | Automated provisioning and version control |
| **Config Management** | Ansible | ≥ 2.14 | Post-provisioning configuration and dashboard deployment |
| **Monitoring** | Prometheus | 2.52.0 | Time-series data collection and alerting |
| **Alert Routing** | Alertmanager | 0.27.0 | Alert grouping, inhibition, and notification routing |
| **Visualization** | Grafana | 11.0.0 | Interactive dashboards with auto-provisioning |
| **Host Metrics** | Node Exporter | 1.8.1 | CPU, memory, disk, network metrics |
| **AWS Metrics** | CloudWatch Exporter | 0.16.0 | RDS and EC2 CloudWatch metrics |
| **Traffic Testing** | iPerf3 | Latest | Network throughput and latency simulation |
| **Stress Testing** | stress-ng | Latest | CPU/memory stress injection |
| **Fault Injection** | AWS FIS | — | Controlled experiment execution |
| **Threat Detection** | AWS GuardDuty | — | Intelligent threat detection (15-min frequency) |
| **Encryption** | AWS KMS | — | RDS, S3, SNS encryption |
| **Email Alerting** | AWS SES | — | SMTP email delivery |
| **Pub/Sub Alerting** | AWS SNS | — | SMS/chat notification routing |
| **Database** | MySQL (RDS) | 8.0.35 | Application data store |
| **OS** | Amazon Linux 2023 | — | Base OS for all EC2 instances |

---

## License

MIT — see [LICENSE](LICENSE)