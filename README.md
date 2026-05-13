# AWS Cloud Sentinel: Proactive Network Monitoring and Security Visualization

A cloud-native network performance monitoring and security visualization system for SME environments, built on a 100% open-source stack deployed on AWS.

## Quick Start

```bash
# 1. Clone and configure
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
# Edit terraform.tfvars with your AWS credentials and preferences

# 2. Provision infrastructure
cd terraform
terraform init
terraform plan
terraform apply -auto-approve

# 3. Access Grafana
# Output shown after apply: grafana_url = http://<monitoring-hub-public-ip>:3000
# Default credentials: admin / admin (change on first login)
```

## Architecture

```
AWS Cloud (us-east-1)
├── VPC 10.0.0.0/16
│   ├── Public Subnet 10.0.1.0/24
│   │   ├── Internet Gateway
│   │   ├── NAT Gateway
│   │   ├── Bastion Host (t3.micro)
│   │   └── Monitoring Hub (t3.medium) — Prometheus + Grafana + Alertmanager
│   └── Private Subnet 10.0.2.0/24
│       ├── Web Server (t3.micro) — Node Exporter + CloudWatch Exporter
│       └── RDS MySQL (db.t3.micro) — Single-AZ, KMS-encrypted
├── Security Layer
│   ├── AWS GuardDuty — Threat detection
│   ├── VPC Flow Logs → S3 (KMS-encrypted)
│   ├── IAM Least-Privilege Roles
│   └── Security Groups (strict ingress/egress)
└── Alerting Pipeline
    ├── Prometheus Alertmanager
    ├── AWS SES (email notifications)
    └── AWS SNS (optional SMS/chat)
```

## Technology Stack

| Category | Tool | Purpose |
|----------|------|---------|
| Cloud Provider | AWS | Infrastructure hosting |
| IaC | Terraform | Automated provisioning |
| Monitoring | Prometheus | Time-series collection & alerting |
| Visualization | Grafana | Interactive dashboards |
| Traffic Testing | iPerf3 | Network throughput simulation |
| Security | AWS GuardDuty | Intelligent threat detection |

## Dashboards

| Dashboard | Description |
|-----------|-------------|
| Home/Summary | Overall health, active alerts, top-N consumers |
| Network Performance | Bandwidth, packet loss, latency, Flow Log anomalies |
| EC2 Host Metrics | CPU, memory, disk I/O, network throughput |
| RDS Metrics | Connections, latency, IOPS, storage |
| Security Overview | GuardDuty findings, unauthorized API calls, SG changes |
| Alerting Overview | Firing alerts timeline, frequency, delivery status |

## Project Structure

```
aws-cloud-sentinel/
├── README.md
├── docs/
│   ├── architecture.md
│   ├── deployment-guide.md
│   └── operational-runbook.md
├── terraform/
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── terraform.tfvars.example
│   └── modules/
│       ├── vpc/
│       ├── ec2/
│       ├── rds/
│       └── security/
├── prometheus/
│   ├── prometheus.yml
│   ├── alert.rules.yml
│   ├── recording.rules.yml
│   └── alertmanager.yml
├── exporters/
│   └── cloudwatch-exporter.yml
├── grafana/
│   ├── provisioning/
│   │   ├── datasources/prometheus.yml
│   │   └── dashboards/dashboard-provider.yml
│   └── dashboards/
│       ├── home-summary.json
│       ├── network-performance.json
│       ├── ec2-host-metrics.json
│       ├── rds-metrics.json
│       ├── security-overview.json
│       └── alerting-overview.json
└── scripts/
    ├── iperf3-test.sh
    └── fis-experiment.json
```

## License

MIT — see [LICENSE](LICENSE)