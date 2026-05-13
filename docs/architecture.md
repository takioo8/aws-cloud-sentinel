# AWS Cloud Sentinel — Architecture Documentation

## Table of Contents
1. [System Overview](#system-overview)
2. [Network Topology](#network-topology)
3. [Component Architecture](#component-architecture)
4. [Data Flow](#data-flow)
5. [Security Architecture](#security-architecture)
6. [Alerting Pipeline](#alerting-pipeline)
7. [Scalability Considerations](#scalability-considerations)

---

## System Overview

AWS Cloud Sentinel follows a **hub-and-spoke monitoring architecture** deployed within a single AWS VPC. The design prioritizes:

- **Cost efficiency** — minimal instance footprint (3 EC2 + 1 RDS), all burstable t3 class
- **Security by default** — private subnets, encrypted storage, least-privilege IAM
- **Operational simplicity** — single monitoring hub, declarative provisioning

### High-Level Architecture

```mermaid
graph TB
    subgraph Internet["Internet"]
        User["Admin / Operator"]
    end

    subgraph AWS["AWS Cloud — us-east-1"]
        subgraph VPC["VPC 10.0.0.0/16"]
            subgraph Pub["Public Subnet 10.0.1.0/24"]
                IGW["Internet Gateway"]
                NAT["NAT Gateway"]
                Bastion["Bastion Host<br/>t3.micro"]
                MonHub["Monitoring Hub<br/>t3.medium<br/>┌─────────────────┐<br/>│ Prometheus      │<br/>│ Alertmanager    │<br/>│ Grafana         │<br/>│ CloudWatch Exp  │<br/>│ Node Exporter   │<br/>└─────────────────┘"]
            end
            subgraph Priv["Private Subnet 10.0.2.0/24"]
                Web["Web Server<br/>t3.micro<br/>┌──────────────┐<br/>│ Nginx        │<br/>│ Node Exporter│<br/>│ iPerf3       │<br/>└──────────────┘"]
                RDS[("RDS MySQL<br/>db.t3.micro<br/>KMS-Encrypted")]
            end
        end
        subgraph Sec["Security Services"]
            GD["GuardDuty"]
            S3["Flow Logs S3"]
            KMS["KMS"]
        end
        subgraph Alert["Alerting"]
            SES["SES"]
            SNS["SNS"]
        end
    end

    User -->|"SSH"| Bastion
    User -->|"HTTPS :3000"| MonHub
    Bastion -->|"SSH"| MonHub
    Bastion -->|"SSH"| Web
    MonHub -->|"Scrape :9100"| Web
    MonHub -->|"CloudWatch API"| RDS
    MonHub -->|"Poll Findings"| GD
    MonHub -->|"Send Alerts"| SES
    MonHub -->|"Publish"| SNS
    IGW --> MonHub
    IGW --> Bastion
    NAT --> Web
    NAT --> RDS
```

---

## Network Topology

### VPC Design

| Resource | CIDR / Config | Purpose |
|----------|--------------|---------|
| VPC | `10.0.0.0/16` | Isolated network boundary |
| Public Subnet | `10.0.1.0/24` | Internet-facing resources (bastion, monitoring hub) |
| Private Subnet | `10.0.2.0/24` | Application and data tier (web server, RDS) |
| Internet Gateway | — | Public internet access for public subnet |
| NAT Gateway | Elastic IP | Outbound-only internet for private subnet |

### Route Tables

```
Public Route Table (10.0.1.0/24):
  0.0.0.0/0 → Internet Gateway

Private Route Table (10.0.2.0/24):
  0.0.0.0/0 → NAT Gateway
```

### Traffic Flow

```
Inbound:
  Internet → IGW → Bastion (SSH, port 22)
  Internet → IGW → Monitoring Hub (Grafana :3000, Prometheus :9090)

Internal:
  Monitoring Hub → Web Server (Node Exporter :9100, iPerf3 :5201)
  Web Server → RDS (MySQL :3306)
  Monitoring Hub → RDS (MySQL :3306, health checks)

Outbound (Private Subnet):
  Web Server → NAT Gateway → Internet (dnf updates, CloudWatch API)
  RDS → NAT Gateway → Internet (CloudWatch Logs export)
```

---

## Component Architecture

### Monitoring Hub (`t3.medium`)

The central observability node runs four services:

| Service | Port | Binary | Config Path |
|---------|------|--------|-------------|
| Prometheus | 9090 | `/opt/prometheus/prometheus` | `/etc/prometheus/prometheus.yml` |
| Alertmanager | 9093 | `/opt/alertmanager/alertmanager` | `/etc/alertmanager/alertmanager.yml` |
| Grafana | 3000 | Systemd-managed RPM | `/etc/grafana/` |
| CloudWatch Exporter | 9106 | `/opt/cloudwatch_exporter/cloudwatch_exporter` | `/etc/cloudwatch_exporter/config.yml` |
| Node Exporter | 9100 | `/usr/local/bin/node_exporter` | Systemd unit |

All services run as `systemd` units for resilience and auto-restart.

### Web Server (`t3.micro`)

| Service | Port | Purpose |
|---------|------|---------|
| Nginx | 80 | Application serving + health check endpoint |
| Node Exporter | 9100 | Host-level metrics for Prometheus scraping |
| iPerf3 Server | 5201 | Network throughput testing target |

### RDS Instance (`db.t3.micro`)

- **Engine:** MySQL 8.0.35
- **Storage:** 20 GB gp3 (autoscaling to 100 GB)
- **Encryption:** KMS CMK
- **Backup:** 7-day retention, daily snapshots
- **Logs:** Error, general, slow query → CloudWatch

---

## Data Flow

### Metric Collection Pipeline

```mermaid
sequenceDiagram
    participant NE as Node Exporter
    participant CW as CloudWatch Exporter
    participant PROM as Prometheus
    participant TSDB as TSDB (30d retention)
    participant AM as Alertmanager
    participant GRAF as Grafana
    participant SES as AWS SES

    NE->>PROM: HTTP GET /metrics (every 15s)
    CW->>AWS: CloudWatch API (every 60s)
    AWS-->>CW: RDS/EC2 metrics
    CW->>PROM: HTTP GET /metrics (every 60s)
    PROM->>TSDB: Write time-series
    PROM->>PROM: Evaluate rules (every 15s)
    PROM->>AM: POST alert (when threshold breached)
    AM->>SES: SMTP email notification
    GRAF->>PROM: Query API (dashboard refresh 10s)
```

### Alert Lifecycle

```
1. Prometheus evaluates alert.rules.yml every 15s
2. Condition met → alert enters "pending" state
3. Condition persists for `for:` duration → alert enters "firing" state
4. Alertmanager receives firing alert
5. Alertmanager applies:
   - Grouping (by alertname, severity, category)
   - Inhibition (critical suppresses warning for same instance)
   - Routing (critical → immediate, warning → batched)
6. Notification sent via SES (email) or SNS
7. Condition clears → "resolved" notification sent
```

---

## Security Architecture

### Defense in Depth

| Layer | Control | Implementation |
|-------|---------|----------------|
| **Network** | Security Groups | Tiered SG rules; SSH only from bastion |
| **Network** | VPC Flow Logs | All traffic logged to KMS-encrypted S3 |
| **Network** | Private Subnets | Web server and RDS have no public IPs |
| **Identity** | IAM Least Privilege | Separate roles for monitoring hub and web server |
| **Identity** | Instance Profiles | No static credentials on instances |
| **Data** | KMS Encryption | RDS, S3 Flow Logs, SNS topic |
| **Data** | EBS Encryption | All root volumes encrypted by default |
| **Threat Detection** | GuardDuty | Continuous monitoring, 15-min finding frequency |
| **Access** | Bastion Host | Single entry point; no direct SSH to private instances |

### IAM Permission Boundaries

**Monitoring Hub Role:**
- `cloudwatch:GetMetricData`, `GetMetricStatistics`, `ListMetrics`
- `rds:DescribeDBInstances`
- `ec2:DescribeInstances`, `DescribeRegions`
- `guardduty:GetFindings`, `ListFindings`
- `sns:Publish` (to specific topic)
- `ses:SendEmail`, `SendRawEmail`

**Web Server Role:**
- `cloudwatch:PutMetricData`
- `logs:CreateLogGroup`, `CreateLogStream`, `PutLogEvents`

### Security Group Matrix

| Source | Destination | Port | Protocol | Purpose |
|--------|------------|------|----------|---------|
| Internet | Bastion | 22 | TCP | SSH access |
| Internet | Monitoring Hub | 3000, 9090 | TCP | Grafana/Prometheus UI |
| Bastion | Monitoring Hub | 22 | TCP | SSH jump |
| Bastion | Web Server | 22 | TCP | SSH jump |
| Monitoring Hub | Web Server | 9100 | TCP | Node Exporter scrape |
| Monitoring Hub | Web Server | 80 | TCP | HTTP health check |
| Monitoring Hub | Web Server | 5201 | TCP | iPerf3 testing |
| Web Server | RDS | 3306 | TCP | Application DB access |
| Monitoring Hub | RDS | 3306 | TCP | Health checks |

---

## Alerting Pipeline

### Alert Severity Classification

| Severity | Criteria | Response | Repeat Interval |
|----------|----------|----------|-----------------|
| **Critical** | CPU > 95%, Memory > 95%, Instance Down, RDS storage < 2GB | Immediate notification | 1 hour |
| **Warning** | CPU > 80%, Memory > 85%, Disk > 85%, Network errors | Batched notification | 4 hours |

### Alert Categories

| Category | Example Alerts |
|----------|---------------|
| `resource` | HighCPUUsage, HighMemoryUsage, HighDiskUsage |
| `network` | NetworkReceiveErrors, NetworkBandwidthSaturation |
| `availability` | InstanceDown, WebServerDown, RDSConnectivityFailure |
| `database` | RDSHighCPU, RDSLowStorage, RDSHighConnections |
| `monitoring` | PrometheusHighMemory, AlertmanagerDown |

### Inhibition Rules

To prevent alert storms:
- `CriticalCPUUsage` suppresses `HighCPUUsage` for the same instance
- `CriticalMemoryUsage` suppresses `HighMemoryUsage` for the same instance
- `InstanceDown` suppresses ALL other alerts for that instance

---

## Scalability Considerations

### Current Limits (Single-AZ, 2-spoke)

| Component | Current | Scaling Path |
|-----------|---------|--------------|
| VPC | 1 AZ, 2 subnets | Add AZs, expand CIDR |
| EC2 | 3 instances | Auto Scaling Groups for web tier |
| RDS | Single-AZ, db.t3.micro | Multi-AZ, read replicas, larger instance class |
| Prometheus | 30d retention, local TSDB | Thanos/Cortex for long-term storage, HA pair |
| Grafana | Single instance | Stateless with RDS backend, multiple readers |

### Prometheus Storage Estimation

```
Metrics per target (Node Exporter): ~500 series
Targets: 2 (monitoring hub + web server)
CloudWatch metrics: ~50 series
Total series: ~1,050

Storage per series (avg): ~2 bytes/sample
Scrape interval: 15s
Retention: 30 days

Estimated storage: 1,050 × 2 × (30 × 24 × 3600 / 15) ≈ 360 MB
```

The 30 GB EBS volume provides ample headroom for the 30-day retention window.

---

## Technology Version Matrix

| Software | Version | Purpose |
|----------|---------|---------|
| Terraform | ≥ 1.5.0 | Infrastructure provisioning |
| AWS Provider | ~> 5.0 | Terraform AWS integration |
| Prometheus | 2.52.0 | Metrics collection |
| Alertmanager | 0.27.0 | Alert routing |
| Grafana | 11.0.0 | Visualization |
| Node Exporter | 1.8.1 | Host metrics |
| CloudWatch Exporter | 0.16.0 | AWS service metrics |
| Amazon Linux | 2023 | Base OS |
| MySQL (RDS) | 8.0.35 | Database engine |
| iPerf3 | Latest (dnf) | Network testing |
| stress-ng | Latest (dnf) | CPU stress testing |