# AWS Cloud Sentinel — Implementation Document

## Document Information

| Field | Value |
|-------|-------|
| **Document Version** | 1.0 |
| **Last Updated** | 2026-05-20 |
| **Status** | Final |
| **Author** | AWS Cloud Sentinel Engineering Team |
| **Audience** | Software Engineers, QA Engineers, SREs, Cloud Operations |
| **Repository** | [`aws-cloud-sentinel`](../) |

---

## Table of Contents

1. [Executive Summary](#1-executive-summary)
2. [System Architecture & Design](#2-system-architecture--design)
3. [Detailed Implementation Plan](#3-detailed-implementation-plan)
4. [Testing Strategy](#4-testing-strategy)
5. [Deployment & Rollback Plan](#5-deployment--rollback-plan)
6. [Monitoring, Logging & Alerts](#6-monitoring-logging--alerts)
7. [Operational Runbook](#7-operational-runbook)
8. [Dependencies & Prerequisites](#8-dependencies--prerequisites)
9. [Risk Assessment & Mitigation](#9-risk-assessment--mitigation)
10. [Appendices](#10-appendices)

---

## 1. Executive Summary

### 1.1 Project Overview

AWS Cloud Sentinel is a cloud-native, 100% open-source network performance monitoring and security visualization system deployed on Amazon Web Services. It delivers real-time observability for dynamic cloud infrastructures — addressing the critical gap where proprietary monitoring solutions are prohibitively expensive, operationally complex, and prone to vendor lock-in for Small-to-Medium Enterprise (SME) environments.

The system follows a **hub-and-spoke monitoring architecture** within a single AWS VPC, collecting host-level metrics, AWS service metrics, and network telemetry into a centralized Prometheus time-series database, visualizing them through Grafana dashboards, and routing alerts via AWS SES/SNS.

### 1.2 Goals & Problem Statement

| Aspect | Detail |
|--------|--------|
| **Problem** | SMEs lack visibility into cloud infrastructure health; proprietary monitoring tools are expensive (often $1,000+/month), complex to configure, and create long-term vendor lock-in |
| **Solution** | A fully open-source observability stack (Prometheus + Grafana + Alertmanager) provisioned declaratively via Terraform, secured with AWS GuardDuty and KMS encryption |
| **Primary Goals** | 1. Provide real-time dashboards for CPU, memory, network, and RDS metrics<br>2. Implement automated alerting with severity-based routing<br>3. Achieve reproducible, version-controlled infrastructure<br>4. Reduce Mean Time to Detection (MTTD) and Mean Time to Resolution (MTTR) |
| **Outcome** | Six interactive Grafana dashboards, 20 alert rules across 5 categories, fully automated infrastructure provisioning in ~10 minutes |

### 1.3 Scope

**In Scope:**

- Provisioning of a representative virtual enterprise network: 1 VPC, 2 subnets (public + private), Internet Gateway, NAT Gateway
- Deployment of 3 EC2 instances: Monitoring Hub (t3.medium), Web Server (t3.micro), Bastion Host (t3.micro)
- Deployment of 1 RDS MySQL 8.0 instance (db.t3.micro) with KMS encryption
- Prometheus metrics collection from 7 scrape jobs targeting Node Exporter, CloudWatch Exporter, Blackbox Exporter, and self-monitoring
- 20 alert rules across 5 groups (host, network, service, RDS, Prometheus self)
- Alertmanager pipeline with severity-based routing, inhibition rules, SES email + SNS notification
- 6 auto-provisioned Grafana dashboards (Home Summary, Network Performance, EC2 Host Metrics, RDS Metrics, Security Overview, Alerting Overview)
- Security: AWS GuardDuty threat detection, VPC Flow Logs to KMS-encrypted S3, tiered Security Groups, least-privilege IAM roles
- Network validation via iPerf3 and CPU stress testing via stress-ng / AWS FIS

**Out of Scope (v1.0):**

- Multi-AZ / multi-region deployments
- Auto Scaling Groups or elastic compute
- Kubernetes (EKS) monitoring
- Long-term metrics storage (Thanos/Cortex)
- AIOps/ML capabilities (anomaly detection, forecasting, NLP — this is covered in the [Feature Plan](feature-plan.md) for Horizon 1-3)
- CI/CD pipeline automation for infrastructure changes

### 1.4 Key Stakeholders

| Role | Responsibility | Interest |
|------|---------------|----------|
| **Cloud/DevOps Engineers** | Provision infrastructure, configure monitoring stack, manage Terraform state | Deployment procedures, IaC standards |
| **SREs / Operators** | Monitor dashboards, respond to alerts, perform incident triage | Runbook procedures, alert response, health checks |
| **Security Engineers** | Review IAM policies, GuardDuty findings, VPC Flow Logs | Security architecture, least-privilege enforcement |
| **QA Engineers** | Validate alert rules, dashboard accuracy, network throughput | Test plans, validation procedures |
| **Engineering Managers** | Oversee project milestones, resource allocation | Risk assessment, timelines |

### 1.5 Intended Audience for This Document

This document serves as the **single source of truth** for the engineering implementation of AWS Cloud Sentinel v1.0. It is written for a technically proficient audience that will build, test, deploy, and maintain the system. Readers are expected to be familiar with AWS core services, Terraform, Prometheus, and Linux system administration.

---

## 2. System Architecture & Design

### 2.1 High-Level Architecture

The system follows a **hub-and-spoke monitoring topology** deployed within a single AWS VPC in `us-east-1`. The Monitoring Hub is the central observability node — it scrapes metrics from all targets, evaluates alert rules, renders dashboards, and dispatches notifications.

```
AWS Cloud (us-east-1)
═══════════════════════════════════════════════════════════════
VPC: 10.0.0.0/16
│
├── Public Subnet: 10.0.1.0/24
│   ├── Internet Gateway ←── Internet (Inbound: SSH :22, Grafana :3000, Prometheus :9090)
│   ├── NAT Gateway (EIP) ←── Outbound-only for private subnet
│   ├── Bastion Host (t3.micro)
│   │   └── Role: SSH jump box; no monitoring agents
│   └── Monitoring Hub (t3.medium, Amazon Linux 2023)
│       ├── Prometheus (:9090)        — TSDB, rule evaluation, scrape engine
│       ├── Alertmanager (:9093)      — Alert grouping, inhibition, routing
│       ├── Grafana (:3000)           — 6 interactive dashboards
│       ├── CloudWatch Exporter (:9106) — RDS + EC2 CloudWatch metrics
│       ├── Node Exporter (:9100)     — Host-level metrics
│       └── Blackbox Exporter (:9115) — HTTP/TCP probes
│
├── Private Subnet: 10.0.2.0/24
│   ├── Web Server (t3.micro, Amazon Linux 2023)
│   │   ├── Nginx (:80)              — Application serving + health endpoint
│   │   ├── Node Exporter (:9100)    — Host-level metrics
│   │   └── iPerf3 Server (:5201)    — Network throughput testing
│   └── RDS MySQL 8.0.35 (db.t3.micro)
│       ├── 20 GB gp3 storage (autoscaling to 100 GB)
%       ├── KMS-encrypted
│       ├── 7-day backup retention
│       └── CloudWatch Logs export (error, general, slow query)
│
├── Security Services (Account-Level)
│   ├── AWS GuardDuty              — Threat detection, 15-min finding frequency
│   ├── VPC Flow Logs → S3 (KMS)  — ALL traffic, 30-day retention, v5 format
│   ├── AWS KMS (CMK)             — Encryption for RDS, S3, SNS
│   └── IAM (4 roles, 4 instance profiles, least-privilege policies)
│
└── Alerting Pipeline
    ├── AWS SES (SMTP)             — Email notifications
    └── AWS SNS                    — SMS/chat integration, Lambda fan-out
```

### 2.2 Data Flow

#### Metric Collection Pipeline (Sequence)

```
Node Exporter (Web) ──HTTP GET /metrics (15s)──▶ Prometheus Scrape Engine
Node Exporter (Hub)  ──HTTP GET /metrics (15s)──▶ Prometheus Scrape Engine
CloudWatch Exporter ──CloudWatch API (60s)──────▶ AWS CloudWatch
                         │
                         ▼
CloudWatch Exporter ──HTTP GET /metrics (60s)──▶ Prometheus Scrape Engine
Blackbox Exporter   ──HTTP/TCP probe (30s)─────▶ Web Server :80 / RDS :3306
                         │
                         ▼
Blackbox Exporter   ──HTTP GET /metrics (30s)──▶ Prometheus Scrape Engine
                                                    │
                    ┌───────────────────────────────┤
                    ▼                               ▼
            Prometheus TSDB                   Rule Evaluation
            (30d retention,                   (every 15s)
             ~360 MB est.)                        │
                                                  ▼
                                          Alert Firing?
                                          Yes ──▶ Alertmanager (:9093)
                                                   │
                                          ┌────────┼────────┐
                                          ▼        ▼        ▼
                                      Grouping  Inhibition  Routing
                                          │        │        │
                                          └────────┼────────┘
                                                   ▼
                                          SES (email) / SNS (SMS)

Grafana ──Prometheus Query API (10s refresh)──▶ Dashboards rendered
```

#### Alert Lifecycle (State Machine)

```
[Normal] ──alert condition met──▶ [Pending] ──"for:" duration elapsed──▶ [Firing]
                                                                              │
                                                                              ▼
                                                                     Alertmanager receives
                                                                              │
                                                                   ┌──────────┼──────────┐
                                                                   ▼          ▼          ▼
                                                               Grouping   Inhibition   Routing
                                                                   │          │          │
                                                                   └──────────┼──────────┘
                                                                              ▼
                                                                   Notification dispatched
                                                                   (SES email + SNS)
                                                                              │
                                                              ┌───────────────┤
                                                              ▼               ▼
                                                      [Resolved]        [Repeated]
                                                      (condition         (after
                                                       clears)          repeat_interval)
```

### 2.3 Technology Stack Justification

| Category | Technology | Version | Justification |
|----------|-----------|---------|---------------|
| **Cloud Provider** | AWS | — | Market leader; GuardDuty, KMS, SES/SNS native integration; t3 burstable instance family ideal for SME cost profile |
| **IaC** | Terraform | ≥ 1.5.0 | Declarative, provider-agnostic, module-based composition; HCL syntax enforces reproducible infrastructure; state locking via S3+DynamoDB |
| **Config Management** | Ansible | ≥ 2.14 | Agentless SSH-based push; idempotent playbooks for config file deployment; no additional daemon on instances |
| **Time-Series DB** | Prometheus | 2.52.0 | Pull-based scraping eliminates agent-side push complexity; PromQL is the industry-standard query language; built-in alert evaluation engine |
| **Alert Routing** | Alertmanager | 0.27.0 | Native Prometheus integration; grouping/inhibition/silencing out of the box; multi-receiver routing tree |
| **Visualization** | Grafana | 11.0.0 | Rich ecosystem of panels; file-based provisioning for GitOps; Prometheus native data source |
| **Host Metrics** | Node Exporter | 1.8.1 | ~500 time-series per host covering CPU, memory, disk, network, filesystem; minimal resource footprint |
| **AWS Metrics** | CloudWatch Exporter | 0.16.0 | Bridges AWS CloudWatch API → Prometheus scrape format; covers RDS/EC2 metrics not exposed at OS level |
| **Probe Testing** | Blackbox Exporter | — | Multi-protocol probing (HTTP, TCP, DNS, ICMP); enables service-level availability alerting |
| **Base OS** | Amazon Linux 2023 | — | AWS-optimized kernel, SELinux enabled, `dnf` package manager, long-term support, no licensing cost |
| **Database** | MySQL 8.0.35 (RDS) | 8.0 | Managed service eliminates DBA overhead; KMS encryption at rest; automated backups and patching |
| **Network Testing** | iPerf3 | Latest | Industry standard for TCP/UDP throughput measurement; validates inter-subnet network performance |
| **Stress Testing** | stress-ng | Latest | CPU, memory, I/O stress injection for alert validation |
| **Threat Detection** | AWS GuardDuty | — | ML-based anomaly detection on VPC Flow Logs, DNS logs, CloudTrail; 15-min finding frequency |

### 2.4 Major Design Decisions & Trade-Offs

| Decision | Alternatives Considered | Rationale | Trade-Off |
|----------|------------------------|-----------|-----------|
| **Single-AZ deployment** | Multi-AZ (2+ AZs) | Minimizes inter-AZ data transfer costs ($0.01/GB); SME environments rarely require AZ-level HA | No automatic failover; RDS is single-AZ; acceptable for monitoring stack (non-customer-facing) |
| **Hub-and-spoke monitoring vs. distributed** | Sidecar agents on every instance, SaaS observability (Datadog/New Relic) | Centralized hub simplifies configuration management; eliminates per-instance TSDB overhead; avoids SaaS vendor lock-in | Monitoring Hub is a single point of failure for metric collection; acceptable given SME risk tolerance |
| **Pull-based (Prometheus) vs. push-based (InfluxDB/Telegraf)** | Push model with Telegraf + InfluxDB | Pull model decouples metric emission from collection; Prometheus service discovery simplifies target management; no push gateway needed | Pull model requires network connectivity from hub to all targets; firewall rules must allow inbound scrape traffic |
| **Burstable t3 instances vs. fixed-performance** | m5/m6g fixed-performance instances | t3 burstable credits handle baseline traffic with spikes; ~60% cost savings vs. equivalent m5; monitoring workload is bursty (dashboards, rule evaluation) | CPU credit depletion under sustained load could throttle performance; mitigated by t3.medium (4 GB RAM) for monitoring hub |
| **Local Prometheus TSDB vs. remote storage** | Thanos, Cortex, Mimir, Grafana Cloud | Simplicity — no additional infrastructure; estimated 360 MB for 30-day retention fits within 30 GB EBS; SME scale (~1,050 series) | No long-term retention beyond 30 days; no HA/federation; addressed in Horizon 3 via Thanos integration |
| **SES email vs. third-party (PagerDuty/Opsgenie)** | PagerDuty, Opsgenie, VictorOps | Zero additional SaaS cost; native AWS integration; SES SMTP endpoint works with Alertmanager natively | No on-call scheduling, no escalation policies beyond SNS fan-out; addressed in Horizon 2 (ChatOps) |
| **Terraform only vs. Terraform + CI/CD** | GitHub Actions, GitLab CI, Jenkins | Simplicity for v1.0 — manual `terraform apply` is sufficient for static infrastructure; documented in deployment guide | No automated drift detection or continuous deployment; addressed in Horizon 2 |
| **Ansible for config push vs. user-data only** | User-data bootstrap only, SSM Run Command, Packer AMIs | Ansible provides idempotent, versioned config deployment; separates infrastructure provisioning from configuration; playbook can be re-run safely | Adds a tool dependency; user-data alone would require instance recreation for config changes |

### 2.5 Data Models & API Contracts

#### Prometheus Metric Schema

Every time-series is identified by a metric name and a set of key-value labels:

```
{__name__="node_cpu_seconds_total", instance="10.0.1.100:9100", host="monitoring-hub", cpu="0", mode="idle"}
```

**Key Metric Families:**

| Metric Name | Type | Labels | Source |
|-------------|------|--------|--------|
| `node_cpu_seconds_total` | Counter | `instance`, `host`, `cpu`, `mode` | Node Exporter |
| `node_memory_MemAvailable_bytes` | Gauge | `instance`, `host` | Node Exporter |
| `node_memory_MemTotal_bytes` | Gauge | `instance`, `host` | Node Exporter |
| `node_filesystem_avail_bytes` | Gauge | `instance`, `host`, `mountpoint`, `device` | Node Exporter |
| `node_filesystem_size_bytes` | Gauge | `instance`, `host`, `mountpoint`, `device` | Node Exporter |
| `node_network_receive_bytes_total` | Counter | `instance`, `host`, `device` | Node Exporter |
| `node_network_transmit_bytes_total` | Counter | `instance`, `host`, `device` | Node Exporter |
| `node_network_receive_errs_total` | Counter | `instance`, `host`, `device` | Node Exporter |
| `node_network_transmit_errs_total` | Counter | `instance`, `host`, `device` | Node Exporter |
| `node_disk_io_time_seconds_total` | Counter | `instance`, `host`, `device` | Node Exporter |
| `node_boot_time_seconds` | Gauge | `instance`, `host` | Node Exporter |
| `up` | Gauge | `instance`, `job`, `host` | Prometheus (synthetic) |
| `probe_success` | Gauge | `instance`, `job` | Blackbox Exporter |
| `probe_duration_seconds` | Gauge | `instance`, `job` | Blackbox Exporter |
| `aws_rds_cpuutilization_average` | Gauge | `instance`, `dbinstance_identifier` | CloudWatch Exporter |
| `aws_rds_database_connections_average` | Gauge | `instance`, `dbinstance_identifier` | CloudWatch Exporter |
| `aws_rds_free_storage_space_average` | Gauge | `instance`, `dbinstance_identifier` | CloudWatch Exporter |
| `aws_rds_read_latency_average` | Gauge | `instance`, `dbinstance_identifier` | CloudWatch Exporter |
| `aws_rds_write_latency_average` | Gauge | `instance`, `dbinstance_identifier` | CloudWatch Exporter |
| `cloudsentinel_anomaly_score` | Gauge | `metric`, `instance` | AIOps Inference Engine (Horizon 1+) |

#### Prometheus Recording Rules (Pre-computed Aggregations)

Defined in [`prometheus/recording.rules.yml`](../prometheus/recording.rules.yml), 15 rules that pre-compute expensive PromQL queries for dashboard performance:

```
instance:node_cpu_utilization:avg5m        — Per-instance 5-min avg CPU %
instance:node_memory_utilization:avg5m     — Per-instance 5-min avg memory %
instance:node_network_throughput:rate5m    — Per-instance 5-min network throughput Bps
instance:node_disk_utilization:avg5m       — Per-instance 5-min avg disk utilization %
```

#### Alertmanager Notification Payload

Alerts delivered via SES email contain:

```json
{
  "status": "firing",
  "labels": {
    "alertname": "CriticalCPUUsage",
    "severity": "critical",
    "category": "resource",
    "instance": "10.0.2.50:9100",
    "host": "web-server"
  },
  "annotations": {
    "summary": "Critical CPU usage on web-server (10.0.2.50:9100)",
    "description": "CPU usage is 97.3% on web-server. Immediate action required.",
    "runbook_url": "https://github.com/your-org/aws-cloud-sentinel/docs/operational-runbook.md#critical-cpu-usage"
  },
  "startsAt": "2026-05-20T14:32:00Z",
  "endsAt": "0001-01-01T00:00:00Z",
  "generatorURL": "http://monitoring-hub:9090/graph?g0.expr=..."
}
```

#### Grafana Dashboard Provisioning Contract

Dashboards are auto-provisioned via file-based provisioning. Each dashboard JSON file in [`grafana/dashboards/`](../grafana/dashboards/) must:

- Include `"uid"` field matching convention `{name}-{suffix}`
- Set `"editable": true` for operator customization
- Declare `"datasource": { "type": "prometheus", "uid": "${DS_PROMETHEUS}" }` for dynamic datasource resolution
- Be placed under the `"Cloud Sentinel"` folder

### 2.6 Non-Functional Requirements

#### Performance

| Requirement | Target | Implementation |
|-------------|--------|----------------|
| Metric scrape interval | 15s (Node), 30s (Blackbox), 60s (CloudWatch) | Configured in [`prometheus.yml`](../prometheus/prometheus.yml) scrape_configs |
| Dashboard refresh | 10s | Grafana auto-refresh configured per dashboard |
| Alert evaluation latency | < 15s from condition met to Alertmanager receipt | Prometheus `evaluation_interval: 15s`, Alertmanager `group_wait: 10s` (critical) |
| Prometheus query response | < 2s for dashboard queries | Recording rules pre-aggregate expensive queries |
| Grafana UI load time | < 3s initial page load | Optimized panel queries using recording rules |

#### Scalability

| Component | Current Capacity | Scaling Path |
|-----------|-----------------|--------------|
| VPC | 1 AZ, 2 subnets, /24 each (251 usable IPs) | Add AZs, expand CIDR or add secondary CIDR blocks |
| EC2 (Web Tier) | 1 t3.micro instance | Auto Scaling Group with launch template |
| RDS | Single-AZ, db.t3.micro, 20 GB | Multi-AZ with read replicas, larger instance class, storage autoscaling to 100 GB |
| Prometheus TSDB | ~1,050 series, ~360 MB/30d, 30 GB EBS | Thanos/Cortex for long-term storage; federation for multi-cluster |
| Grafana | Single instance, SQLite DB | External RDS backend, multiple read-only instances behind ALB |

#### Security

| Requirement | Implementation |
|-------------|---------------|
| Encryption at rest | All EBS volumes (`encrypted = true`), RDS (KMS CMK), S3 Flow Logs (SSE-KMS), SNS topics (KMS) |
| Encryption in transit | TLS for all external endpoints (Grafana, Prometheus); SSE-S3 for internal AWS API calls |
| Least-privilege IAM | Separate roles per function (monitoring hub, web server); policies scoped to specific resources |
| Network segmentation | Public subnet (bastion, monitoring hub) / Private subnet (web server, RDS) |
| Threat detection | GuardDuty enabled with 15-min finding frequency |
| Audit logging | VPC Flow Logs (ALL traffic, v5 format) to encrypted S3; CloudTrail for API calls |
| Access control | SSH via bastion only; Grafana/Prometheus UI restricted by CIDR (`allowed_grafana_cidrs`) |

#### Reliability

| Requirement | Target | Implementation |
|-------------|--------|----------------|
| Monitoring hub availability | 99.5% (single instance) | systemd auto-restart for all 5 services; EC2 auto-recovery via status checks |
| Data durability | RDS: 7-day automated backups + snapshots; Prometheus: local TSDB only | RDS automated backup + manual snapshot before changes |
| Alert delivery | At-least-once delivery | Alertmanager repeat_interval ensures re-notification if unresolved |
| Mean Time to Recovery (MTTR) | < 30 minutes for common incidents | Operational runbook with step-by-step procedures |

---

## 3. Detailed Implementation Plan

### 3.1 Phased Breakdown

#### Phase 0: Prerequisites & Tooling (Complete)

| Milestone | Deliverable | Effort |
|-----------|-------------|--------|
| Local toolchain installed | Terraform ≥ 1.5.0, AWS CLI ≥ 2.0, Git ≥ 2.30, jq ≥ 1.6, SSH client | 30 min |
| AWS account configured | `aws configure` with credentials; SES emails verified | 30 min |
| SSH key pair generated | `ssh-keygen -t rsa -b 4096 -f ~/.ssh/aws-cloud-sentinel` | 5 min |

#### Phase 1: Infrastructure Provisioning (Complete)

| Step | Description | Components | Time |
|------|-------------|------------|------|
| 1.1 | Clone repository & configure variables | `git clone`, `cp terraform.tfvars.example terraform.tfvars` | 5 min |
| 1.2 | Initialize Terraform | `terraform init` — downloads AWS provider ~> 5.0, initializes 4 modules | 2 min |
| 1.3 | Review execution plan | `terraform plan` — validates ~25 resources: VPC, 3 EC2, 1 RDS, IAM, SGs, KMS, SNS, GuardDuty, Flow Logs | 2 min |
| 1.4 | Apply infrastructure | `terraform apply -auto-approve` — provisions all resources in dependency order | 8–12 min |
| 1.5 | Capture outputs | 15 outputs: URLs, IPs, ARNs, SSH command | 1 min |

**Provisioning Order (Resource Dependency Graph):**

```
KMS Key ─────────────────────────────────────────────────────────────┐
                                                                      │
VPC Module ──────────────────────────────────────────────────────────┤
├── VPC (10.0.0.0/16)                                                │
├── Internet Gateway ──attached──▶ VPC                                │
├── NAT Gateway + EIP ──in──▶ Public Subnet                           │
├── Public Subnet (10.0.1.0/24)                                       │
├── Private Subnet (10.0.2.0/24)                                      │
├── Route Tables (public + private)                                   │
└── VPC Flow Logs ──▶ S3 Bucket (KMS-encrypted) ◀────────────────────┘
         │
         ▼
Security Module ─────────────────────────────────────────────────────┐
├── KMS Key (if not already created)                                  │
├── IAM Roles (monitoring, web) + Instance Profiles + Policies        │
├── Security Groups (bastion, monitoring, web, RDS)                   │
├── GuardDuty Detector                                                │
└── SNS Topic (KMS-encrypted)                                         │
         │                                                            │
         ├────────────────────────────────────────────────────────────┘
         ▼
EC2 Module ──────────────────────────────────────────────────────────
├── EC2 Key Pair (from `ssh_public_key` variable)
├── Bastion Host (t3.micro, public subnet, bastion SG)
│   └── user-data: dnf update, SSH hardening
├── Monitoring Hub (t3.medium, public subnet, monitoring SG)
│   └── user-data: Prometheus 2.52.0, Alertmanager 0.27.0,
│       Grafana 11.0.0, Node Exporter 1.8.1, CloudWatch Exporter 0.16.0,
│       Blackbox Exporter, iPerf3, stress-ng
└── Web Server (t3.micro, private subnet, web SG)
    └── user-data: Nginx, Node Exporter 1.8.1, iPerf3 server, stress-ng

RDS Module ──────────────────────────────────────────────────────────
├── DB Subnet Group (private subnet)
├── DB Parameter Group (MySQL 8.0, custom parameters)
└── RDS Instance (db.t3.micro, 20 GB gp3, KMS-encrypted, 7-day backup)
```

#### Phase 2: Monitoring Stack Configuration (Complete)

| Step | Description | Details | Time |
|------|-------------|---------|------|
| 2.1 | Verify EC2 bootstrap completion | SSH to monitoring hub; check `systemctl status prometheus grafana-server alertmanager` | 5 min |
| 2.2 | Deploy Prometheus config | Upload [`prometheus.yml`](../prometheus/prometheus.yml) to `/etc/prometheus/`; replace `WEB_SERVER_PLACEHOLDER` and `RDS_ENDPOINT_PLACEHOLDER` | 5 min |
| 2.3 | Deploy alert & recording rules | Upload [`alert.rules.yml`](../prometheus/alert.rules.yml) and [`recording.rules.yml`](../prometheus/recording.rules.yml) to `/etc/prometheus/` | 2 min |
| 2.4 | Deploy CloudWatch Exporter config | Upload [`cloudwatch-exporter.yml`](../exporters/cloudwatch-exporter.yml) to `/etc/cloudwatch_exporter/` | 2 min |
| 2.5 | Deploy Alertmanager config | Upload [`alertmanager.yml`](../prometheus/alertmanager.yml) to `/etc/alertmanager/` | 2 min |
| 2.6 | Reload services | `systemctl reload prometheus alertmanager` | 1 min |
| 2.7 | Verify all targets UP | Prometheus → Status → Targets: all 7 jobs green | 2 min |

#### Phase 3: Grafana Dashboard Deployment (Complete)

| Step | Description | Time |
|------|-------------|------|
| 3.1 | Deploy 6 dashboard JSONs | Upload to `/var/lib/grafana/dashboards/`; Grafana auto-provisions via file watcher | 5 min |
| 3.2 | Verify provisioning | Grafana → Dashboards → "Cloud Sentinel" folder — all 6 dashboards visible | 2 min |
| 3.3 | Change default admin password | Grafana login `admin/admin` → set strong password | 1 min |

#### Phase 4: Validation & Testing (Complete)

| Step | Description | Time |
|------|-------------|------|
| 4.1 | Automated health check | `curl` checks on Prometheus API, Grafana API, Alertmanager API | 2 min |
| 4.2 | iPerf3 network throughput test | 5-test suite from monitoring hub → web server (TCP, UDP, bidirectional, parallel streams, reverse) | 5 min |
| 4.3 | CPU stress test | `stress-ng --cpu 2 --timeout 600s` on web server; verify HighCPUUsage → CriticalCPUUsage alert cascade | 12 min |
| 4.4 | Alert delivery test | Trigger test alert via Prometheus API; verify SES email + SNS delivery | 5 min |

### 3.2 Component-Level Implementation Details

#### 3.2.1 Terraform Root Module

**File:** [`terraform/main.tf`](../terraform/main.tf)

```hcl
terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
  default_tags { tags = var.common_tags }
}
```

**Module Instantiation Order (Dependency Chain):**

1. `module.vpc` — No upstream dependencies; creates network fabric
2. `module.security` — Depends on `module.vpc.vpc_id`; creates IAM roles, SGs, KMS
3. `module.ec2` — Depends on `module.vpc.*_subnet_id` + `module.security.*_sg_id` + `module.security.*_instance_profile_name`
4. `module.rds` — Depends on `module.vpc.private_subnet_id` + `module.security.db_sg_id` + `module.security.kms_key_arn`

**Key Implementation Details:**

- The `flow_log_kms_key_arn` is passed from security module to VPC module, creating a dependency where security → vpc. This is intentional: KMS key must exist before Flow Log S3 bucket can use it.
- All module outputs are fully specified to enable decoupled module evolution.
- `default_tags` on the AWS provider propagates `Project`, `Environment`, `ManagedBy` to all taggable resources.

#### 3.2.2 VPC Module

**File:** [`terraform/modules/vpc/main.tf`](../terraform/modules/vpc/main.tf)

**Resources Created:**
- `aws_vpc` — CIDR `10.0.0.0/16`, DNS hostnames + support enabled
- `aws_subnet` (×2) — Public `10.0.1.0/24`, Private `10.0.2.0/24`; single AZ
- `aws_internet_gateway` — Attached to VPC
- `aws_nat_gateway` + `aws_eip` — In public subnet; private subnet outbound route
- `aws_route_table` (×2) — Public: `0.0.0.0/0 → IGW`; Private: `0.0.0.0/0 → NAT`
- `aws_route_table_association` (×2)
- `aws_s3_bucket` — Flow Logs destination; SSE-KMS, public access blocked, 30-day lifecycle expiration, versioning enabled
- `aws_s3_bucket_public_access_block`
- `aws_flow_log` — `traffic_type = "ALL"`, v5 log format, S3 destination

**Edge Cases Handled:**
- `force_destroy_buckets` variable controls whether S3 bucket can be destroyed with objects (development = true, production = false)
- NAT Gateway is provisioned with a `depends_on` for the Internet Gateway to ensure routing exists

#### 3.2.3 EC2 Module

**File:** [`terraform/modules/ec2/main.tf`](../terraform/modules/ec2/main.tf)

**Resources Created:**
- `data.aws_ami` — Dynamically resolves latest Amazon Linux 2023 AMI
- `aws_key_pair` — From `ssh_public_key` variable
- `aws_instance` (×3):
  - **Bastion:** `t3.micro`, public subnet, `associate_public_ip_address = true`
  - **Monitoring Hub:** `t3.medium`, public subnet, 30 GB gp3 root volume, comprehensive user-data bootstrap
  - **Web Server:** `t3.micro`, private subnet, 10 GB gp3 root volume, minimal user-data bootstrap

**User-Data Bootstrap Logic (Monitoring Hub):**

The [`user-data.sh.tpl`](../terraform/modules/ec2/templates/user-data.sh.tpl) template uses a role-based conditional pattern:

```bash
#!/bin/bash
# Idempotent bootstrap — safe to re-run

# Common: system updates, essential packages
dnf update -y
dnf install -y jq curl wget git stress-ng iperf3

# Role-specific: determined by ${role} template variable
if [ "${role}" = "monitoring" ]; then
  # Download and install Prometheus ${prometheus_version}
  # Download and install Alertmanager ${alertmanager_version}
  # Install Grafana ${grafana_version} from RPM repo
  # Download Node Exporter ${node_exporter_version}
  # Download CloudWatch Exporter ${cloudwatch_exporter_version}
  # Download Blackbox Exporter
  # Create systemd units for all 5 services
  # Enable and start all services
  # Deploy placeholder configs (WEB_SERVER_PLACEHOLDER, RDS_ENDPOINT_PLACEHOLDER)
elif [ "${role}" = "web" ]; then
  # Install and configure Nginx
  # Install Node Exporter
  # Start iPerf3 server on :5201
fi
```

**Instance Identity:**
- Each instance has an IAM instance profile (not static credentials)
- Tags include `Name`, `Role`, `Project`, `Environment`, `ManagedBy`

#### 3.2.4 RDS Module

**File:** [`terraform/modules/rds/main.tf`](../terraform/modules/rds/main.tf)

**Resources Created:**
- `aws_db_subnet_group` — References private subnet
- `aws_db_parameter_group` — MySQL 8.0, custom parameters: `slow_query_log = 1`, `long_query_time = 2`, `log_output = FILE`
- `aws_db_instance` — MySQL 8.0.35, db.t3.micro, 20 GB gp3 (autoscaling to 100 GB), KMS-encrypted, 7-day backup retention, CloudWatch logs export (error, general, slow query), deletion protection (configurable), skip_final_snapshot (configurable)

**Security:**
- `storage_encrypted = true` with KMS CMK from security module
- `publicly_accessible = false`
- DB security group allows inbound 3306 only from web SG and monitoring SG
- Master password marked `sensitive = true`, never displayed in outputs

#### 3.2.5 Security Module

**File:** [`terraform/modules/security/main.tf`](../terraform/modules/security/main.tf)

**IAM Roles (Least Privilege):**

```
Monitoring Hub Role:
  └── Policy: monitoring-hub-policy
       ├── cloudwatch:GetMetricData, GetMetricStatistics, ListMetrics
       ├── rds:DescribeDBInstances
       ├── ec2:DescribeInstances, DescribeRegions
       ├── guardduty:GetFindings, ListFindings
       ├── sns:Publish (resource: specific topic ARN)
       └── ses:SendEmail, SendRawEmail

Web Server Role:
  └── Policy: web-server-policy
       ├── cloudwatch:PutMetricData
       └── logs:CreateLogGroup, CreateLogStream, PutLogEvents
```

**Security Groups (Tiered Design):**

| SG Name | Inbound Rules | Purpose |
|---------|--------------|---------|
| `bastion-sg` | SSH :22 from `allowed_ssh_cidrs` | SSH jump box access |
| `monitoring-sg` | SSH :22 from bastion SG; Grafana :3000, Prometheus :9090 from `allowed_grafana_cidrs` | Monitoring UI access |
| `web-sg` | SSH :22 from bastion SG; Node Exporter :9100 from monitoring SG; HTTP :80, iPerf3 :5201 from monitoring SG | Application + metrics |
| `db-sg` | MySQL :3306 from web SG + monitoring SG | Database access |

**Other Resources:**
- `aws_kms_key` — Symmetric CMK with rotation enabled; used for RDS, S3, SNS
- `aws_guardduty_detector` — Region-level; 15-min finding publishing frequency
- `aws_sns_topic` — KMS-encrypted; alert notification target
- `aws_iam_instance_profile` (×2) — Attached to monitoring hub and web server respectively

#### 3.2.6 Prometheus Configuration

**File:** [`prometheus/prometheus.yml`](../prometheus/prometheus.yml)

**Global Settings:**
- `scrape_interval: 15s` — Default for all jobs unless overridden
- `scrape_timeout: 10s` — Must be < scrape_interval
- `evaluation_interval: 15s` — Alert rule evaluation frequency
- `external_labels`: `environment`, `region`, `project` — Attached to every time-series

**7 Scrape Jobs:**

| Job Name | Interval | Target | Metrics Path |
|----------|----------|--------|-------------|
| `prometheus` | 15s | `localhost:9090` | `/metrics` |
| `node_exporter_monitoring` | 15s | `localhost:9100` | `/metrics` |
| `node_exporter_web` | 15s | `WEB_SERVER_PLACEHOLDER:9100` | `/metrics` |
| `cloudwatch_exporter` | 60s | `localhost:9106` | `/metrics` |
| `nginx` | 30s | `WEB_SERVER_PLACEHOLDER:9113` | `/metrics` |
| `blackbox_http` | 30s | `http://WEB_SERVER_PLACEHOLDER:80` | `/probe` |
| `blackbox_tcp` | 30s | `RDS_ENDPOINT_PLACEHOLDER:3306` | `/probe` |

**Placeholder Replacement:**
- `WEB_SERVER_PLACEHOLDER` → Web server private IP (from Terraform output `web_private_ip`)
- `RDS_ENDPOINT_PLACEHOLDER` → RDS endpoint (from Terraform output `rds_endpoint`)
- Replacement performed by Ansible playbook during post-provisioning or manually via `sed`

**Relabeling for Blackbox Exporter:**
- `__address__` is moved to `__param_target` (the probe target)
- `__param_target` is copied to `instance` label
- `__address__` is replaced with `localhost:9115` (the Blackbox Exporter itself)

#### 3.2.7 Alert Rules

**File:** [`prometheus/alert.rules.yml`](../prometheus/alert.rules.yml)

**20 Rules Across 5 Groups:**

```
groups:
├── host_alerts (7 rules, interval: 30s)
│   ├── HighCPUUsage           — CPU > 80%, 5m, warning
│   ├── CriticalCPUUsage       — CPU > 95%, 2m, critical
│   ├── HighMemoryUsage        — Mem > 85%, 5m, warning
│   ├── CriticalMemoryUsage    — Mem > 95%, 2m, critical
│   ├── HighDiskUsage          — Disk > 85%, 5m, warning
│   ├── CriticalDiskUsage      — Disk > 92%, 2m, critical
│   └── HighDiskIO             — IO util > 80%, 10m, warning
│
├── network_alerts (3 rules, interval: 30s)
│   ├── NetworkReceiveErrors   — RX errs > 0.1/s, 5m, warning
│   ├── NetworkTransmitErrors  — TX errs > 0.1/s, 5m, warning
│   └── NetworkBandwidthSaturation — BW > 80% of 1 Gbps, 5m, warning
│
├── service_alerts (5 rules, interval: 30s)
│   ├── InstanceDown           — up == 0, 2m, critical
│   ├── PrometheusScrapeFailure — Prometheus self-scrape down, 1m, critical
│   ├── NodeExporterDown       — Node Exporter unreachable, 2m, warning
│   ├── WebServerDown          — HTTP probe fails, 2m, critical
│   └── RDSConnectivityFailure — TCP probe to RDS fails, 2m, critical
│
├── rds_alerts (6 rules, interval: 30s)
│   ├── RDSHighCPU             — RDS CPU > 80%, 5m, warning
│   ├── RDSLowStorage          — Free storage < 5 GB, 5m, warning
│   ├── RDSCriticalLowStorage  — Free storage < 2 GB, 2m, critical
│   ├── RDSHighConnections     — Connections > 80% of max, 5m, warning
│   ├── RDSHighReadLatency     — Read latency > 0.1s, 5m, warning
│   └── RDSHighWriteLatency    — Write latency > 0.1s, 5m, warning
│
└── prometheus_alerts (3 rules, interval: 30s)
    ├── PrometheusHighMemory   — Prometheus mem > 2 GB, 5m, warning
    ├── PrometheusRuleEvaluationSlow — Eval time > 10s, 5m, warning
    └── AlertmanagerDown       — Alertmanager unreachable, 1m, critical
```

**Key Algorithm: CPU Utilization Calculation**

The PromQL expression for CPU usage uses the `rate()` function over a 5-minute window, filtering for `mode="idle"` and subtracting from 100:

```
100 - (avg by (instance, host) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)
```

This approach is preferred over `node_cpu_seconds_total{mode!="idle"}` because it avoids double-counting CPU states and correctly handles multi-core systems.

**Inhibition Logic (in Alertmanager):**

```
CriticalCPUUsage    ──suppresses──▶ HighCPUUsage         (same instance)
CriticalMemoryUsage ──suppresses──▶ HighMemoryUsage      (same instance)
InstanceDown        ──suppresses──▶ ALL other alerts     (same instance)
```

#### 3.2.8 Alertmanager Configuration

**File:** [`prometheus/alertmanager.yml`](../prometheus/alertmanager.yml)

**Routing Tree:**

```
root (receiver: email-alerts)
├── match: severity=critical
│   └── receiver: critical-alerts
│       ├── group_wait: 10s (immediate notification)
│       ├── group_interval: 2m
│       ├── repeat_interval: 1h
│       └── channels: SES email + SNS
├── match: severity=warning
│   └── receiver: email-alerts
│       ├── group_interval: 10m
│       └── repeat_interval: 4h
├── match: category=database
│   └── receiver: email-alerts (group_interval: 5m)
└── match: category=network
    └── receiver: email-alerts (group_interval: 5m)
```

**Grouping:** Alerts are grouped by `alertname`, `severity`, `category`. This means if both `HighCPUUsage` (warning) and `CriticalCPUUsage` (critical) fire simultaneously, they are delivered in separate notification groups.

**SES SMTP Configuration:**
- Smarthost: `email-smtp.us-east-1.amazonaws.com:587`
- Requires SMTP credentials (generated via AWS SES Console → SMTP Settings)
- TLS enforced (`smtp_require_tls: true`)

#### 3.2.9 Grafana Dashboards

Six dashboards, all auto-provisioned under the "Cloud Sentinel" folder:

| # | Dashboard | UID | Panels | Key Metrics Displayed |
|---|-----------|-----|--------|----------------------|
| 1 | Home / Summary | `home-summary` | 9 | Overall health, active alerts, avg CPU/memory, network bandwidth, RDS connections, firing alerts table |
| 2 | Network Performance | `network-performance` | 8 | Bandwidth (Mbps), throughput (Bps), packets/sec, errors, drops, TCP retrans, established conns, probe latency |
| 3 | EC2 Host Metrics | `ec2-host-metrics` | 9 | CPU %, memory %/GB, disk %/I/O, system load, file descriptors, uptime, context switches |
| 4 | RDS Metrics | `rds-metrics` | 8 | RDS CPU, connections, free storage/memory (GB), read/write latency, IOPS, disk queue depth, CPU credit balance |
| 5 | Security Overview | `security-overview` | 10 | Network/security alert counts, critical alerts, down targets, hosts with net errors, packet drops, TIME_WAIT, connections |
| 6 | Alerting Overview | `alerting-overview` | 10 | Firing counts by severity/category, timeline, alerts table |

### 3.3 Integration Points

#### Internal Integrations

| From | To | Protocol | Auth | Data |
|------|----|----------|------|------|
| Prometheus | Node Exporter (Web + Hub) | HTTP | None (SG-restricted) | `/metrics` endpoint |
| Prometheus | CloudWatch Exporter | HTTP | None (localhost) | `/metrics` endpoint |
| Prometheus | Blackbox Exporter | HTTP | None (localhost) | `/probe` endpoint |
| Prometheus | Alertmanager | HTTP | None (localhost) | Alert push via API v2 |
| Grafana | Prometheus | HTTP | None (SG-restricted) | PromQL queries via API |
| Alertmanager | AWS SES | SMTP (TLS) | SMTP credentials | Email notification |
| Alertmanager | AWS SNS | AWS API | IAM role (SigV4) | Publish to topic |
| Monitoring Hub | Web Server | HTTP/TCP | None (SG-restricted) | Scrape metrics, health probes |
| Bastion | Monitoring Hub, Web Server | SSH | Key pair | Interactive access |

#### External Integrations

| From | To | Protocol | Auth | Purpose |
|------|----|----------|------|---------|
| CloudWatch Exporter | AWS CloudWatch API | HTTPS | IAM instance profile | Fetch RDS/EC2 CloudWatch metrics |
| Prometheus | AWS GuardDuty API | HTTPS | IAM instance profile | Poll GuardDuty findings |
| Web Server | Internet (via NAT) | HTTPS | None | `dnf` package updates |
| RDS | AWS CloudWatch Logs | AWS API | IAM role | Export error/general/slow query logs |
| Operator Browser | Grafana (:3000) | HTTPS | Username/password | Dashboard access |
| Operator Browser | Prometheus (:9090) | HTTPS | None (CIDR-restricted) | Direct query UI access |

### 3.4 Code Organization & Naming Conventions

#### Repository Structure

```
aws-cloud-sentinel/
├── terraform/                    # Infrastructure as Code
│   ├── main.tf                   # Root module: provider, module wiring
│   ├── variables.tf              # 30+ input variables with types, defaults, validation
│   ├── outputs.tf                # 15 outputs: URLs, IPs, ARNs, commands
│   ├── terraform.tfvars.example  # Template for operator-specific values
│   └── modules/                  # Reusable, composable modules
│       ├── vpc/                  # Networking (VPC, subnets, gateways, Flow Logs)
│       ├── ec2/                  # Compute (instances, key pair, user-data)
│       ├── rds/                  # Database (MySQL 8.0, parameter group)
│       └── security/             # IAM, SGs, KMS, GuardDuty, SNS
├── prometheus/                   # Observability configuration
│   ├── prometheus.yml            # Scrape configs, rule file references
│   ├── alert.rules.yml           # 20 alert rules across 5 groups
│   ├── recording.rules.yml       # 15 pre-computed aggregation rules
│   └── alertmanager.yml          # Routing tree, inhibition, SES/SNS receivers
├── grafana/                      # Visualization
│   ├── provisioning/             # Auto-provisioning configs
│   │   ├── datasources/prometheus.yml
│   │   └── dashboards/dashboard-provider.yml
│   └── dashboards/               # 6 dashboard JSON models
├── exporters/                    # Exporter configurations
│   └── cloudwatch-exporter.yml   # RDS + EC2 CloudWatch metric mappings
├── scripts/                      # Validation & testing
│   ├── iperf3-test.sh            # 5-test network throughput suite
│   └── fis-experiment.json       # AWS FIS CPU stress experiment
├── docs/                         # Documentation
│   ├── architecture.md           # System architecture with Mermaid diagrams
│   ├── deployment-guide.md       # Step-by-step provisioning walkthrough
│   ├── operational-runbook.md    # Alert response, incident scenarios
│   ├── methodology.md            # IaC, observability, security methodologies
│   ├── feature-plan.md           # AIOps roadmap (18 features, 3 horizons)
│   └── implementation.md         # This document
├── aiops/                        # AIOps components (Horizon 1-3)
├── index.html                    # Landing page
├── css/                          # Landing page styles
├── js/                           # Landing page scripts
└── README.md                     # Project overview, quickstart
```

#### Naming Conventions

| Context | Convention | Examples |
|---------|-----------|----------|
| **Terraform resources** | `{project}-{component}-{qualifier}` | `aws-cloud-sentinel-vpc`, `aws-cloud-sentinel-monitoring-hub` |
| **Terraform variables** | `snake_case` with type-specific prefixes | `monitoring_instance_type`, `allowed_ssh_cidrs`, `enable_guardduty` |
| **Terraform outputs** | `snake_case`, descriptive | `grafana_url`, `bastion_public_ip`, `ssh_bastion_command` |
| **Prometheus job names** | `snake_case`, `{source}_{target}` | `node_exporter_web`, `blackbox_http` |
| **Alert names** | `PascalCase`, descriptive | `CriticalCPUUsage`, `RDSHighConnections` |
| **Alert labels** | `lowercase` | `severity: critical`, `category: database` |
| **Grafana dashboard UIDs** | `kebab-case` | `home-summary`, `network-performance` |
| **Dashboard panel titles** | Title Case, human-readable | "CPU Utilization", "Network Throughput (Mbps)" |
| **Recording rules** | `{level}:{metric}:{aggregation}` | `instance:node_cpu_utilization:avg5m` |
| **Security groups** | `{project}-{tier}-sg` | `aws-cloud-sentinel-monitoring-sg` |
| **IAM roles** | `{project}-{purpose}-role` | `aws-cloud-sentinel-monitoring-role` |
| **S3 buckets** | `{project}-{purpose}-{account-id}` | `aws-cloud-sentinel-flow-logs-123456789012` |

### 3.5 Configuration Management

#### Environment-Specific Behavior

| Parameter | Development | Production | Controlled By |
|-----------|-------------|------------|---------------|
| `force_destroy_buckets` | `true` | `false` | `terraform.tfvars` |
| `skip_final_snapshot` | `true` | `false` | `terraform.tfvars` |
| `deletion_protection` | `false` | `true` | `terraform.tfvars` |
| `backup_retention_period` | 0 | 7 (days) | `terraform.tfvars` |
| `enable_guardduty` | `false` (cost) | `true` | `terraform.tfvars` |
| `flow_log_retention_days` | 7 | 30 | `terraform.tfvars` |
| `instance_type` (monitoring) | `t3.small` | `t3.medium` | `terraform.tfvars` |
| SES sandbox mode | Yes (verified identities only) | Production access requested | AWS account setting |

#### Sensitive Variable Handling

All sensitive values are:
- Declared with `sensitive = true` in [`variables.tf`](../terraform/variables.tf)
- Supplied via `terraform.tfvars` (excluded from Git via `.gitignore`)
- Never displayed in `terraform output` or `terraform plan` output (redacted)
- Stored encrypted in Terraform state

Sensitive variables:
- `ssh_public_key` — Though technically not secret, treated as sensitive to avoid accidental exposure
- `db_password` — RDS master password
- `ses_sender_email`, `alert_email` — Email addresses (PII)

---

## 4. Testing Strategy

### 4.1 Testing Approach by Level

#### Unit Testing

| Component | Framework | What Is Tested |
|-----------|-----------|---------------|
| Terraform modules | `terraform validate` + `terraform plan` | Syntax correctness, resource dependency graph, variable type validation |
| Prometheus config | `promtool check config` | YAML syntax, scrape config validity, rule file syntax |
| Alert rules | `promtool test rules` | PromQL expression correctness, alert firing conditions |
| Alertmanager config | `amtool check-config` | YAML syntax, routing tree validity, receiver completeness |

**Commands:**

```bash
# Terraform validation
cd terraform && terraform validate && terraform fmt -check -recursive

# Prometheus config validation
promtool check config prometheus/prometheus.yml
promtool check rules prometheus/alert.rules.yml
promtool check rules prometheus/recording.rules.yml

# Alertmanager config validation
amtool check-config prometheus/alertmanager.yml
```

#### Integration Testing

| Test Case | Method | Expected Result |
|-----------|--------|-----------------|
| All Prometheus targets UP | `curl http://<monitoring-ip>:9090/api/v1/targets \| jq '.data.activeTargets[].health'` | All return `"up"` |
| Grafana dashboards provisioned | `curl -u admin:<pass> http://<monitoring-ip>:3000/api/search?folder=Cloud%20Sentinel` | Returns 6 dashboards |
| Alertmanager API healthy | `curl http://<monitoring-ip>:9093/api/v2/status` | Returns `200 OK` with cluster status |
| Nginx serves content | `curl http://<web-private-ip>:80` | Returns HTML content |
| RDS connectivity | `mysql -h <rds-endpoint> -u admin -p<password> -e "SELECT 1"` | Returns `1` |
| Node Exporter metrics | `curl http://<web-private-ip>:9100/metrics \| grep node_cpu` | Returns CPU metric lines |
| Blackbox HTTP probe | `curl http://<monitoring-ip>:9115/probe?target=http://<web-ip>:80&module=http_2xx` | `probe_success 1` |
| Blackbox TCP probe | `curl http://<monitoring-ip>:9115/probe?target=<rds-endpoint>:3306&module=tcp_connect` | `probe_success 1` |

#### System Testing (End-to-End)

| Test Scenario | Steps | Validation |
|---------------|-------|------------|
| **Full deployment workflow** | Clone → `terraform init` → `terraform plan` → `terraform apply` → deploy configs → verify | All 25 resources created, all targets UP, all dashboards visible |
| **Alert cascade: CPU stress** | 1. Start `stress-ng --cpu 2` on web server<br>2. Wait 5 min<br>3. Stop stress-ng<br>4. Wait 2 min | HighCPUUsage fires after 5 min → CriticalCPUUsage after 2 min → both resolve after stress stops |
| **Alert cascade: Instance down** | 1. `systemctl stop node_exporter` on web server<br>2. Wait 2 min<br>3. `systemctl start node_exporter` | NodeExporterDown fires after 2 min → resolves after restart |
| **Network throughput baseline** | Run [`iperf3-test.sh`](../scripts/iperf3-test.sh) from monitoring hub to web server | TCP throughput within expected range for t3 instance networking (~1-5 Gbps burst) |
| **Dashboard data accuracy** | Compare Grafana panel values with direct PromQL queries | Values match within scrape interval tolerance |
| **GuardDuty findings generation** | Simulate suspicious activity (SSH brute force from unauthorized IP) | Finding appears in GuardDuty console within 15 min; Security dashboard reflects it |

#### Acceptance Testing (User Acceptance Criteria)

| UAC # | Criteria | Pass Condition |
|-------|----------|---------------|
| UAC-1 | Operator can deploy full stack in ≤ 60 minutes | Time from `git clone` to all targets UP ≤ 60 min |
| UAC-2 | All 6 Grafana dashboards render data within 30s of login | Each dashboard shows non-empty data within 30s |
| UAC-3 | Critical alert delivers email within 2 min of condition | SES email arrives within 2 min of `for:` duration |
| UAC-4 | Warning alert is batched (not immediate) | Warning notification arrives after `group_wait` + `group_interval` |
| UAC-5 | InstanceDown inhibits all other alerts for same instance | Only InstanceDown alert received when both CPU and down conditions exist |
| UAC-6 | All infrastructure is encrypted at rest | Verify: RDS `storage_encrypted=true`, EBS `encrypted=true`, S3 `SSE-KMS`, SNS `KmsMasterKeyId` set |
| UAC-7 | No static credentials on any EC2 instance | `curl http://169.254.169.254/latest/meta-data/iam/security-credentials/` returns role name, not static keys |
| UAC-8 | VPC Flow Logs are delivered to S3 | Log objects appear in S3 bucket within 10 min of traffic generation |

### 4.2 Test Environment Setup

**Required Test Environment:**

```
Test VPC (isolated from production)
├── Public Subnet
│   ├── Bastion Host (t3.micro)
│   └── Monitoring Hub (t3.medium)
└── Private Subnet
    ├── Web Server (t3.micro)
    └── RDS MySQL (db.t3.micro)
```

**Setup Procedure:**

1. Configure separate `terraform.tfvars` with unique `project_name` (e.g., `aws-cloud-sentinel-test`)
2. Use different CIDR range (e.g., `10.1.0.0/16`) to avoid overlap with production
3. Set `force_destroy_buckets = true`, `skip_final_snapshot = true`, `deletion_protection = false`
4. Run `terraform apply` in test workspace
5. Execute test suites
6. Run `terraform destroy` after testing

**Test Data Requirements:**
- SES-verified test email addresses (separate from production)
- Test SSH key pair (separate from production)
- Synthetic load generation (stress-ng, iPerf3)
- Known-bad GuardDuty scenarios (optional — may incur findings)

### 4.3 Performance & Load Testing

#### Prometheus TSDB Performance

| Test | Method | Threshold |
|------|--------|-----------|
| Scrape duration | `scrape_duration_seconds` metric per job | < 8s (must be < `scrape_timeout: 10s`) |
| Rule evaluation time | `prometheus_rule_evaluation_duration_seconds` | < 10s per group |
| Query latency (dashboard) | `curl -w "%{time_total}"` on dashboard PromQL queries | < 2s for recording-rule-backed queries |
| Memory usage | `node_memory_MemAvailable_bytes` on monitoring hub | > 500 MB available (from 4 GB total) |
| TSDB compaction | `prometheus_tsdb_compaction_duration_seconds` | < 30s per compaction cycle |

#### Network Throughput Testing

The [`iperf3-test.sh`](../scripts/iperf3-test.sh) script executes a 5-test suite:

```
Test 1: TCP throughput (default, 10s)       — Baseline single-stream performance
Test 2: TCP reverse direction (10s)         — Asymmetric routing validation
Test 3: TCP 4 parallel streams (10s)        — Multi-stream throughput
Test 4: TCP bidirectional (10s)             — Full-duplex capacity
Test 5: UDP throughput with bandwidth target — Packet loss at saturation
```

**Expected Performance (t3 instance networking, up to 5 Gbps burst):**

| Test | Expected Range | Alert if |
|------|---------------|----------|
| Single-stream TCP | 500 Mbps – 2 Gbps | < 100 Mbps |
| 4 parallel streams | 1 – 4 Gbps | < 500 Mbps |
| UDP (target 100 Mbps) | Packet loss < 1% | Packet loss > 5% |

#### Alert Pipeline Load Test

| Test | Method | Threshold |
|------|--------|-----------|
| Alert storm handling | Trigger 20 alerts simultaneously (all rules) | Alertmanager processes all within 10s; no dropped alerts; inhibition rules applied |
| SES delivery rate | Verify 20 email deliveries | All delivered within 1 min (SES rate limit: 14 emails/second for sandbox) |

### 4.4 Security Testing

| Test | Method | Frequency |
|------|--------|-----------|
| **IAM policy simulation** | `aws iam simulate-principal-policy` for each role | Per deployment |
| **Security group audit** | Verify no 0.0.0.0/0 rules except Grafana/Prometheus/SSH | Per deployment |
| **Encryption verification** | `aws rds describe-db-instances --query 'DBInstances[0].StorageEncrypted'`, `aws ec2 describe-volumes --query 'Volumes[].Encrypted'` | Per deployment |
| **GuardDuty enablement** | `aws guardduty list-detectors` — must return non-empty | Per deployment |
| **S3 public access** | `aws s3api get-public-access-block`, `aws s3api get-bucket-policy-status` | Per deployment |
| **SSH key exposure** | Verify private key permissions are `0600`; key never committed to repo | Pre-commit hook |
| **Sensitive variable leakage** | `terraform plan` output must redact `db_password` | Per `terraform plan` |
| **Flow Log delivery** | Verify log objects present in S3 after 10 min | Daily automated check |

### 4.5 Automation Framework

| Layer | Tool | Scope |
|-------|------|-------|
| IaC validation | `terraform validate`, `terraform fmt`, `tflint` | Pre-commit / CI |
| Prometheus config | `promtool check config`, `promtool test rules` | Pre-commit / CI |
| Alertmanager config | `amtool check-config` | Pre-commit / CI |
| Integration tests | Custom bash script using `curl` + `jq` | Post-deployment |
| System tests | Manual or semi-automated via SSH commands | Post-deployment |
| Dashboard validation | `curl` Grafana API to verify dashboard count, panel data | Post-deployment |
| Continuous validation | Prometheus `up` metric alert (InstanceDown) | Always-on |

---

## 5. Deployment & Rollback Plan

### 5.1 Infrastructure Provisioning Strategy

**Deployment Model:** Manual, declarative provisioning via Terraform from operator workstation.

**CI/CD Pipeline (v1.0 — Out of Scope, Planned for Horizon 2):**

Future state (referenced in [feature-plan.md](feature-plan.md) F-07, F-08):
- GitHub Actions / GitLab CI triggers on merge to `main`
- `terraform plan` runs automatically, output posted as PR comment
- `terraform apply` requires manual approval gate
- Post-apply: integration test suite runs automatically
- Drift detection: scheduled weekly `terraform plan` against live state

**Containerization (v1.0 — Not Applicable):**

All services run as bare-metal processes on Amazon Linux 2023, managed by systemd. Containerization (Docker/Podman) is not used in v1.0 to minimize complexity for SME operators. This may change in Horizon 2 with the introduction of the AIOps Inference Engine (Python/Flask container).

**Release Strategy:**

- **Single-environment deployment** — v1.0 targets a single AWS account, single region deployment
- **Blue-green / Canary** — Not applicable for static monitoring infrastructure
- **Immutable infrastructure** — Configuration changes require re-running Ansible (not instance recreation); infrastructure changes require `terraform apply`

### 5.2 Pre-Deployment Checklist

#### Before Initial Deployment

- [ ] All prerequisites installed and at correct versions (Terraform ≥ 1.5.0, AWS CLI ≥ 2.0, Git, jq, SSH)
- [ ] AWS CLI configured with valid credentials (`aws sts get-caller-identity` succeeds)
- [ ] AWS account has necessary service quotas (EC2: 3+ instances, RDS: 1+ instance, VPC: 1+, EIP: 1+)
- [ ] SES emails verified for both sender and recipient
- [ ] SSH key pair generated (`~/.ssh/aws-cloud-sentinel`)
- [ ] `terraform.tfvars` populated with all required values
- [ ] `allowed_ssh_cidrs` and `allowed_grafana_cidrs` correctly set to operator IP(s)
- [ ] `terraform validate` passes
- [ ] `terraform plan` reviewed and shows expected ~25 resources

#### Before Configuration Deployment

- [ ] EC2 bootstrap completed (all systemd services active on monitoring hub: `prometheus`, `grafana-server`, `alertmanager`, `node_exporter`, `cloudwatch_exporter`)
- [ ] Bastion SSH connectivity verified (`terraform output ssh_bastion_command`)
- [ ] Terraform outputs captured (`web_private_ip`, `rds_endpoint`)
- [ ] Monitoring hub has network connectivity to web server private IP on ports 9100, 80, 5201
- [ ] Monitoring hub has network connectivity to RDS endpoint on port 3306

#### Before Production Use

- [ ] All 7 Prometheus targets show **UP** state
- [ ] All 6 Grafana dashboards visible under "Cloud Sentinel" folder
- [ ] Test alert delivered via SES successfully
- [ ] Grafana admin password changed from default
- [ ] `skip_final_snapshot = false`, `deletion_protection = true` (production only)
- [ ] Remote Terraform state backend configured (S3 + DynamoDB) for team use
- [ ] Documentation URLs in alert annotations point to correct runbook location

### 5.3 Step-by-Step Deployment Instructions

For complete, beginner-friendly instructions, refer to [`deployment-guide.md`](deployment-guide.md). Below is the condensed operational procedure:

#### Stage 1: Infrastructure Provisioning (~15 min)

```bash
# 1. Clone and configure
git clone https://github.com/your-org/aws-cloud-sentinel.git
cd aws-cloud-sentinel
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
# Edit terraform.tfvars with your values

# 2. Provision
cd terraform
terraform init
terraform plan          # Review the plan carefully
terraform apply -auto-approve

# 3. Capture outputs
terraform output grafana_url
terraform output prometheus_url
terraform output bastion_public_ip
terraform output web_private_ip
terraform output rds_endpoint
```

#### Stage 2: Monitoring Stack Configuration (~10 min)

```bash
# 1. SSH to monitoring hub via bastion
ssh -i ~/.ssh/aws-cloud-sentinel -J ec2-user@<bastion-ip> ec2-user@<monitoring-ip>

# 2. Verify bootstrap
systemctl status prometheus grafana-server alertmanager node_exporter cloudwatch_exporter

# 3. Copy configuration files (or use Ansible)
# Replace placeholders in prometheus.yml:
#   WEB_SERVER_PLACEHOLDER → <web_private_ip>
#   RDS_ENDPOINT_PLACEHOLDER → <rds_endpoint>
sudo cp prometheus.yml /etc/prometheus/
sudo cp alert.rules.yml /etc/prometheus/
sudo cp recording.rules.yml /etc/prometheus/
sudo cp alertmanager.yml /etc/alertmanager/
sudo cp cloudwatch-exporter.yml /etc/cloudwatch_exporter/

# 4. Reload services
sudo systemctl reload prometheus
sudo systemctl reload alertmanager

# 5. Verify targets
curl -s http://localhost:9090/api/v1/targets | jq '.data.activeTargets[] | {job: .labels.job, health: .health}'
```

#### Stage 3: Grafana Dashboard Deployment (~5 min)

```bash
# 1. Copy dashboard JSONs
sudo cp grafana/dashboards/*.json /var/lib/grafana/dashboards/

# 2. Verify provisioning (Grafana auto-loads within 10s)
curl -s -u admin:admin http://localhost:3000/api/search | jq '.[].title'
```

#### Stage 4: Validation (~15 min)

```bash
# 1. Health check
curl -s http://localhost:9090/api/v1/query?query=up | jq '.data.result[] | {instance: .metric.instance, up: .value[1]}'

# 2. iPerf3 test (from monitoring hub)
iperf3 -c <web_private_ip> -t 10

# 3. CPU stress test (on web server via bastion)
ssh -J ec2-user@<bastion-ip> ec2-user@<web_private_ip>
sudo stress-ng --cpu 2 --timeout 600s
# Observe HighCPUUsage alert firing after 5 min in Grafana Alerting Overview dashboard

# 4. Test alert delivery
# Use Prometheus API to trigger a test alert or temporarily stop node_exporter on web server
```

### 5.4 Rollback Procedures

#### Rollback Criteria

Trigger rollback if any of the following occur during or immediately after deployment:

| Condition | Severity | Action |
|-----------|----------|--------|
| `terraform apply` fails with unrecoverable error | Critical | Destroy partial resources, fix configuration, re-apply |
| Monitoring hub bootstrap fails (services not running) | Critical | Investigate user-data logs; if unrecoverable, `terraform destroy` and re-provision |
| More than 2 Prometheus targets show DOWN | High | Check network/SG configuration; if config error, fix and re-apply |
| Grafana dashboards fail to provision (0 dashboards visible) | Medium | Check file permissions and provisioning config; re-copy dashboard JSONs |
| Alertmanager fails to route test alert | Medium | Verify SES credentials, SMTP endpoint, security group egress rules |
| RDS instance unreachable from web server | High | Verify security group rules, subnet routing, RDS instance status |

#### Full Rollback (Complete Teardown)

```bash
cd terraform
terraform destroy -auto-approve
# Destroys all ~25 AWS resources in 5-8 minutes
```

**Important:**
- If `deletion_protection = true` on RDS, disable it first: `aws rds modify-db-instance --db-instance-identifier aws-cloud-sentinel-db --no-deletion-protection`
- If `force_destroy_buckets = false`, manually empty the Flow Logs S3 bucket before destroy
- The KMS key is scheduled for deletion (7-day waiting period) rather than immediately deleted

#### Partial Rollback (Targeted Resource Recreation)

```bash
# Recreate only the monitoring hub (preserves VPC, RDS, web server)
terraform destroy -target=module.ec2.aws_instance.monitoring_hub
terraform apply -target=module.ec2.aws_instance.monitoring_hub

# Recreate only RDS (preserves VPC, EC2 instances)
# WARNING: Data loss unless snapshot is restored
terraform destroy -target=module.rds.aws_db_instance.this
terraform apply -target=module.rds.aws_db_instance.this
```

#### Configuration Rollback

Prometheus, Alertmanager, and Grafana configurations are file-based. Rollback is achieved by restoring previous versions:

```bash
# If configuration change breaks metric collection:
# 1. Restore previous prometheus.yml from backup
sudo cp /etc/prometheus/prometheus.yml.backup /etc/prometheus/prometheus.yml

# 2. Validate
promtool check config /etc/prometheus/prometheus.yml

# 3. Reload
sudo systemctl reload prometheus

# 4. Verify all targets UP
curl -s http://localhost:9090/api/v1/targets | jq '.data.activeTargets[].health'
```

#### State Recovery

If Terraform state is corrupted or lost:

```bash
# If using S3 backend with versioning:
# 1. Retrieve previous state version from S3 bucket
aws s3api get-object --bucket aws-cloud-sentinel-tfstate \
  --key terraform.tfstate --version-id <version-id> terraform.tfstate

# 2. If state is completely lost, import existing resources:
terraform import module.vpc.aws_vpc.this <vpc-id>
terraform import module.ec2.aws_instance.monitoring_hub <instance-id>
# ... (import all 25 resources)
# This is a last resort — always use remote state with versioning
```

---

## 6. Monitoring, Logging & Alerts

### 6.1 Key Metrics & KPIs

#### Golden Signals (Google SRE)

| Signal | Metric | Source | Dashboard |
|--------|--------|--------|-----------|
| **Latency** | `probe_duration_seconds` (HTTP probe), `aws_rds_read_latency_average` / `aws_rds_write_latency_average` | Blackbox Exporter, CloudWatch Exporter | Network Performance, RDS Metrics |
| **Traffic** | `node_network_receive_bytes_total` rate, `node_network_transmit_bytes_total` rate, HTTP request rate (Nginx) | Node Exporter, Nginx Exporter | Network Performance |
| **Errors** | `node_network_receive_errs_total` rate, `node_network_transmit_errs_total` rate, `probe_success == 0` | Node Exporter, Blackbox Exporter | Security Overview |
| **Saturation** | CPU utilization %, memory utilization %, disk utilization %, `aws_rds_database_connections_average` | Node Exporter, CloudWatch Exporter | EC2 Host Metrics, RDS Metrics |

#### System-Level KPIs

| KPI | Calculation | Target | Alert Threshold |
|-----|-------------|--------|-----------------|
| CPU Utilization | `100 - (rate(node_cpu_seconds_total{mode="idle"}[5m]) * 100)` | < 60% avg | Warning > 80%, Critical > 95% |
| Memory Utilization | `(1 - (MemAvailable / MemTotal)) * 100` | < 70% avg | Warning > 85%, Critical > 95% |
| Disk Utilization (root) | `(1 - (filesystem_avail / filesystem_size)) * 100` | < 70% | Warning > 85%, Critical > 92% |
| Network Bandwidth | `rate(node_network_receive_bytes_total[5m]) * 8 / 1e9` (Gbps) | < 50% of link capacity | Warning > 80% of 1 Gbps |
| RDS CPU | `aws_rds_cpuutilization_average` | < 50% | Warning > 80% |
| RDS Free Storage | `aws_rds_free_storage_space_average` | > 10 GB | Warning < 5 GB, Critical < 2 GB |
| Instance Availability | `up` (1 = up, 0 = down) | 1.0 | 0 for 2 min → Critical |
| HTTP Probe Success | `probe_success{job="blackbox_http"}` | 1.0 | 0 for 2 min → Critical |

#### Prometheus Self-Monitoring KPIs

| KPI | Metric | Target |
|-----|--------|--------|
| Scrape duration | `scrape_duration_seconds` per job | < 8s (scrape_timeout - 2s buffer) |
| Rule evaluation duration | `prometheus_rule_evaluation_duration_seconds` | < 10s |
| TSDB compaction duration | `prometheus_tsdb_compaction_duration_seconds` | < 30s |
| Active time-series count | `prometheus_tsdb_head_series` | < 2,000 (current ~1,050) |
| Prometheus memory usage | `process_resident_memory_bytes{job="prometheus"}` | < 2 GB (alert at 2 GB) |
| Samples ingested rate | `rate(prometheus_tsdb_head_samples_appended_total[5m])` | < 10,000/s (current ~70/s) |

### 6.2 Logging Standards

#### What to Log

| Component | Log Types | Log Location | Format |
|-----------|-----------|-------------|--------|
| **Prometheus** | Startup, configuration reload, rule evaluation errors, scrape errors, TSDB compaction | `journalctl -u prometheus` | Structured (logfmt) |
| **Alertmanager** | Alert receipt, notification dispatch, SMTP errors, inhibition application | `journalctl -u alertmanager` | Structured (logfmt) |
| **Grafana** | Login attempts, dashboard loads, query errors, datasource connectivity | `/var/log/grafana/grafana.log` | Structured (logfmt) |
| **Node Exporter** | Startup, collection errors | `journalctl -u node_exporter` | Minimal (errors only) |
| **CloudWatch Exporter** | API call latency, throttling errors | `journalctl -u cloudwatch_exporter` | Structured |
| **Nginx (Web Server)** | Access log, error log | `/var/log/nginx/access.log`, `/var/log/nginx/error.log` | Combined (access), free-form (error) |
| **RDS** | Error log, general log, slow query log | CloudWatch Logs (exported) | MySQL native |
| **VPC Flow Logs** | All network traffic metadata | S3 bucket (GZIP compressed) | AWS v5 log format |
| **GuardDuty** | Threat findings | GuardDuty console / EventBridge | JSON |
| **System (all EC2)** | Kernel messages, SSH logins, sudo commands | `/var/log/messages`, `/var/log/secure`, `journalctl` | syslog |

#### Log Levels & Usage

| Level | When to Use | Example |
|-------|-------------|---------|
| **ERROR** | Actionable failures requiring operator intervention | "Scrape target 10.0.2.50:9100 failed: connection refused" |
| **WARN** | Potential issues that may become errors | "TSDB compaction took 25s (threshold: 30s)" |
| **INFO** | Significant state changes, lifecycle events | "Configuration reloaded successfully", "Alert HighCPUUsage [firing]" |
| **DEBUG** | Verbose operational details (disabled in production) | "Scrape target DNS resolution: 10.0.2.50 → 10.0.2.50" |

#### Log Retention

| Log Source | Retention Period | Rationale |
|------------|-----------------|-----------|
| EC2 instance logs (journald) | 7 days (default journald) | Sufficient for most troubleshooting; not critical for audit |
| RDS logs (CloudWatch) | 30 days | AWS default; extendable via CloudWatch Logs retention policy |
| VPC Flow Logs (S3) | 30 days (lifecycle expiration) | Balance between security audit needs and storage cost |
| GuardDuty findings | 90 days (AWS retention) | AWS-managed; findings archived after 90 days |
| Prometheus TSDB | 30 days | Balance between trend analysis and storage cost (~360 MB) |

### 6.3 Alerting Rules & Notification Channels

For detailed alerting pipeline architecture, see Section 2.3 (Alertmanager Configuration).

**Notification Matrix:**

| Severity | Channel | Latency | Repeat | Recipient |
|----------|---------|---------|--------|-----------|
| **Critical** | SES Email + SNS | `group_wait: 10s` | Every 1h | On-call engineer |
| **Warning** | SES Email | `group_wait: 30s` | Every 4h | On-call engineer |
| **Info** | Grafana dashboard only | N/A | N/A | Operator self-service |
| **Resolved** | SES Email (auto) | Within 5 min of condition clear | Once | Original alert recipient(s) |

**Escalation Path (v1.0 — Manual):**

```
Critical alert fires
  │
  ▼
On-call engineer (15 min response SLA)
  │
  ├── Acknowledged within 15 min? ──Yes──▶ Investigate using operational runbook
  │
  └── No ──▶ Escalate to Team Lead (manual phone call / message)
              │
              └── No response in 15 min? ──▶ Escalate to Engineering Manager
```

**Escalation Path (Horizon 2 — Automated via SNS → Lambda → ChatOps):**

```
Critical alert fires
  │
  ▼
SNS → Lambda → Slack/Teams notification with interactive buttons
  │
  ├── [Acknowledge] → Alert silenced, timer paused
  ├── [Escalate] → Notify next tier immediately
  └── No response in 15 min → Auto-escalate to team lead channel
```

### 6.4 Dashboard Requirements

**Mandatory Dashboards (v1.0):**

| Dashboard | Purpose | Refresh | Panels |
|-----------|---------|---------|--------|
| Home / Summary | Executive overview for at-a-glance health assessment | 10s | 9 |
| Network Performance | Deep-dive into inter-subnet and internet-facing traffic | 10s | 8 |
| EC2 Host Metrics | Per-instance compute resource utilization | 10s | 9 |
| RDS Metrics | Database performance and capacity monitoring | 10s | 8 |
| Security Overview | Threat detection and network anomaly monitoring | 10s | 10 |
| Alerting Overview | Real-time alert status and history | 10s | 10 |

**Dashboard Design Standards (from [`methodology.md`](methodology.md)):**

1. **Top Row** — Single-stat panels showing current value + sparkline (health indicators)
2. **Middle Rows** — Time-series graphs with 6h default range; consistent color scheme (green = healthy, yellow = warning, red = critical)
3. **Bottom Row** — Table panels for detail drill-down
4. **Thresholds** — Visual thresholds on graphs matching alert rule thresholds (80% warning, 95% critical)
5. **Tooltips** — All panels include descriptive tooltips explaining the metric
6. **Templating** — No template variables in v1.0 (single-environment); added in Horizon 1 for multi-env

**Health Check Endpoints:**

| Service | Endpoint | Expected Response |
|---------|----------|-------------------|
| Prometheus | `GET /api/v1/query?query=up` | 200 OK, JSON with `up` metric |
| Prometheus | `GET /-/healthy` | 200 OK |
| Prometheus | `GET /-/ready` | 200 OK (ready to serve queries) |
| Alertmanager | `GET /api/v2/status` | 200 OK, JSON with cluster status |
| Alertmanager | `GET /-/healthy` | 200 OK |
| Alertmanager | `GET /-/ready` | 200 OK |
| Grafana | `GET /api/health` | 200 OK, `{"database": "ok"}` |
| Node Exporter | `GET /metrics` | 200 OK, text with metric lines |
| CloudWatch Exporter | `GET /metrics` | 200 OK, text with `aws_rds_*` metric lines |
| Blackbox Exporter | `GET /probe?target=localhost:9090&module=http_2xx` | 200 OK, `probe_success 1` |
| Web Server (Nginx) | `GET /` | 200 OK, HTML content |
| RDS | TCP connect :3306 | Connection established |

---

## 7. Operational Runbook

> **Primary Reference:** Detailed incident response procedures, troubleshooting steps, and maintenance tasks are in [`operational-runbook.md`](operational-runbook.md). This section provides a condensed operational reference for engineering and ops teams.

### 7.1 Common Operational Tasks

#### Service Management

```bash
# Restart Prometheus (e.g., after config change)
sudo systemctl restart prometheus
sudo systemctl status prometheus

# Restart Grafana
sudo systemctl restart grafana-server

# Restart Alertmanager
sudo systemctl restart alertmanager

# Restart CloudWatch Exporter
sudo systemctl restart cloudwatch_exporter

# Restart Node Exporter (on monitoring hub or web server)
sudo systemctl restart node_exporter

# View service logs (last 100 lines, follow)
sudo journalctl -u prometheus -n 100 -f
sudo journalctl -u alertmanager -n 100 -f
sudo journalctl -u grafana-server -n 100 -f
```

#### Scaling (v1.0 — Manual)

| Resource | Scale-Up Procedure | Notes |
|----------|-------------------|-------|
| Monitoring Hub | 1. Stop instance<br>2. Change instance type (e.g., t3.large)<br>3. Start instance | Requires `terraform.tfvars` update or AWS Console change; update `monitoring_instance_type` to prevent drift |
| RDS Storage | RDS auto-scaling handles up to 100 GB; for immediate increase: `aws rds modify-db-instance --db-instance-identifier aws-cloud-sentinel-db --allocated-storage 50 --apply-immediately` | Storage scaling causes brief I/O pause |
| RDS Instance Class | `aws rds modify-db-instance --db-instance-identifier aws-cloud-sentinel-db --db-instance-class db.t3.small --apply-immediately` | Causes ~1-2 min downtime during instance class change |

#### Data Backups

```bash
# RDS: Manual snapshot (in addition to automated 7-day backups)
aws rds create-db-snapshot \
  --db-instance-identifier aws-cloud-sentinel-db \
  --db-snapshot-identifier aws-cloud-sentinel-db-manual-$(date +%Y%m%d-%H%M)

# Prometheus TSDB: Snapshot for backup
curl -X POST http://localhost:9090/api/v1/admin/tsdb/snapshot
# Returns: {"status":"success","data":{"name":"20260520T213000Z-abcdef"}}
# Snapshot stored at: /opt/prometheus/data/snapshots/<name>/

# Grafana: Backup dashboards and config
sudo cp -r /var/lib/grafana/dashboards/ /backup/grafana-dashboards-$(date +%Y%m%d)/
sudo cp /etc/grafana/grafana.ini /backup/grafana-ini-$(date +%Y%m%d)/
```

#### Cleanup

```bash
# Clean old Prometheus TSDB snapshots
find /opt/prometheus/data/snapshots/ -type d -mtime +7 -exec rm -rf {} \;

# Clean old system logs (journald vacuum)
sudo journalctl --vacuum-time=7d

# Clean yum/dnf package cache
sudo dnf clean all
```

### 7.2 Troubleshooting Guides for Known Failure Modes

#### Failure Mode 1: Prometheus Target Shows DOWN

**Symptoms:** One or more targets show red "DOWN" in Prometheus Status → Targets.

**Diagnostic Commands:**

```bash
# 1. Check specific target reachability
curl -v http://<target-ip>:<port>/metrics

# 2. Check if target service is running (on target host)
sudo systemctl status node_exporter

# 3. Check security group rules
aws ec2 describe-security-groups --group-ids <sg-id> \
  --query 'SecurityGroups[0].IpPermissions' | jq

# 4. Check network connectivity
ping -c 4 <target-ip>
telnet <target-ip> <port>  # or: nc -zv <target-ip> <port>
```

**Common Causes & Resolutions:**

| Cause | Resolution |
|-------|-----------|
| Target service not running | `sudo systemctl start node_exporter` (or relevant service) |
| Security group missing rule | Add inbound rule in target SG allowing monitoring SG on target port |
| Target instance rebooted / new IP | Update IP in `prometheus.yml` → `sudo systemctl reload prometheus` |
| Web server in private subnet, NAT down | Check NAT Gateway status in AWS Console |

#### Failure Mode 2: Grafana Shows "No Data" on Dashboards

**Symptoms:** All or specific panels show "No data" in Grafana.

**Diagnostic Steps:**

1. Verify Prometheus is reachable: Grafana → Configuration → Data Sources → Prometheus → "Save & Test"
2. Verify PromQL query manually: Copy query from panel → paste in Prometheus UI → execute
3. Check dashboard time range includes data (set to "Last 6 hours")
4. Verify Prometheus TSDB has data: `curl 'http://localhost:9090/api/v1/query?query=up'`

**Common Causes & Resolutions:**

| Cause | Resolution |
|-------|-----------|
| Prometheus datasource misconfigured | Verify URL `http://localhost:9090` in Grafana datasource settings |
| Time range too narrow | Expand to "Last 24 hours" |
| Recording rule not evaluated yet | Wait for next evaluation (~15s) |
| Placeholder not replaced in config | Verify `WEB_SERVER_PLACEHOLDER` and `RDS_ENDPOINT_PLACEHOLDER` are replaced with real values |

#### Failure Mode 3: Alerts Not Delivering via SES

**Symptoms:** Alertmanager shows alerts firing, but no email received.

**Diagnostic Commands:**

```bash
# 1. Check Alertmanager alert status
curl -s http://localhost:9093/api/v2/alerts | jq '.[].status.state'

# 2. Check Alertmanager logs for SMTP errors
sudo journalctl -u alertmanager -n 50 --no-pager | grep -i "smtp\|error\|failed"

# 3. Test SES SMTP connectivity
# Install swaks (apt install swaks) then:
swaks --to admin@yourdomain.com \
  --from alerts@yourdomain.com \
  --server email-smtp.us-east-1.amazonaws.com:587 \
  --auth-user <SMTP_USERNAME> --auth-password <SMTP_PASSWORD> --tls
```

**Common Causes & Resolutions:**

| Cause | Resolution |
|-------|-----------|
| SES SMTP credentials incorrect | Regenerate SMTP credentials in SES Console; update `alertmanager.yml` |
| SES sandbox — recipient not verified | Verify recipient email: `aws ses verify-email-identity --email-address admin@yourdomain.com` |
| SES sending limit exceeded | Check SES sending statistics; sandbox: 200 emails/24hr, 1 email/sec |
| SMTP port 587 blocked by security group | Verify monitoring SG allows outbound 587 to `email-smtp.us-east-1.amazonaws.com` |

#### Failure Mode 4: RDS Connectivity Failure

**Symptoms:** `RDSConnectivityFailure` alert firing; `probe_success{job="blackbox_tcp"} == 0`.

**Diagnostic Steps:**

1. Check RDS instance status: `aws rds describe-db-instances --db-instance-identifier aws-cloud-sentinel-db --query 'DBInstances[0].DBInstanceStatus'`
2. Verify security group: DB SG must allow inbound 3306 from monitoring SG and web SG
3. Test TCP connectivity from monitoring hub: `nc -zv <rds-endpoint> 3306`
4. Check RDS CPU/memory: If RDS is overloaded, it may reject new connections

### 7.3 Contact Information & Escalation

| Role | Responsibility | Contact Method |
|------|---------------|----------------|
| Primary On-Call | First responder for all alerts | Phone + Email |
| Secondary On-Call | Escalation if primary unavailable | Phone + Email |
| Cloud Infrastructure Lead | Terraform, VPC, networking issues | Email + Slack |
| Security Lead | GuardDuty findings, IAM, KMS issues | Email + Slack |
| Engineering Manager | Resource allocation, major incidents | Phone + Email |

**Note:** Specific contact details should be populated per deployment in a secure, access-controlled location (e.g., encrypted wiki, password manager). Do not store contact information in this repository.

---

## 8. Dependencies & Prerequisites

### 8.1 Software Dependencies

#### Operator Workstation (Local Machine)

| Software | Minimum Version | Purpose | Installation |
|----------|----------------|---------|-------------|
| **Terraform** | ≥ 1.5.0 | Infrastructure provisioning | [hashicorp.com/terraform/downloads](https://developer.hashicorp.com/terraform/downloads) |
| **AWS CLI** | ≥ 2.0 | AWS API interaction | [docs.aws.amazon.com/cli](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) |
| **Git** | ≥ 2.30 | Repository management | [git-scm.com/downloads](https://git-scm.com/downloads) |
| **jq** | ≥ 1.6 | JSON parsing in scripts | [stedolan.github.io/jq](https://stedolan.github.io/jq/) |
| **OpenSSH** | ≥ 8.0 | Instance access | System default |
| **curl** | ≥ 7.0 | HTTP health checks | System default |

#### Optional (for Ansible-based Configuration)

| Software | Minimum Version | Purpose |
|----------|----------------|---------|
| **Ansible** | ≥ 2.14 | Automated config deployment to monitoring hub |
| **Python 3** | ≥ 3.9 | Required by Ansible; also for AIOps engine (Horizon 1+) |

#### Server-Side (Provisioned Automatically)

| Software | Version | Role | Provisioning Method |
|----------|---------|------|-------------------|
| **Amazon Linux 2023** | Latest | Base OS | EC2 AMI (data source) |
| **Prometheus** | 2.52.0 | Metrics collection | User-data: binary download from GitHub releases |
| **Alertmanager** | 0.27.0 | Alert routing | User-data: binary download from GitHub releases |
| **Grafana** | 11.0.0 | Visualization | User-data: RPM repository install |
| **Node Exporter** | 1.8.1 | Host metrics | User-data: binary download from GitHub releases |
| **CloudWatch Exporter** | 0.16.0 | AWS metrics bridge | User-data: binary download from GitHub releases |
| **Blackbox Exporter** | Latest | HTTP/TCP probes | User-data: binary download from GitHub releases |
| **Nginx** | Latest (dnf) | Web server | User-data: `dnf install nginx` |
| **iPerf3** | Latest (dnf) | Network testing | User-data: `dnf install iperf3` |
| **stress-ng** | Latest (dnf) | Load testing | User-data: `dnf install stress-ng` |
| **MySQL (RDS)** | 8.0.35 | Database | AWS managed service |

### 8.2 Infrastructure Dependencies (AWS Services)

| AWS Service | Resource | Purpose | Dependency Type |
|-------------|----------|---------|-----------------|
| **EC2** | 3 instances (t3.micro × 2, t3.medium × 1) | Compute | Runtime |
| **VPC** | VPC, 2 subnets, IGW, NAT GW, EIP, route tables | Networking | Runtime |
| **RDS** | MySQL 8.0, db.t3.micro, 20 GB gp3 | Database | Runtime |
| **S3** | Flow Logs bucket (KMS-encrypted) | Audit log storage | Runtime |
| **IAM** | 2 roles, 4 instance profiles, 4 policies | Access control | Runtime |
| **KMS** | 1 symmetric CMK | Encryption key management | Runtime |
| **SNS** | 1 topic (KMS-encrypted) | Pub/sub notification | Runtime |
| **SES** | Email identity verification | Email delivery | Runtime (alerting) |
| **GuardDuty** | 1 detector | Threat detection | Runtime |
| **CloudWatch** | Log groups (Flow Logs, RDS logs export) | Log aggregation | Runtime |
| **CloudWatch** | Metric API (RDS + EC2 metrics) | AWS metric source | Runtime (CloudWatch Exporter) |

### 8.3 External API Dependencies

| API | Endpoint | Purpose | Authentication | Rate Limit Concern |
|-----|----------|---------|---------------|-------------------|
| AWS CloudWatch API | `monitoring.us-east-1.amazonaws.com` | Fetch RDS/EC2 metrics | IAM instance profile | Free tier: 1M API requests/month; CloudWatch Exporter at 60s interval ≈ 43,200 req/month |
| AWS GuardDuty API | `guardduty.us-east-1.amazonaws.com` | Poll threat findings | IAM instance profile | ListFindings paginated; low volume |
| AWS SES SMTP | `email-smtp.us-east-1.amazonaws.com:587` | Send alert emails | SMTP credentials | Sandbox: 200/day, 1/sec; Production: higher limits |
| AWS SNS API | `sns.us-east-1.amazonaws.com` | Publish alert notifications | IAM instance profile (SigV4) | Default: 30,000 messages/month free tier |
| GitHub Releases API | `api.github.com` | Download binary releases (bootstrap only) | None (public) | 60 req/hour unauthenticated; bootstrap is one-time |
| Grafana RPM Repo | `rpm.grafana.com` | Install Grafana (bootstrap only) | None (public) | One-time during bootstrap |
| Amazon Linux Repos | `amazonlinux.amazonaws.com` | dnf package updates | None (public, via NAT) | Standard dnf update frequency |

### 8.4 Licensing & Compliance

| Component | License | Compliance Notes |
|-----------|---------|-----------------|
| **Terraform** | BUSL-1.1 (Business Source License) | Free for non-production use; production use with HashiCorp requires license if using HashiCorp-managed offerings; open-source Terraform is MPL-2.0 |
| **AWS Provider (Terraform)** | MPL-2.0 | Open source, no restrictions |
| **Prometheus** | Apache 2.0 | Fully open source, no restrictions |
| **Alertmanager** | Apache 2.0 | Fully open source, no restrictions |
| **Grafana** | AGPLv3 | Open source; AGPL requires source disclosure if modified and distributed as a service; unmodified use is fine |
| **Node Exporter** | Apache 2.0 | Fully open source, no restrictions |
| **CloudWatch Exporter** | Apache 2.0 | Fully open source, no restrictions |
| **Amazon Linux 2023** | Amazon Software License + Various Open Source | Free to use on AWS; no additional licensing cost |
| **MySQL 8.0 (RDS)** | GPLv2 (community edition) | RDS license included in instance cost; no separate MySQL license needed |
| **iPerf3** | BSD 3-Clause | Fully open source |
| **stress-ng** | GPLv2 | Fully open source |
| **Ansible** | GPLv3 | Open source; AWX (upstream of Ansible Tower) has separate licensing |

**AWS Service Compliance:**
- AWS services (EC2, RDS, S3, IAM, KMS, SNS, SES, GuardDuty, CloudWatch) are covered under AWS's standard compliance programs (SOC 1/2/3, ISO 27001, PCI DSS, HIPAA)
- No PHI/PII is processed by Cloud Sentinel directly; alert emails contain technical metrics only
- VPC Flow Logs may contain IP addresses (PII under GDPR); ensure S3 bucket policy and retention comply with organizational data governance

### 8.5 Team Skills & Training

| Role | Required Skills | Training Resources |
|------|----------------|-------------------|
| **Cloud/DevOps Engineer** | Terraform (HCL), AWS core services (VPC, EC2, RDS, IAM), Linux administration, Git | [Terraform Getting Started](https://developer.hashicorp.com/terraform/tutorials), [AWS Solutions Architect Associate](https://aws.amazon.com/certification/certified-solutions-architect-associate/) |
| **SRE / Operator** | Prometheus (PromQL, alert rules), Grafana dashboarding, Alertmanager routing, Linux troubleshooting | [Prometheus Training](https://training.promlabs.com/), [Grafana Tutorials](https://grafana.com/tutorials/) |
| **Security Engineer** | AWS IAM policies, KMS key management, GuardDuty, VPC Flow Logs analysis, least-privilege design | [AWS Security Specialty](https://aws.amazon.com/certification/certified-security-specialty/) |
| **QA Engineer** | PromQL query validation, network testing (iPerf3), load testing (stress-ng), AWS FIS | This implementation document, [operational-runbook.md](operational-runbook.md) |

---

## 9. Risk Assessment & Mitigation

### 9.1 Technical Risks

| Risk ID | Risk Description | Likelihood | Impact | Mitigation Strategy | Contingency Plan |
|---------|-----------------|------------|--------|---------------------|------------------|
| **T-01** | **Monitoring Hub failure** — Single point of failure for all metric collection, alerting, and visualization | Medium | High | systemd auto-restart all services; EC2 auto-recovery via status checks; Prometheus TSDB on persistent EBS | Deploy secondary monitoring hub (Horizon 2); maintain runbook for rapid recreation via Terraform |
| **T-02** | **Prometheus TSDB data loss** — EBS volume corruption or accidental deletion | Low | High | EBS snapshots (manual or automated via AWS Backup); Prometheus TSDB snapshot API | Restore from most recent EBS snapshot; accept data gap between snapshot and failure |
| **T-03** | **SES delivery failure** — SMTP credentials expire, SES sandbox limits exceeded, or domain verification lost | Medium | Medium | Document SMTP credential rotation procedure; monitor Alertmanager `alertmanager_notifications_failed_total` metric | Fallback to SNS-only notifications; escalate to AWS Support for SES production access |
| **T-04** | **CloudWatch API throttling** — Exporter exceeds CloudWatch API rate limits | Low | Low | 60s scrape interval well within free tier; CloudWatch Exporter has built-in backoff | Increase scrape interval to 120s; reduce number of CloudWatch metrics configured |
| **T-05** | **Security group misconfiguration** — Overly permissive rules expose services | Medium | Critical | `terraform plan` review required; `allowed_ssh_cidrs` and `allowed_grafana_cidrs` default to restrictive values; VPC Flow Logs provide audit trail | Immediate `terraform apply` to correct SG rules; GuardDuty detects anomalous access patterns |
| **T-06** | **Terraform state corruption or loss** | Low | High | Remote state backend (S3) with versioning + DynamoDB locking; `.gitignore` prevents local state commits | Restore state from S3 version history; last resort: `terraform import` all resources |
| **T-07** | **RDS single-AZ outage** — AZ failure takes down database | Low | Medium | 7-day automated backups with point-in-time recovery; manual snapshots before changes | Restore RDS from latest snapshot in a different AZ (manually); accept ~1h RTO |
| **T-08** | **NAT Gateway failure** — Private subnet loses outbound internet; web server can't update packages, RDS can't export logs | Low | Medium | NAT Gateway is AWS-managed with 99.9% SLA; monitoring hub in public subnet unaffected for metric collection | Web server and RDS continue to function for inbound traffic; alerts may fire for RDS connectivity if probes route through NAT (they don't — TCP probe is internal) |
| **T-09** | **t3 CPU credit depletion** — Burstable instances throttle under sustained load | Medium | Medium | Monitor `CPUCreditBalance` via CloudWatch; switch to `t3.unlimited` mode (additional cost) or upgrade to `m5` fixed-performance | If `CPUCreditBalance` drops below 50% of max, alert and plan instance type upgrade |
| **T-10** | **GuardDuty cost overrun** — Unexpected volume of findings generates high cost | Low | Low | GuardDuty pricing is per-analysis-volume, not per-finding; 15-min finding frequency controlled | Disable GuardDuty in non-critical regions; set AWS Budgets alert on GuardDuty spend |

### 9.2 Project Risks

| Risk ID | Risk Description | Likelihood | Impact | Mitigation Strategy | Contingency Plan |
|---------|-----------------|------------|--------|---------------------|------------------|
| **P-01** | **Scope creep** — Feature requests expand v1.0 beyond core monitoring MVP | Medium | Medium | Clear scope definition in this document (Section 1.3); new features deferred to [feature-plan.md](feature-plan.md) horizons | Feature freeze for v1.0; all new requests triaged to Horizon 1/2/3 |
| **P-02** | **Resource constraints** — Single engineer responsible for all components | Medium | High | Comprehensive documentation (this doc + runbook + deployment guide); modular architecture allows parallel work | Reduce scope to core monitoring only; defer security hardening and load testing |
| **P-03** | **Schedule pressure** — Deployment deadline forces shortcuts | Low | Medium | Phased approach (Section 3.1) with clear milestones; each phase independently testable | Ship with manual configuration (skip Ansible automation); automate in subsequent iteration |
| **P-04** | **Knowledge silos** — Tribal knowledge not documented | Medium | High | All procedures documented in runbook; all architectural decisions documented in this document; code is self-documenting with comments | Pair programming for critical components; mandatory documentation review before merge |
| **P-05** | **AWS cost overrun** — Resources left running in development account | High | Low | `terraform destroy` after testing; AWS Budgets alert at $50/month; all resources tagged for cost allocation | Automated cleanup script (CloudWatch scheduled event → Lambda → `terraform destroy`) |

### 9.3 Risk Matrix

```
Impact
  High    │ T-02, T-06  │ T-01, P-02  │ T-05, P-04
          │             │             │
  Medium  │ T-08, P-05  │ T-03, T-09  │ T-07, P-01
          │             │  P-03       │
  Low     │ T-04, T-10  │             │
          │             │             │
          └─────────────┼─────────────┼────────────
            Low           Medium        High
                          Likelihood
```

**Priority Actions (High Impact + Medium+ Likelihood):**
1. T-01 (Monitoring Hub failure) — Accept as v1.0 limitation; document recovery procedure; Horizon 2: add HA
2. T-05 (SG misconfiguration) — Mandatory `terraform plan` review; restrict `allowed_cidrs` to specific IPs
3. P-02 (Resource constraints) — Comprehensive documentation to enable handoff; modular code for independent work streams
4. P-04 (Knowledge silos) — This document serves as the primary mitigation

---

## 10. Appendices

### 10.1 Glossary of Terms

| Term | Definition |
|------|-----------|
| **AIOps** | Artificial Intelligence for IT Operations — applying ML/AI to automate and enhance IT operations tasks |
| **Alertmanager** | Prometheus sub-project that handles alert grouping, inhibition, silencing, and routing to receivers |
| **AMI** | Amazon Machine Image — a pre-configured virtual machine image used to launch EC2 instances |
| **Blackbox Exporter** | Prometheus exporter that probes endpoints via HTTP, TCP, DNS, ICMP and exposes success/failure metrics |
| **CloudWatch Exporter** | Prometheus exporter that translates AWS CloudWatch metrics into Prometheus format |
| **CMK** | Customer Master Key — a KMS key managed by the customer (as opposed to AWS-managed keys) |
| **EBS** | Elastic Block Store — persistent block storage for EC2 instances |
| **EIP** | Elastic IP — a static, public IPv4 address |
| **FIS** | AWS Fault Injection Simulator — service for running controlled chaos engineering experiments |
| **Flow Logs** | VPC Flow Logs — capture metadata about IP traffic going to/from network interfaces in a VPC |
| **gp3** | General Purpose SSD (3rd generation) — EBS volume type with baseline 3000 IOPS and 125 MB/s throughput |
| **GuardDuty** | AWS threat detection service that analyzes VPC Flow Logs, DNS logs, CloudTrail for malicious activity |
| **Horizon** | A time-bound planning phase in the AIOps roadmap (Horizon 1: 0-3 months, etc.) |
| **IaC** | Infrastructure as Code — managing infrastructure through machine-readable definition files |
| **IGW** | Internet Gateway — horizontally scaled, redundant VPC component for internet communication |
| **Inhibition** | Alertmanager feature where a higher-severity alert suppresses lower-severity alerts for the same target |
| **KMS** | AWS Key Management Service — managed service for creating and controlling encryption keys |
| **MTTD** | Mean Time to Detection — average time between incident occurrence and detection |
| **MTTR** | Mean Time to Resolution — average time between incident detection and resolution |
| **NAT Gateway** | Network Address Translation Gateway — enables instances in private subnets to access the internet |
| **Node Exporter** | Prometheus exporter that exposes hardware and OS metrics from Linux hosts |
| **PromQL** | Prometheus Query Language — functional query language for selecting and aggregating time-series data |
| **Recording Rule** | Prometheus rule that pre-computes expensive PromQL expressions and saves them as new time-series |
| **RED Method** | Rate, Errors, Duration — a methodology for monitoring service-level metrics |
| **SES** | Amazon Simple Email Service — cloud-based email sending service |
| **SG** | Security Group — virtual firewall controlling inbound and outbound traffic to AWS resources |
| **SNS** | Amazon Simple Notification Service — pub/sub messaging service |
| **SRE** | Site Reliability Engineering — discipline applying software engineering to IT operations |
| **SSE-KMS** | Server-Side Encryption with KMS-managed keys |
| **t3** | Burstable-performance EC2 instance family that accumulates CPU credits during low utilization |
| **TSDB** | Time-Series Database — database optimized for time-stamped data; Prometheus's internal storage engine |
| **USE Method** | Utilization, Saturation, Errors — a methodology for monitoring system resources |

### 10.2 References to Related Documentation

| Document | Path | Description |
|----------|------|-------------|
| **Project README** | [`README.md`](../README.md) | Project overview, quickstart, technology stack |
| **Architecture Documentation** | [`docs/architecture.md`](architecture.md) | Detailed system architecture with Mermaid diagrams, data flow, security architecture |
| **Deployment Guide** | [`docs/deployment-guide.md`](deployment-guide.md) | Step-by-step provisioning instructions, troubleshooting, rollback |
| **Operational Runbook** | [`docs/operational-runbook.md`](operational-runbook.md) | Alert response procedures, incident scenarios, maintenance tasks |
| **Methodology Documentation** | [`docs/methodology.md`](methodology.md) | IaC, observability, security, deployment, and incident response methodologies |
| **Feature Plan (AIOps)** | [`docs/feature-plan.md`](feature-plan.md) | AIOps roadmap with 18 features across 3 horizons |
| **Prometheus Configuration** | [`prometheus/prometheus.yml`](../prometheus/prometheus.yml) | Scrape jobs, alertmanager config, rule file references |
| **Alert Rules** | [`prometheus/alert.rules.yml`](../prometheus/alert.rules.yml) | 20 alert rule definitions with PromQL expressions |
| **Recording Rules** | [`prometheus/recording.rules.yml`](../prometheus/recording.rules.yml) | 15 pre-computed aggregation rules |
| **Alertmanager Config** | [`prometheus/alertmanager.yml`](../prometheus/alertmanager.yml) | Routing tree, inhibition rules, SES/SNS receivers |
| **CloudWatch Exporter Config** | [`exporters/cloudwatch-exporter.yml`](../exporters/cloudwatch-exporter.yml) | RDS + EC2 CloudWatch metric mappings |
| **Terraform Root Module** | [`terraform/main.tf`](../terraform/main.tf) | Provider config, module instantiation |
| **Terraform Variables** | [`terraform/variables.tf`](../terraform/variables.tf) | 30+ input variables with types and defaults |
| **Terraform Outputs** | [`terraform/outputs.tf`](../terraform/outputs.tf) | 15 output definitions |
| **VPC Module** | [`terraform/modules/vpc/main.tf`](../terraform/modules/vpc/main.tf) | VPC, subnets, gateways, Flow Logs |
| **EC2 Module** | [`terraform/modules/ec2/main.tf`](../terraform/modules/ec2/main.tf) | 3 EC2 instances, key pair, user-data |
| **RDS Module** | [`terraform/modules/rds/main.tf`](../terraform/modules/rds/main.tf) | MySQL 8.0 RDS, parameter group |
| **Security Module** | [`terraform/modules/security/main.tf`](../terraform/modules/security/main.tf) | IAM, SGs, KMS, GuardDuty, SNS |
| **iPerf3 Test Script** | [`scripts/iperf3-test.sh`](../scripts/iperf3-test.sh) | 5-test network throughput suite |
| **FIS Experiment** | [`scripts/fis-experiment.json`](../scripts/fis-experiment.json) | CPU stress experiment template |
| **Grafana Dashboards** | [`grafana/dashboards/`](../grafana/dashboards/) | 6 dashboard JSON models |

**External References:**

| Resource | URL | Description |
|----------|-----|-------------|
| Prometheus Documentation | [prometheus.io/docs](https://prometheus.io/docs/) | Official Prometheus docs |
| Grafana Documentation | [grafana.com/docs](https://grafana.com/docs/) | Official Grafana docs |
| Alertmanager Documentation | [prometheus.io/docs/alerting/](https://prometheus.io/docs/alerting/latest/alertmanager/) | Official Alertmanager docs |
| Terraform AWS Provider | [registry.terraform.io/providers/hashicorp/aws](https://registry.terraform.io/providers/hashicorp/aws/latest/docs) | AWS provider reference |
| AWS Well-Architected Framework | [aws.amazon.com/architecture/well-architected](https://aws.amazon.com/architecture/well-architected/) | AWS architecture best practices |
| Google SRE Book | [sre.google/books](https://sre.google/books/) | SRE principles and practices |
| CloudWatch Exporter | [github.com/prometheus/cloudwatch_exporter](https://github.com/prometheus/cloudwatch_exporter) | CloudWatch Exporter source and docs |

### 10.3 Change Log

| Version | Date | Author | Changes |
|---------|------|--------|---------|
| 1.0 | 2026-05-20 | AWS Cloud Sentinel Engineering Team | Initial comprehensive implementation document. Covers all 10 sections: Executive Summary, Architecture & Design, Implementation Plan, Testing Strategy, Deployment & Rollback, Monitoring/Logging/Alerts, Operational Runbook, Dependencies, Risk Assessment, Appendices. Reflects v1.0 feature set as defined in the [feature-plan.md](feature-plan.md) Current State section. |

---

> **Document Status:** Final  
> **Next Review:** After Horizon 1 (Intelligent Observability) feature delivery, or upon significant architecture change  
> **Feedback:** Submit issues or pull requests to the [repository](../)