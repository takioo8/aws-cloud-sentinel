# AWS Cloud Sentinel — Methodology Documentation

## Table of Contents

1. [Introduction](#introduction)
2. [Infrastructure-as-Code Methodology](#infrastructure-as-code-methodology)
   - [2.1 Modular Terraform Architecture](#21-modular-terraform-architecture)
   - [2.2 VPC and Network Provisioning Standards](#22-vpc-and-network-provisioning-standards)
   - [2.3 Compute Resource Lifecycle Management](#23-compute-resource-lifecycle-management)
   - [2.4 State Management and Collaboration](#24-state-management-and-collaboration)
3. [Observability and Alerting Methodology](#observability-and-alerting-methodology)
   - [3.1 Metric Collection Strategy](#31-metric-collection-strategy)
   - [3.2 Alert Rule Engineering](#32-alert-rule-engineering)
   - [3.3 Alertmanager Routing and Inhibition](#33-alertmanager-routing-and-inhibition)
   - [3.4 Grafana Dashboard Design Standards](#34-grafana-dashboard-design-standards)
4. [Security and Network Architecture Methodology](#security-and-network-architecture-methodology)
   - [4.1 Defense-in-Depth Network Segmentation](#41-defense-in-depth-network-segmentation)
   - [4.2 Identity and Access Management Standards](#42-identity-and-access-management-standards)
   - [4.3 Encryption and Data Protection](#43-encryption-and-data-protection)
   - [4.4 Threat Detection and Audit Logging](#44-threat-detection-and-audit-logging)
5. [Deployment Methodology](#deployment-methodology)
   - [5.1 Declarative Provisioning Pipeline](#51-declarative-provisioning-pipeline)
   - [5.2 Bootstrap and Configuration Management](#52-bootstrap-and-configuration-management)
   - [5.3 Validation and Acceptance Testing](#53-validation-and-acceptance-testing)
6. [Incident Response Methodology](#incident-response-methodology)
   - [6.1 Alert Triage and Severity Classification](#61-alert-triage-and-severity-classification)
   - [6.2 Escalation and Communication Protocols](#62-escalation-and-communication-protocols)
   - [6.3 Post-Incident Review and Continuous Improvement](#63-post-incident-review-and-continuous-improvement)
7. [Reproducibility and Governance](#reproducibility-and-governance)

---

## Introduction

This document defines the overarching technical and operational methodologies that govern the design, deployment, operation, and evolution of the **AWS Cloud Sentinel** system. Each methodology is derived from industry best practices — including the AWS Well-Architected Framework, the Site Reliability Engineering (SRE) discipline, and cloud-native observability principles — and adapted to the specific constraints and objectives of Small-to-Medium Enterprise (SME) environments.

The methodologies described herein serve three primary purposes:

1. **Rationale** — Explain *why* specific architectural decisions, tool choices, and procedural standards were adopted over alternatives.
2. **Procedure** — Define *how* each lifecycle phase is executed, from infrastructure provisioning through incident resolution.
3. **Standards** — Establish *what* constitutes acceptable quality, security posture, and operational readiness at each stage.

All methodologies are aligned with the project's core objectives: cost-effectiveness, scalability, security-by-default, and 100% open-source composability. They are designed to be reproducible by any operator with access to an AWS account and the prerequisite toolchain defined in the [README](../README.md).

---

## Infrastructure-as-Code Methodology

### 2.1 Modular Terraform Architecture

#### Rationale

The project adopts a **modular Terraform architecture** rather than a monolithic configuration for the following reasons:

- **Separation of Concerns** — Each AWS service domain (networking, compute, database, security) is encapsulated in its own module with well-defined input variables and output contracts. This prevents configuration drift and enables independent testing.
- **Reusability** — Modules such as [`vpc`](../terraform/modules/vpc/main.tf) and [`security`](../terraform/modules/security/main.tf) are designed with parameterized CIDR ranges, instance types, and retention policies, allowing the same module code to provision development, staging, and production environments by varying only the input variables.
- **Testability** — Each module can be validated in isolation using `terraform plan` against a targeted resource set before integration testing at the root module level.
- **Maintainability** — Changes to security group rules, IAM policies, or RDS parameter groups are scoped to a single module, reducing the blast radius of modifications and simplifying code review.

#### Procedure

1. **Module Interface Design** — Each module exposes:
   - [`variables.tf`](../terraform/modules/vpc/variables.tf) — Typed input variables with descriptions, defaults, and validation constraints.
   - [`outputs.tf`](../terraform/modules/vpc/outputs.tf) — Structured outputs consumed by sibling modules via the root [`main.tf`](../terraform/main.tf).
2. **Root Module Composition** — The root [`main.tf`](../terraform/main.tf) instantiates modules in dependency order: `vpc` → `security` → `ec2` + `rds`. Outputs from upstream modules (e.g., `module.vpc.public_subnet_id`) are passed as inputs to downstream modules (e.g., `module.ec2.public_subnet_id`).
3. **Variable Management** — Sensitive values (database passwords, SSH keys) are declared with `sensitive = true` and supplied via a `.tfvars` file excluded from version control. Non-sensitive defaults are embedded in [`variables.tf`](../terraform/variables.tf) with SME-appropriate values (e.g., `t3.micro` for web tier, `db.t3.micro` for RDS).
4. **Provider Version Pinning** — The `required_providers` block in the root module pins the AWS provider to `~> 5.0`, ensuring reproducible builds across operator workstations and CI/CD pipelines.

#### Standards

| Standard | Implementation |
|----------|---------------|
| All resources must be tagged | `common_tags` variable propagated to every module; includes `Project`, `Environment`, `ManagedBy` |
| All EBS volumes must be encrypted | `encrypted = true` on every `root_block_device` in the EC2 module |
| All RDS instances must use KMS encryption | `storage_encrypted = true` with `kms_key_id` from the security module |
| No hardcoded values in resource definitions | All configurable parameters extracted to `variables.tf` with defaults |
| Module outputs must be complete | Every module exports all identifiers needed by consuming modules (IDs, ARNs, endpoints, IPs) |

---

### 2.2 VPC and Network Provisioning Standards

#### Rationale

The VPC module implements a **single-AZ, dual-subnet topology** (one public, one private) as the minimal viable network architecture for SME observability. This design balances cost (single NAT Gateway, no inter-AZ data transfer charges) against the security requirement of isolating application and data tiers from direct internet exposure.

Key architectural decisions:

- **Public Subnet** — Hosts only resources that require direct inbound internet access: the bastion host (SSH) and the monitoring hub (Grafana on port 3000, Prometheus on port 9090). All other inbound traffic is denied by security group rules.
- **Private Subnet** — Hosts the web server and RDS instance. These resources have no public IP addresses and route outbound traffic exclusively through the NAT Gateway for OS updates and AWS API calls.
- **VPC Flow Logs** — Captured at the VPC level (`traffic_type = ALL`) and delivered to a KMS-encrypted S3 bucket with a 30-day lifecycle policy. This provides an audit trail for security investigations without the cost overhead of indefinite retention.

#### Procedure

1. Define the VPC CIDR (`10.0.0.0/16`) and subnet CIDRs (`10.0.1.0/24`, `10.0.2.0/24`) as variables.
2. Provision the Internet Gateway and attach it to the VPC.
3. Provision the NAT Gateway in the public subnet with an Elastic IP.
4. Create two route tables:
   - **Public RT** — Routes `0.0.0.0/0` to the Internet Gateway.
   - **Private RT** — Routes `0.0.0.0/0` to the NAT Gateway.
5. Associate subnets with their respective route tables.
6. Create the Flow Log S3 bucket with SSE-KMS encryption, public access block, and lifecycle expiration.
7. Create the VPC Flow Log targeting the S3 bucket with the standard AWS v5 log format.

#### Standards

| Standard | Implementation |
|----------|---------------|
| CIDR ranges must not overlap across environments | Unique VPC CIDR per deployment; documented in `terraform.tfvars` |
| NAT Gateway required for private subnet outbound | Single NAT Gateway in public subnet; private route table references it |
| Flow Logs must capture ALL traffic | `traffic_type = "ALL"` with standard v5 log format |
| Flow Log bucket must deny public access | `block_public_acls`, `block_public_policy`, `ignore_public_acls`, `restrict_public_buckets` all set to `true` |
| Flow Log bucket must have lifecycle expiration | Default 30-day retention; configurable via `flow_log_retention_days` |

---

### 2.3 Compute Resource Lifecycle Management

#### Rationale

The EC2 module provisions three instance types with distinct roles, following the principle of **single-purpose instances**:

- **Monitoring Hub (`t3.medium`)** — The largest instance, justified by the concurrent operation of Prometheus (TSDB ingestion + rule evaluation), Grafana (dashboard rendering), Alertmanager, and CloudWatch Exporter. The `t3.medium` class provides 4 GB RAM, sufficient for the estimated ~1,050 time-series with 30-day retention.
- **Web Server (`t3.micro`)** — Minimal footprint for Nginx + Node Exporter + iPerf3. The burstable `t3` family allows the instance to handle traffic spikes without over-provisioning.
- **Bastion Host (`t3.micro`)** — Single-purpose SSH jump box with no monitoring agents. Minimal attack surface.

All instances use **Amazon Linux 2023** as the base AMI, selected for its long-term support, SELinux integration, and native `dnf` package manager compatibility with the Grafana RPM repository.

#### Procedure

1. Query the latest Amazon Linux 2023 AMI using a `data` source filtered by owner (`amazon`) and name pattern.
2. Create an EC2 key pair from the operator-supplied public key.
3. Provision each instance with:
   - The resolved AMI ID.
   - The appropriate subnet (public for bastion and monitoring hub; private for web server).
   - The corresponding security group.
   - The IAM instance profile with least-privilege permissions.
   - A `user_data` script templated by role, which bootstraps all required services.
4. The user-data script follows an **idempotent bootstrap pattern**: system updates, package installation, binary download, systemd unit creation, service enablement, and service start. Re-running the script on an existing instance is safe.

#### Standards

| Standard | Implementation |
|----------|---------------|
| AMI must be resolved dynamically | `data.aws_ami` with `most_recent = true`; no hardcoded AMI IDs |
| All root volumes must be gp3 | `volume_type = "gp3"` with minimum 10 GB |
| User-data must be templated, not hardcoded | `templatefile()` with role-based conditional logic |
| Instances must use instance profiles, not static credentials | IAM roles attached via `iam_instance_profile` |
| Key pair must be managed by Terraform | `aws_key_pair` resource; public key supplied as sensitive variable |

---

### 2.4 State Management and Collaboration

#### Rationale

Terraform state contains sensitive information (database passwords, resource IDs, endpoint addresses). For production use, state must be stored remotely with encryption and locking to prevent concurrent modification and data exposure.

#### Procedure

1. **Local State (Development)** — The default `terraform.tfstate` file is stored locally and excluded from version control via `.gitignore`.
2. **Remote State (Production)** — Uncomment the `backend "s3"` block in [`main.tf`](../terraform/main.tf) and configure:
   - An S3 bucket with versioning and SSE-KMS encryption.
   - A DynamoDB table with a primary key of `LockID` for state locking.
3. Run `terraform init -migrate-state` to migrate local state to the remote backend.

#### Standards

| Standard | Implementation |
|----------|---------------|
| State must never be committed to version control | `.gitignore` includes `*.tfstate`, `*.tfstate.*`, `.terraform/` |
| Remote state must be encrypted | S3 bucket with `sse_algorithm = "aws:kms"` |
| Remote state must be locked | DynamoDB table with `LockID` partition key |
| Sensitive variables must be marked | `sensitive = true` on all password/key variables |

---

## Observability and Alerting Methodology

### 3.1 Metric Collection Strategy

#### Rationale

The observability stack follows the **RED** (Rate, Errors, Duration) and **USE** (Utilization, Saturation, Errors) methodologies, adapted for a hybrid infrastructure/application monitoring context:

- **USE Methodology** — Applied to host-level resources via Node Exporter. For each resource (CPU, memory, disk, network), we collect utilization, saturation, and error metrics.
- **RED Methodology** — Applied to service endpoints via Blackbox Exporter. For the web server (HTTP) and RDS (TCP), we collect request rate, error rate, and probe duration.
- **AWS-native Metrics** — Collected via CloudWatch Exporter to capture RDS-specific metrics (CPU credit balance, read/write latency, IOPS) that are not exposed at the OS level.

The scrape interval hierarchy is designed to balance metric freshness against API costs and TSDB storage:

| Interval | Targets | Rationale |
|----------|---------|-----------|
| 15s | Node Exporter, Prometheus self | High-frequency host metrics for rapid anomaly detection |
| 30s | Blackbox Exporter | Service health probes; 30s is sufficient for availability monitoring |
| 60s | CloudWatch Exporter | AWS CloudWatch API has free-tier limits; 60s minimizes costs |

#### Procedure

1. **Node Exporter** is installed as a systemd unit on every EC2 instance via user-data. It binds to `0.0.0.0:9100` and exposes ~500 time-series per host.
2. **CloudWatch Exporter** is installed only on the monitoring hub. Its configuration file defines AWS namespaces (`AWS/RDS`, `AWS/EC2`), metric names, dimensions, and statistics to pull.
3. **Blackbox Exporter** is configured with two modules: `http_2xx` (validates HTTP 200 response) and `tcp_connect` (validates TCP handshake to RDS port 3306).
4. Prometheus [`prometheus.yml`](../prometheus/prometheus.yml) defines scrape jobs with `static_configs` targeting each exporter endpoint. Labels (`host`, `instance_type`, `service`) are attached for dashboard filtering and alert routing.

#### Standards

| Standard | Implementation |
|----------|---------------|
| All scrape targets must have descriptive labels | `host`, `instance_type`, `service` labels on every job |
| Recording rules must pre-compute dashboard queries | 15 recording rules in [`recording.rules.yml`](../prometheus/recording.rules.yml) for CPU, memory, disk, network, uptime |
| CloudWatch metrics must use appropriate periods | 60s period with 120s range and 60s delay to avoid partial data points |
| Scrape timeout must be less than scrape interval | `scrape_timeout: 10s` for 15s intervals; `scrape_timeout: 30s` for 60s intervals |

---

### 3.2 Alert Rule Engineering

#### Rationale

Alert rules are engineered following the **"signal vs. noise"** principle: every alert must be actionable, with a clear runbook reference, and must not fire on transient conditions. The methodology employs:

- **Multi-level Thresholds** — Warning and critical thresholds for the same metric (e.g., CPU > 80% warning, CPU > 95% critical) provide graduated response. Warning alerts allow proactive investigation; critical alerts demand immediate action.
- **Persistence Requirements** — Every alert includes a `for:` duration (2–10 minutes depending on severity) to prevent flapping from momentary spikes.
- **Categorization** — Every alert is tagged with a `category` label (`resource`, `network`, `availability`, `database`, `monitoring`) and a `severity` label (`warning`, `critical`). These labels drive Alertmanager routing and Grafana dashboard filtering.
- **Runbook Integration** — Every alert annotation includes a `runbook_url` pointing to the specific section in the [Operational Runbook](operational-runbook.md) that describes the response procedure.

#### Procedure

1. Define alert rules in [`alert.rules.yml`](../prometheus/alert.rules.yml) organized into five groups: `host_alerts`, `network_alerts`, `service_alerts`, `rds_alerts`, `prometheus_alerts`.
2. Each rule specifies:
   - `expr` — PromQL expression evaluating the condition.
   - `for` — Minimum duration the condition must persist.
   - `labels` — `severity` and `category` for routing.
   - `annotations` — `summary`, `description`, and `runbook_url` for human-readable context.
3. Rules are validated using `promtool check rules` before deployment.
4. Rules are reloaded without service interruption using the Prometheus `/-/reload` HTTP endpoint.

#### Standards

| Standard | Implementation |
|----------|---------------|
| Every alert must have a runbook URL | `runbook_url` annotation on all 20 alert rules |
| Every alert must have severity and category labels | `severity` (warning/critical) and `category` (resource/network/availability/database/monitoring) |
| No alert may fire on a single scrape failure | Minimum `for: 2m` on all alerts; most use `for: 5m` |
| Critical alerts must have shorter `for` durations | Critical: 2m; Warning: 5m |
| Alert expressions must use `rate()` not raw counters | All counter-based alerts use `rate()` over a 5m window |

---

### 3.3 Alertmanager Routing and Inhibition

#### Rationale

The Alertmanager configuration implements a **severity-based routing tree** with **inhibition rules** to prevent alert storms — a common failure mode where a single root cause (e.g., instance failure) triggers dozens of downstream alerts, overwhelming operators and obscuring the root cause.

Key design decisions:

- **Grouping** — Alerts are grouped by `alertname`, `severity`, and `category`. This ensures that multiple instances triggering the same alert are batched into a single notification rather than generating one email per instance.
- **Inhibition** — `InstanceDown` suppresses all other alerts for the same instance. `CriticalCPUUsage` suppresses `HighCPUUsage`. This ensures operators see the root-cause alert first.
- **Differential Timing** — Critical alerts use `group_wait: 10s` and `repeat_interval: 1h`; warning alerts use `group_wait: 30s` and `repeat_interval: 4h`. Critical issues are surfaced faster and re-notified more frequently.

#### Procedure

1. Define the routing tree in [`alertmanager.yml`](../prometheus/alertmanager.yml) with a default receiver (`email-alerts`) and child routes for `severity: critical`.
2. Configure AWS SES as the SMTP smart host (`email-smtp.<region>.amazonaws.com:587`).
3. Configure AWS SNS as an optional secondary receiver for critical alerts.
4. Define inhibition rules that suppress lower-severity alerts when higher-severity alerts for the same instance are firing.
5. Validate the configuration using `amtool check-config`.

#### Standards

| Standard | Implementation |
|----------|---------------|
| Critical alerts must notify faster than warnings | Critical: `group_wait: 10s`, `repeat_interval: 1h`; Warning: `group_wait: 30s`, `repeat_interval: 4h` |
| InstanceDown must inhibit all other alerts | Inhibition rule matching `alertname: InstanceDown` as source |
| All notifications must include resolved messages | `send_resolved: true` on all receivers |
| Email subject must include severity and alert name | `[AWS Cloud Sentinel] {{ .GroupLabels.severity | toUpper }}: {{ .GroupLabels.alertname }}` |

---

### 3.4 Grafana Dashboard Design Standards

#### Rationale

The six Grafana dashboards follow a **hierarchical information architecture** designed for progressive disclosure:

- **Level 1 — Home/Summary** — High-level health indicators (stat panels) and aggregate trends. Designed for a 30-second scan by a team lead or manager.
- **Level 2 — Domain Dashboards** — Detailed metrics for a specific domain (Network, EC2, RDS, Security, Alerting). Designed for deep-dive investigation by an on-call engineer.
- **Level 3 — Ad-hoc Exploration** — Prometheus UI and Grafana Explore mode for raw PromQL queries.

All dashboards are **provisioned declaratively** via Grafana's file-based provisioning system, ensuring they survive instance rebuilds and can be version-controlled alongside the infrastructure code.

#### Procedure

1. Design each dashboard as a JSON model with:
   - `uid` — Unique identifier for cross-dashboard linking.
   - `refresh` — Set to `10s` for near-real-time updates.
   - `tags` — Categorized for searchability (`cloud-sentinel`, domain tag).
   - `links` — Navigation links to sibling dashboards and back to Home.
2. Place dashboard JSON files in [`grafana/dashboards/`](../grafana/dashboards/).
3. Configure the dashboard provider in [`dashboard-provider.yml`](../grafana/provisioning/dashboards/dashboard-provider.yml) with `disableDeletion: true` and `allowUiUpdates: false` to prevent drift between the provisioned state and runtime modifications.
4. Configure the Prometheus datasource in [`prometheus.yml`](../grafana/provisioning/datasources/prometheus.yml) with `isDefault: true` and appropriate time interval settings.

#### Standards

| Standard | Implementation |
|----------|---------------|
| Dashboards must be provisioned, not manually created | File-based provisioning with `updateIntervalSeconds: 30` |
| Dashboards must not be editable via UI | `allowUiUpdates: false` to enforce GitOps workflow |
| Every dashboard must link back to Home | `links` array with `type: dashboards`, `url: /d/home-summary` |
| Time series panels must use recording rules where available | Panels reference `instance:cpu_utilization:rate5m` rather than raw PromQL |
| Stat panels must use color thresholds | Green (< 80%), orange (80–90%), red (> 90%) for resource metrics |

---

## Security and Network Architecture Methodology

### 4.1 Defense-in-Depth Network Segmentation

#### Rationale

The network architecture implements a **defense-in-depth** model with four distinct security perimeters:

1. **AWS Account Boundary** — The outermost perimeter. IAM policies and GuardDuty operate at this level.
2. **VPC Boundary** — The VPC isolates all resources from other VPCs and the public internet. The only ingress points are the Internet Gateway (filtered by security groups) and the NAT Gateway (outbound-only).
3. **Subnet Boundary** — The public/private subnet split ensures that application and data tier resources have no public IP addresses and cannot receive unsolicited inbound traffic from the internet.
4. **Security Group Boundary** — Each instance type has a dedicated security group with allow-listed ingress rules. The bastion is the only instance reachable via SSH from the internet; all other SSH access must proxy through the bastion.

This layered approach means an attacker must compromise four independent controls to reach the RDS database from the internet.

#### Procedure

1. Define the VPC with `enable_dns_support = true` and `enable_dns_hostnames = true` for internal DNS resolution.
2. Create the public subnet with `map_public_ip_on_launch = true` for the bastion and monitoring hub.
3. Create the private subnet with `map_public_ip_on_launch = false` (default) for the web server and RDS.
4. Configure four security groups with the following ingress rules:

| Security Group | Allowed Ingress | Rationale |
|---------------|-----------------|-----------|
| **Bastion** | SSH from `allowed_ssh_cidrs` | Single entry point; restrict to operator IP in production |
| **Monitoring Hub** | SSH from bastion SG; Grafana (:3000) and Prometheus (:9090) from `allowed_grafana_cidrs`; Node Exporter (:9100) and CloudWatch Exporter (:9106) from VPC CIDR | UI access restricted; metrics scraping open within VPC |
| **Web Server** | SSH from bastion SG; HTTP (:80) and Node Exporter (:9100) from monitoring hub SG; iPerf3 (:5201) from monitoring hub SG | No internet exposure; only monitoring hub can scrape |
| **RDS** | MySQL (:3306) from web server SG and monitoring hub SG | Database only accessible to application and monitoring tiers |

#### Standards

| Standard | Implementation |
|----------|---------------|
| No security group may allow `0.0.0.0/0` to non-public services | SSH restricted to bastion; DB restricted to specific SGs |
| All security groups must have descriptive names and descriptions | `${project_name}-<role>-sg` naming convention |
| Egress must be unrestricted for OS updates | `egress` rule allowing all outbound to `0.0.0.0/0` |
| Security group rules must reference other SGs, not IPs, for internal traffic | `security_groups = [aws_security_group.bastion.id]` not CIDR blocks |

---

### 4.2 Identity and Access Management Standards

#### Rationale

The IAM strategy follows the principle of **least privilege**: each EC2 instance receives only the permissions required for its specific role, and no more. This is implemented through:

- **Separate IAM Roles per Instance Type** — The monitoring hub role has CloudWatch read, RDS describe, GuardDuty read, SNS publish, and SES send permissions. The web server role has only CloudWatch write and CloudWatch Logs permissions.
- **Instance Profiles, Not Static Credentials** — No AWS access keys are stored on any instance. All AWS API calls use the instance's IAM role via the EC2 metadata service, which automatically rotates credentials.
- **No `*` Resource Wildcards (Where Possible)** — The SNS publish permission is scoped to the specific SNS topic ARN created by the security module.

#### Procedure

1. Define IAM roles with `assume_role_policy` allowing `ec2.amazonaws.com` to assume the role.
2. Define IAM policies with explicit `Action` and `Resource` constraints.
3. Attach policies to roles using `aws_iam_role_policy_attachment`.
4. Create instance profiles that wrap the roles.
5. Pass instance profile names to the EC2 module, which attaches them to instances at launch.

#### Standards

| Standard | Implementation |
|----------|---------------|
| One IAM role per instance type, not one shared role | `monitoring_hub` role and `web_server` role are distinct |
| Policies must use explicit actions, not `*` | Each policy lists specific `cloudwatch:`, `rds:`, `ec2:`, `guardduty:`, `sns:`, `ses:` actions |
| SNS publish must be scoped to the specific topic | `Resource = var.sns_topic_arn` not `Resource = "*"` |
| No IAM users or access keys for application access | All AWS API access via instance profiles |

---

### 4.3 Encryption and Data Protection

#### Rationale

Encryption is applied at rest and in transit for all sensitive data paths:

- **At Rest** — RDS storage (KMS CMK), S3 Flow Log bucket (SSE-KMS), SNS topic (KMS), EBS root volumes (default EBS encryption). A single KMS key is used for operational simplicity, with key rotation enabled.
- **In Transit** — All inter-service communication within the VPC is encrypted at the network level via AWS's internal network encryption. External access to Grafana and Prometheus UIs is over HTTP (with the assumption that a TLS termination layer — ALB/CloudFront — would be added for production).

#### Procedure

1. Create a KMS key with `enable_key_rotation = true` and a 7-day deletion window.
2. Create a KMS alias (`alias/aws-cloud-sentinel-key`) for human-readable reference.
3. Pass the KMS key ARN to the RDS module (`kms_key_id`) and the VPC module (`flow_log_kms_key_arn`).
4. Enable default EBS encryption at the AWS account level, or set `encrypted = true` on each `root_block_device`.
5. Configure the S3 bucket for Flow Logs with `aws:kms` SSE algorithm referencing the KMS key.

#### Standards

| Standard | Implementation |
|----------|---------------|
| KMS key rotation must be enabled | `enable_key_rotation = true` |
| KMS key must have a deletion window | `deletion_window_in_days = 7` |
| All S3 buckets must block public access | Four `block_public_*` settings all `true` |
| RDS storage encryption is mandatory | `storage_encrypted = true` with KMS key |
| EBS volume encryption is mandatory | `encrypted = true` on all root block devices |

---

### 4.4 Threat Detection and Audit Logging

#### Rationale

AWS GuardDuty provides continuous threat detection without the operational overhead of managing a SIEM. It analyzes VPC Flow Logs, CloudTrail events, and DNS logs to detect reconnaissance, instance compromise, and cryptocurrency mining. Findings are published every 15 minutes and can be integrated into the Prometheus alerting pipeline via a custom exporter or Lambda function.

VPC Flow Logs provide a complementary audit trail for manual investigation. By capturing ALL traffic at the VPC level and storing it in a KMS-encrypted S3 bucket with lifecycle expiration, the project maintains a cost-effective security audit capability.

#### Procedure

1. Enable GuardDuty in the target AWS region via the `aws_guardduty_detector` resource with `finding_publishing_frequency = "FIFTEEN_MINUTES"`.
2. Create the Flow Log S3 bucket with SSE-KMS encryption, public access block, and a 30-day lifecycle expiration rule.
3. Create the VPC Flow Log with `traffic_type = "ALL"` and `log_destination_type = "s3"`.
4. (Future enhancement) Deploy a Lambda function to parse GuardDuty findings and expose them as Prometheus metrics via a pushgateway or custom exporter endpoint.

#### Standards

| Standard | Implementation |
|----------|---------------|
| GuardDuty must be enabled in every deployment region | `enable_guardduty = true` (default) |
| GuardDuty findings must be published at 15-minute frequency | `finding_publishing_frequency = "FIFTEEN_MINUTES"` |
| Flow Logs must capture ALL traffic | `traffic_type = "ALL"` |
| Flow Logs must use the standard v5 log format | 16-field format including `srcaddr`, `dstaddr`, `action`, `log-status` |
| Flow Log bucket must have a lifecycle policy | 30-day default expiration; configurable |

---

## Deployment Methodology

### 5.1 Declarative Provisioning Pipeline

#### Rationale

The deployment methodology follows a **GitOps-inspired declarative pipeline** where the Git repository is the single source of truth for all infrastructure and configuration state. This approach provides:

- **Reproducibility** — Any operator can recreate the entire environment from the repository alone, given AWS credentials.
- **Auditability** — Every infrastructure change is captured as a Git commit with author, timestamp, and diff.
- **Rollback Capability** — Reverting to a previous commit and running `terraform apply` restores the previous infrastructure state.

The pipeline has two stages: **Terraform** provisions the cloud resources (VPC, EC2, RDS, IAM, security groups), and **Ansible** (or manual user-data) configures the software stack on the provisioned instances.

#### Procedure

1. **Source** — Clone the repository and create `terraform.tfvars` from the example file.
2. **Init** — `terraform init` downloads providers and modules.
3. **Plan** — `terraform plan` generates an execution plan. Review for unexpected resource changes.
4. **Apply** — `terraform apply` provisions all ~25 AWS resources. This stage takes 8–12 minutes.
5. **Configure** — Run the Ansible playbook (or rely on user-data bootstrap) to deploy Prometheus/Grafana configs and dashboards.
6. **Verify** — Run the validation tests (iPerf3, CPU stress) to confirm the system is operational.

#### Standards

| Standard | Implementation |
|----------|---------------|
| `terraform.tfvars` must never be committed | Listed in `.gitignore`; only `.example` file is versioned |
| `terraform plan` must be reviewed before every apply | Documented as a required step in the deployment guide |
| All Terraform changes must go through `plan` → review → `apply` | No `-auto-approve` in production; manual confirmation required |
| Provider versions must be pinned | `required_providers` block with version constraints |

---

### 5.2 Bootstrap and Configuration Management

#### Rationale

The EC2 user-data script ([`user-data.sh.tpl`](../terraform/modules/ec2/templates/user-data.sh.tpl)) serves as the **first-stage bootstrap**, installing all binaries and creating systemd units. This approach was chosen over pre-built AMIs (e.g., Packer) for the following reasons:

- **Transparency** — The bootstrap script is human-readable and version-controlled. Operators can audit exactly what software is installed and how it is configured.
- **Flexibility** — Software versions are parameterized via Terraform variables, allowing operators to upgrade Prometheus or Grafana by changing a single variable and re-applying.
- **Simplicity** — Eliminates the need for an AMI build pipeline, reducing the toolchain complexity for SME operators.

For production environments, the recommended evolution path is to replace the user-data bootstrap with an **Ansible playbook** that runs post-provisioning. This enables idempotent configuration management, faster instance launches (pre-built AMI), and more sophisticated configuration templating.

#### Procedure

1. The user-data script is templated with `templatefile()` in the EC2 module, receiving the instance `role` and all software version variables.
2. On first boot, `cloud-init` executes the script, which:
   - Updates system packages (`dnf update -y`).
   - Installs base dependencies (Docker, Git, curl, wget, jq, Nginx, iPerf3, stress-ng).
   - Downloads and installs Prometheus, Alertmanager, Grafana, Node Exporter, and CloudWatch Exporter at the specified versions.
   - Creates systemd unit files for each service.
   - Enables and starts all services.
3. The script logs all output to `/var/log/user-data.log` for debugging.

#### Standards

| Standard | Implementation |
|----------|---------------|
| Bootstrap must be idempotent | Script uses `set -e` and checks for existing installations |
| All services must run as systemd units | No background processes; all managed by systemd with `Restart=always` |
| Software versions must be parameterized | Version variables in Terraform, passed to template |
| Bootstrap must log all output | `exec > >(tee /var/log/user-data.log)` |

---

### 5.3 Validation and Acceptance Testing

#### Rationale

Validation testing confirms that the deployed system meets its functional requirements before being declared operational. Two categories of tests are employed:

- **Network Throughput Testing (iPerf3)** — Validates that the VPC network configuration (security groups, route tables) permits the expected traffic flows and that network performance meets baseline expectations.
- **Alerting Pipeline Testing (CPU Stress)** — Validates the end-to-end alerting pipeline: metric collection → threshold breach → alert firing → Alertmanager routing → notification delivery.

#### Procedure

1. **iPerf3 Test** — Execute [`iperf3-test.sh`](../scripts/iperf3-test.sh) from the monitoring hub, targeting the web server's private IP. The script runs five test scenarios (TCP, TCP reverse, UDP, parallel streams, latency) and logs results. Correlate throughput data with the Network Performance dashboard.
2. **CPU Stress Test** — Execute `stress-ng --cpu 2 --timeout 600s` on the web server. Verify:
   - After ~5 minutes: `HighCPUUsage` alert fires (warning).
   - After ~7 minutes: `CriticalCPUUsage` alert fires (critical).
   - Alert appears on the Alerting Overview dashboard.
   - Email notification received via SES.
   - After stress ends: alerts resolve, resolution emails received.
3. **RDS Connectivity Test** — Verify the Blackbox Exporter TCP probe to the RDS endpoint shows `probe_success = 1` on the Prometheus targets page.

#### Standards

| Standard | Implementation |
|----------|---------------|
| Network tests must cover TCP, UDP, and parallel streams | 5-test iPerf3 suite |
| Alert tests must validate the full pipeline | Metric → Alert → Notification → Resolution |
| All test results must be documented | Results logged to `iperf3-results/` directory |
| Tests must be repeatable | Scripts are idempotent and parameterized |

---

## Incident Response Methodology

### 6.1 Alert Triage and Severity Classification

#### Rationale

The incident response methodology is derived from the **Site Reliability Engineering (SRE)** discipline, adapted for SME operational constraints where a dedicated 24/7 NOC is not feasible. The methodology prioritizes:

- **Clear Severity Classification** — Every alert is pre-classified as `warning` or `critical` at rule definition time, removing ambiguity during triage.
- **Predefined Response Procedures** — The [Operational Runbook](operational-runbook.md) contains step-by-step response procedures for every alert, reducing the cognitive load on the responding engineer.
- **Time-Bound Response Targets** — Critical alerts require response within 15 minutes; warning alerts within 1 hour. These targets are realistic for SME teams and provide a clear metric for operational performance.

#### Procedure

1. When an alert fires, the on-call engineer receives an email (and optionally SMS) notification.
2. The engineer opens the Alerting Overview dashboard in Grafana to see all currently firing alerts.
3. For each alert, the engineer follows the corresponding procedure in the [Operational Runbook](operational-runbook.md).
4. If the procedure does not resolve the issue within the response target, the engineer escalates per the escalation matrix.

#### Standards

| Standard | Implementation |
|----------|---------------|
| Every alert must have a documented response procedure | 7 alert-specific procedures in the operational runbook |
| Response times must be defined and measured | Critical: 15 min; Warning: 1 hour |
| All alerts must be triaged, not ignored | No alert suppression without documented justification |

---

### 6.2 Escalation and Communication Protocols

#### Rationale

A three-tier escalation matrix ensures that unresolved incidents receive appropriate attention without overwhelming senior staff with routine alerts.

#### Procedure

1. **L1 — On-Call Engineer** receives all alerts. Responsible for initial triage and resolution.
2. **L2 — Team Lead** is contacted if a critical alert remains unresolved after 30 minutes. The team lead can allocate additional resources or approve emergency changes.
3. **L3 — Engineering Manager** is contacted for major outages exceeding 1 hour or any confirmed security incident. The manager handles stakeholder communication and post-incident review scheduling.

#### Standards

| Standard | Implementation |
|----------|---------------|
| Escalation must be time-based, not discretionary | L2 at 30 min for critical; L3 at 1 hour or security incident |
| All escalations must be documented | Incident log with timestamps of each escalation |
| Stakeholder communication is an L3 responsibility | Engineering manager handles external communication |

---

### 6.3 Post-Incident Review and Continuous Improvement

#### Rationale

Every critical alert should trigger a **blameless post-incident review** focused on identifying systemic improvements rather than assigning individual blame. The review output is a set of actionable prevention items that feed back into the alert rules, runbook procedures, or infrastructure configuration.

#### Procedure

1. Within 48 hours of a critical incident resolution, the responding engineer drafts a post-incident review using the template in the [Operational Runbook](operational-runbook.md).
2. The review is discussed in a team meeting. The focus is on:
   - What in the system allowed this incident to occur?
   - Was the alert timely and actionable?
   - Did the runbook procedure work? If not, what needs to change?
   - What preventative measure would stop this class of incident from recurring?
3. Action items are tracked to completion. Common outcomes include:
   - Adjusting alert thresholds to reduce false positives.
   - Adding new alerts for precursor conditions.
   - Updating runbook procedures with additional diagnostic steps.
   - Implementing infrastructure changes (e.g., increasing instance size, enabling Multi-AZ).

#### Standards

| Standard | Implementation |
|----------|---------------|
| Every critical incident must have a post-incident review | Mandatory within 48 hours |
| Reviews must be blameless | Focus on systemic causes, not individual error |
| Every review must produce at least one action item | Prevention items tracked to completion |
| Runbook must be updated when procedures are found inadequate | Runbook is a living document |

---

## Reproducibility and Governance

### Version Control Standards

| Artifact | Repository Location | Rationale |
|----------|-------------------|-----------|
| Terraform modules | `terraform/modules/` | Infrastructure as code; versioned with semantic commits |
| Prometheus configs | `prometheus/` | Monitoring configuration as code |
| Grafana dashboards | `grafana/dashboards/` | Dashboard as code; JSON models |
| Documentation | `docs/` | Markdown; rendered by GitHub/GitLab |
| Scripts | `scripts/` | Validation and testing utilities |

### Change Management

1. All changes to infrastructure or configuration must be proposed via pull request.
2. Pull requests must include a `terraform plan` output (for Terraform changes) or a description of the expected behavioral change (for config changes).
3. At least one other team member must review and approve the pull request.
4. After merge, changes are applied via the deployment pipeline (`terraform apply` or Ansible playbook execution).

### Environment Promotion

For multi-environment deployments (dev → staging → prod):

1. Maintain separate `terraform.tfvars` files for each environment.
2. Use Terraform workspaces or separate state files/backends per environment.
3. Promote changes through environments sequentially: validate in dev, integration-test in staging, deploy to prod.
4. Production deployments require an additional approval step.

### Compliance with Project Objectives

Every methodological decision in this document is traceable to one or more of the project's seven core objectives:

| Objective | Primary Methodology Section |
|-----------|---------------------------|
| Network Topology Design | §2.2 VPC and Network Provisioning Standards |
| Metric Collection | §3.1 Metric Collection Strategy |
| Dynamic Visualization | §3.4 Grafana Dashboard Design Standards |
| Automated Alerting | §3.2 Alert Rule Engineering, §3.3 Alertmanager Routing |
| Security Integration | §4.1–4.4 Security and Network Architecture |
| System Validation | §5.3 Validation and Acceptance Testing |
| Scalability Analysis | Architecture doc §7, Deployment §5.1 |

---

*Document version: 1.0 — Last updated: 2026-05-13*