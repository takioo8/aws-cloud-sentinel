# AWS Cloud Sentinel — AIOps Feature Plan

## Document Information

| Field | Value |
|-------|-------|
| **Document Version** | 2.0 |
| **Last Updated** | 2026-05-13 |
| **Status** | Draft |
| **Author** | AWS Cloud Sentinel Team |
| **Repository** | [`aws-cloud-sentinel`](../) |

---

## Table of Contents

1. [Executive Summary](#executive-summary)
2. [AIOps Vision & Strategy](#aiops-vision--strategy)
3. [Current State (v1.0) — The Data Foundation](#current-state-v10--the-data-foundation)
4. [AIOps Feature Architecture](#aiops-feature-architecture)
5. [Horizon 1: Intelligent Observability (0–3 Months)](#horizon-1-intelligent-observability-03-months)
6. [Horizon 2: Automated Response (3–6 Months)](#horizon-2-automated-response-36-months)
7. [Horizon 3: Predictive Operations (6–12 Months)](#horizon-3-predictive-operations-612-months)
8. [AI/ML Technology Stack](#aiml-technology-stack)
9. [Feature Dependency Graph](#feature-dependency-graph)
10. [Resource Estimation](#resource-estimation)
11. [Risk Register](#risk-register)
12. [Change Log](#change-log)

---

## Executive Summary

AWS Cloud Sentinel v1.0 delivers a functional hub-and-spoke monitoring architecture with Prometheus, Grafana, and Alertmanager — but it operates on **static thresholds and manual response**. Modern cloud environments generate too much telemetry for humans to process effectively. The next evolution of Cloud Sentinel transforms it from a passive monitoring tool into an **AIOps platform** — one that learns from data, predicts failures before they occur, and automates incident response with intelligent decision-making.

This feature plan defines the AIOps roadmap across three horizons:

| Horizon | Timeframe | AIOps Theme | Key Deliverables |
|---------|-----------|-------------|-----------------|
| **Horizon 1** | 0–3 months | Intelligent Observability | ML anomaly detection, metric forecasting, smart alert correlation, NLP querying, dynamic baselining |
| **Horizon 2** | 3–6 months | Automated Response | AI-driven incident response, root cause analysis, self-healing, ChatOps assistant, predictive capacity |
| **Horizon 3** | 6–12 months | Predictive Operations | Cost intelligence, security threat prediction, SLA forecasting, knowledge graph, cross-region analytics |

The end state is a system that **sees, thinks, and acts** — reducing Mean Time to Detection (MTTD) by 90% and Mean Time to Resolution (MTTR) by 80% through AI-driven automation.

---

## AIOps Vision & Strategy

### The AIOps Maturity Model

Cloud Sentinel's AIOps journey follows the Gartner AIOps maturity model:

```
Level 1: Descriptive ──► Level 2: Diagnostic ──► Level 3: Predictive ──► Level 4: Prescriptive
    (v1.0)               (Horizon 1)               (Horizon 2)              (Horizon 3)
```

| Level | Capability | Cloud Sentinel Implementation |
|-------|-----------|------------------------------|
| **1 — Descriptive** | What happened? | Dashboards, alerts, metrics visualization (v1.0) |
| **2 — Diagnostic** | Why did it happen? | Anomaly detection, alert correlation, root cause suggestions |
| **3 — Predictive** | What will happen? | Metric forecasting, capacity prediction, SLA breach prediction |
| **4 — Prescriptive** | What should we do? | Automated remediation, self-healing, intelligent runbooks |

### Core AIOps Principles

1. **Learn Before You Act** — Every ML model trains on at least 7 days of historical data before generating alerts or actions.
2. **Human-in-the-Loop for Critical Actions** — Automated remediations that affect production workloads require confidence scores ≥ 85% or explicit human approval.
3. **Explainability Over Black Boxes** — Every AI-driven decision includes a human-readable explanation (e.g., "CPU forecast exceeds 90% because of a 3-day upward trend matching last month's batch processing pattern").
4. **Open-Source First** — All AI/ML components use open-source libraries (Prophet, scikit-learn, Isolation Forest, Prometheus ML metrics) to avoid vendor lock-in.
5. **SME-Accessible AI** — Models run on the existing t3.medium monitoring hub; no GPU instances or expensive SaaS subscriptions required.

### AIOps Data Pipeline

```
┌──────────────┐    ┌────────────────┐    ┌─────────────────┐    ┌──────────────┐
│  Prometheus   │───▶│  Feature Store  │───▶│  ML Inference    │───▶│  Action      │
│  TSDB         │    │  (Prometheus    │    │  Engine          │    │  Engine      │
│  (metrics)    │    │   recording     │    │  (Python/Flask)  │    │  (Alertman-  │
│               │    │   rules +       │    │                  │    │   ger +      │
│  CloudWatch   │    │   rollups)      │    │  • Prophet       │    │   Lambda)    │
│  Logs         │    │                 │    │  • Isolation     │    │              │
│  (logs)       │    │                 │    │    Forest        │    │  • Alert     │
│               │    │                 │    │  • scikit-learn  │    │  • Remediate │
│  GuardDuty    │    │                 │    │  • Custom models │    │  • Predict   │
│  (findings)   │    │                 │    │                  │    │  • Notify    │
└──────────────┘    └────────────────┘    └─────────────────┘    └──────────────┘
```

---

## Current State (v1.0) — The Data Foundation

### Implemented Features

| Feature | Status | Location |
|---------|--------|----------|
| Terraform VPC module (public/private subnets, NAT, IGW, Flow Logs) | ✅ Complete | [`terraform/modules/vpc/`](../terraform/modules/vpc/) |
| Terraform EC2 module (monitoring hub, web server, bastion) | ✅ Complete | [`terraform/modules/ec2/`](../terraform/modules/ec2/) |
| Terraform RDS module (MySQL 8.0, KMS-encrypted, single-AZ) | ✅ Complete | [`terraform/modules/rds/`](../terraform/modules/rds/) |
| Terraform Security module (IAM, SGs, KMS, GuardDuty, SNS) | ✅ Complete | [`terraform/modules/security/`](../terraform/modules/security/) |
| Prometheus configuration (7 scrape jobs, 20 alert rules, 15 recording rules) | ✅ Complete | [`prometheus/`](../prometheus/) |
| Alertmanager configuration (SES/SNS routing, inhibition rules) | ✅ Complete | [`prometheus/alertmanager.yml`](../prometheus/alertmanager.yml) |
| CloudWatch Exporter (RDS + EC2 metrics) | ✅ Complete | [`exporters/cloudwatch-exporter.yml`](../exporters/cloudwatch-exporter.yml) |
| 6 Grafana dashboards (Home, Network, EC2, RDS, Security, Alerting) | ✅ Complete | [`grafana/dashboards/`](../grafana/dashboards/) |
| Grafana provisioning (datasource + dashboard provider) | ✅ Complete | [`grafana/provisioning/`](../grafana/provisioning/) |
| iPerf3 validation script (5-test suite) | ✅ Complete | [`scripts/iperf3-test.sh`](../scripts/iperf3-test.sh) |
| FIS experiment template (CPU stress) | ✅ Complete | [`scripts/fis-experiment.json`](../scripts/fis-experiment.json) |
| Architecture documentation | ✅ Complete | [`docs/architecture.md`](architecture.md) |
| Deployment guide | ✅ Complete | [`docs/deployment-guide.md`](deployment-guide.md) |
| Operational runbook | ✅ Complete | [`docs/operational-runbook.md`](operational-runbook.md) |
| Methodology documentation | ✅ Complete | [`docs/methodology.md`](methodology.md) |
| EC2 user-data bootstrap | ✅ Complete | [`terraform/modules/ec2/templates/user-data.sh.tpl`](../terraform/modules/ec2/templates/user-data.sh.tpl) |

### AIOps Readiness Assessment

v1.0 provides the essential **data foundation** for AIOps but lacks intelligence:

| AIOps Prerequisite | v1.0 Status | Gap |
|--------------------|-------------|-----|
| High-frequency metric collection (15s intervals) | ✅ Prometheus scrape | — |
| Multi-source telemetry (host, network, DB, security) | ✅ 7 scrape jobs | — |
| Historical data retention | ⚠️ 30-day TSDB only | Need long-term storage for ML training |
| Labeled alert history | ❌ No alert log storage | Need alert persistence for supervised learning |
| Anomaly detection | ❌ Static thresholds only | Need ML-based anomaly models |
| Forecasting | ❌ None | Need time-series prediction |
| Automated response | ❌ Manual only | Need remediation automation |
| NLP interface | ❌ None | Need natural language querying |

---

## AIOps Feature Architecture

All 18 features interconnect through a shared AI/ML inference layer that consumes Prometheus metrics and produces predictions, anomalies, and actions:

```
                              ┌──────────────────────────────┐
                              │     AIOps Inference Engine    │
                              │  (Python/Flask on monitoring  │
                              │   hub, port 9108)             │
                              │                              │
                              │  ┌────────────────────────┐  │
                              │  │  Model Registry         │  │
                              │  │  • Prophet (forecast)   │  │
                              │  │  • Isolation Forest     │  │
                              │  │    (anomaly)            │  │
                              │  │  • DBSCAN (clustering)  │  │
                              │  │  • Custom ensemble      │  │
                              │  └───────────┬────────────┘  │
                              └──────────────┼───────────────┘
                                             │
          ┌──────────────────────────────────┼──────────────────────────────────┐
          │                                  │                                  │
          ▼                                  ▼                                  ▼
┌──────────────────┐              ┌──────────────────┐              ┌──────────────────┐
│  Horizon 1       │              │  Horizon 2       │              │  Horizon 3       │
│  Intelligent     │              │  Automated       │              │  Predictive      │
│  Observability   │              │  Response        │              │  Operations      │
│                  │              │                  │              │                  │
│  F-01 Anomaly    │              │  F-07 AI IR      │              │  F-13 Cost Intel │
│  F-02 Forecast   │              │  F-08 Smart Route│              │  F-14 Security   │
│  F-03 AI Dash    │              │  F-09 RCA Engine │              │  F-15 Perf Pred  │
│  F-04 Correlation│              │  F-10 Self-Heal  │              │  F-16 SLO Mgmt   │
│  F-05 NLP Query  │              │  F-11 ChatOps    │              │  F-17 Cross-Reg  │
│  F-06 Baselining │              │  F-12 Pred Cap   │              │  F-18 Knowledge  │
└──────────────────┘              └──────────────────┘              └──────────────────┘
```

---

## Horizon 1: Intelligent Observability (0–3 Months)

### Theme: From Static Thresholds to ML-Driven Insight

Transform Cloud Sentinel from a "dumb" threshold-based monitor into an intelligent system that learns normal behavior, detects subtle anomalies, forecasts future states, and understands natural language queries.

---

### F-01: ML-Powered Anomaly Detection Engine

| Attribute | Detail |
|-----------|--------|
| **ID** | F-01 |
| **Priority** | P0 — Critical |
| **Effort** | Large (5–8 days) |
| **Dependencies** | None (v1.0 Prometheus data is sufficient) |
| **AIOps Level** | Diagnostic (Level 2) |

**Problem:** All 20 alert rules in v1.0 use static thresholds (`CPU > 80%`, `memory > 85%`). Static thresholds fail in three critical ways: (a) they don't account for diurnal patterns — 60% CPU at 3 AM is anomalous but 60% at 3 PM is normal; (b) they miss slow-burn issues like memory leaks that grow 0.5%/hour over days; (c) they generate alert storms during known batch windows.

**Proposed Solution:**

1. Deploy an **AIOps Inference Engine** as a Python/Flask service on the monitoring hub (port `:9108`), managed by systemd.
2. Implement three complementary anomaly detection models:
   - **Isolation Forest** — Unsupervised anomaly detection on multi-dimensional metric vectors (CPU, memory, disk I/O, network throughput simultaneously). Trained on 7-day rolling windows. Detects multivariate anomalies that single-metric thresholds miss.
   - **Prophet Changepoint Detection** — Facebook Prophet's built-in changepoint detection identifies trend changes (e.g., memory usage slope shifts from 0.1%/hr to 0.8%/hr, indicating a leak).
   - **DBSCAN Clustering** — Density-based clustering on hourly metric aggregates identifies outlier hours that deviate from normal operational patterns.
3. Expose anomaly scores as Prometheus metrics at `/metrics`:
   - `cloudsentinel_anomaly_score{metric="cpu_usage", instance="web-1"}` (0.0–1.0, where > 0.7 is anomalous)
   - `cloudsentinel_changepoint_detected{metric="memory_usage", instance="web-1"}` (0 or 1)
   - `cloudsentinel_outlier_hour{metric="network_bytes", instance="web-1"}` (0 or 1)
4. Add 6 new Prometheus alert rules based on anomaly scores:
   - `AnomalousCPUPattern` — anomaly_score > 0.8 for 10 minutes
   - `AnomalousMemoryGrowth` — changepoint detected AND slope > 0.5%/hr for 2 hours
   - `AnomalousDiskIO` — anomaly_score > 0.85 for 15 minutes
   - `AnomalousNetworkTraffic` — outlier_hour == 1 AND bytes 3x above hourly median
   - `AnomalousRDSConnections` — anomaly_score > 0.8 for 10 minutes
   - `MultivariateAnomalyDetected` — 3+ metrics simultaneously anomalous
5. Store model training metrics (training duration, contamination fraction, silhouette score) for model health monitoring.

**Acceptance Criteria:**
- [ ] AIOps Inference Engine running on monitoring hub, exposing metrics on `:9108`
- [ ] Anomaly scores visible in Prometheus for all monitored instances
- [ ] Anomaly-based alerts fire for genuine deviations, not normal diurnal patterns
- [ ] False positive rate < 15% after 2 weeks of baseline training
- [ ] Model retraining occurs automatically every 24 hours
- [ ] Model health metrics (training success, data freshness) monitored

**Files Affected:**
- New: [`aiops/inference-engine/`](../aiops/inference-engine/) — Flask application
- New: [`aiops/inference-engine/models/anomaly_detector.py`](../aiops/inference-engine/models/anomaly_detector.py)
- New: [`aiops/inference-engine/models/changepoint_detector.py`](../aiops/inference-engine/models/changepoint_detector.py)
- New: [`aiops/inference-engine/models/outlier_detector.py`](../aiops/inference-engine/models/outlier_detector.py)
- New: [`aiops/inference-engine/requirements.txt`](../aiops/inference-engine/requirements.txt)
- New: [`aiops/inference-engine/systemd/aiops-engine.service`](../aiops/inference-engine/systemd/aiops-engine.service)
- Modify: [`prometheus/prometheus.yml`](../prometheus/prometheus.yml) — add `aiops_engine` scrape job
- Modify: [`prometheus/alert.rules.yml`](../prometheus/alert.rules.yml) — add 6 anomaly alert rules
- Modify: [`terraform/modules/ec2/templates/user-data.sh.tpl`](../terraform/modules/ec2/templates/user-data.sh.tpl) — install Python deps, start AIOps engine

---

### F-02: Intelligent Metric Forecasting

| Attribute | Detail |
|-----------|--------|
| **ID** | F-02 |
| **Priority** | P0 — Critical |
| **Effort** | Medium (3–5 days) |
| **Dependencies** | F-01 (AIOps Inference Engine infrastructure) |
| **AIOps Level** | Predictive (Level 3) |

**Problem:** Operations teams react to problems after they occur. There is no forward-looking visibility — no way to answer "Will we run out of disk space in the next 24 hours?" or "When will RDS CPU hit 80% at current growth rates?"

**Proposed Solution:**

1. Add a **Prophet-based forecasting module** to the AIOps Inference Engine.
2. For each key metric (CPU, memory, disk, RDS connections, RDS storage), train a Prophet model on 30 days of historical data from Prometheus.
3. Generate 24-hour and 7-day forecasts with 80% and 95% confidence intervals.
4. Expose forecast metrics:
   - `cloudsentinel_forecast_value{metric="cpu_usage", horizon="24h", percentile="50"}` — median forecast
   - `cloudsentinel_forecast_value{metric="cpu_usage", horizon="24h", percentile="95"}` — upper bound
   - `cloudsentinel_forecast_crossing{metric="disk_usage", threshold="90", horizon="24h"}` — hours until threshold crossing
   - `cloudsentinel_forecast_mape{metric="cpu_usage"}` — model accuracy (Mean Absolute Percentage Error)
5. Add 4 predictive alert rules:
   - `DiskFullPredicted` — forecast shows disk > 90% within 48 hours
   - `CPUExhaustionPredicted` — forecast shows CPU > 85% within 24 hours
   - `RDSStoragePredicted` — forecast shows RDS storage > 80% within 7 days
   - `MemoryExhaustionPredicted` — forecast shows memory > 90% within 24 hours
6. Models retrain daily; MAPE tracked to detect model drift.

**Acceptance Criteria:**
- [ ] 24-hour and 7-day forecasts available for all key metrics
- [ ] Forecast accuracy (MAPE) < 15% for CPU, memory, disk metrics
- [ ] Predictive alerts fire 24–48 hours before predicted threshold crossing
- [ ] Forecast confidence intervals visible in Grafana
- [ ] Model retraining completes in < 5 minutes

**Files Affected:**
- New: [`aiops/inference-engine/models/forecast_engine.py`](../aiops/inference-engine/models/forecast_engine.py)
- Modify: [`aiops/inference-engine/requirements.txt`](../aiops/inference-engine/requirements.txt) — add `prophet`
- Modify: [`prometheus/alert.rules.yml`](../prometheus/alert.rules.yml) — add 4 predictive alert rules

---

### F-03: AI-Enhanced Intelligent Dashboards

| Attribute | Detail |
|-----------|--------|
| **ID** | F-03 |
| **Priority** | P1 — High |
| **Effort** | Medium (3–5 days) |
| **Dependencies** | F-01 (anomaly scores), F-02 (forecast data) |
| **AIOps Level** | Diagnostic + Predictive (Levels 2–3) |

**Problem:** Current dashboards show raw metrics — lines on graphs. Operators must mentally correlate multiple panels to understand system health. There is no AI-generated insight layer that tells operators what matters right now.

**Proposed Solution:**

1. Create a new **AI Insights Dashboard** (7th dashboard, UID: `ai-insights`) with AI-native panels:
   - **Anomaly Heatmap** — Calendar heatmap showing anomaly scores by metric × hour; red cells = anomalous periods
   - **Top 5 Anomalous Metrics** — Real-time ranked list of metrics with highest anomaly scores
   - **Forecast Overlay Panels** — CPU, memory, disk panels with 24-hour forecast line + confidence band overlaid on actual data
   - **Threshold Crossing Countdown** — Countdown timers showing "Disk full in 34 hours", "RDS storage exhausted in 6 days"
   - **Model Health Dashboard** — MAPE trends, training duration, data freshness for each ML model
   - **Anomaly Explanation Panel** — When an anomaly fires, show the contributing factors (e.g., "CPU anomaly: 2.3σ above baseline, correlated with 4x network traffic spike")
2. Retrofit existing dashboards with AI overlays:
   - Home/Summary: Add anomaly score sparklines next to each health stat
   - EC2 Host Metrics: Add forecast overlay toggle on CPU and memory panels
   - RDS Metrics: Add storage exhaustion countdown
   - Security Overview: Add anomaly score for network traffic patterns
3. Add an **AI Insights Row** to the Home/Summary dashboard showing the top 3 AI-generated insights.

**Acceptance Criteria:**
- [ ] AI Insights dashboard deployed with 6 AI-native panels
- [ ] Forecast overlays visible on EC2 and RDS dashboards
- [ ] Anomaly heatmap correctly identifies anomalous periods
- [ ] Threshold crossing countdowns accurate within ±2 hours
- [ ] Model health metrics visible and alertable

**Files Affected:**
- New: [`grafana/dashboards/ai-insights.json`](../grafana/dashboards/ai-insights.json)
- Modify: [`grafana/dashboards/home-summary.json`](../grafana/dashboards/home-summary.json) — add AI insights row
- Modify: [`grafana/dashboards/ec2-host-metrics.json`](../grafana/dashboards/ec2-host-metrics.json) — add forecast overlays
- Modify: [`grafana/dashboards/rds-metrics.json`](../grafana/dashboards/rds-metrics.json) — add storage countdown
- Modify: [`grafana/dashboards/security-overview.json`](../grafana/dashboards/security-overview.json) — add anomaly scores
- Modify: [`grafana/provisioning/dashboards/dashboard-provider.yml`](../grafana/provisioning/dashboards/dashboard-provider.yml)

---

### F-04: Intelligent Alert Correlation & Noise Reduction

| Attribute | Detail |
|-----------|--------|
| **ID** | F-04 |
| **Priority** | P1 — High |
| **Effort** | Medium (3–5 days) |
| **Dependencies** | F-01 (anomaly scores) |
| **AIOps Level** | Diagnostic (Level 2) |

**Problem:** When a real incident occurs (e.g., web server CPU saturation), it triggers a cascade of 8–15 related alerts: HighCPU, HighMemory, HighDiskIO, HighNetworkTraffic, HighLatency, BlackboxProbeFail, etc. The on-call engineer must manually correlate these into a single incident. Alert fatigue leads to ignored alerts.

**Proposed Solution:**

1. Implement a **correlation engine** in the AIOps Inference Engine that consumes the Prometheus alert stream (via Alertmanager webhook).
2. Use **DBSCAN clustering** on alert attributes (time, instance, metric family, severity) to group related alerts into incidents.
3. Implement **causal graph analysis** using the project's known topology (web server → RDS, monitoring hub → all targets):
   - If `InstanceDown` fires for the web server, all web-server-related alerts are children of that root cause.
   - If `RDSHighCPU` fires, `RDSHighLatency` and `WebServerHighLatency` are downstream effects.
4. Expose correlation metrics:
   - `cloudsentinel_incident_count` — number of active incidents (not raw alerts)
   - `cloudsentinel_alert_noise_ratio` — ratio of correlated alerts to total alerts (target < 0.3)
   - `cloudsentinel_root_cause_confidence{incident_id="..."}` — confidence score for identified root cause
5. Add a **Correlated Incidents** panel to the Alerting Overview dashboard showing incidents (not individual alerts) with root cause identification.
6. Configure Alertmanager to group correlated alerts into a single notification with a summary: "Incident #42: Web server CPU saturation causing 8 downstream alerts. Root cause: HighCPU on web-1 (confidence: 92%)."

**Acceptance Criteria:**
- [ ] Alert correlation groups related alerts into incidents with > 85% accuracy
- [ ] Root cause identification confidence score visible per incident
- [ ] Alert noise ratio reduced by > 60% (fewer distinct notifications)
- [ ] Correlated incidents visible on Alerting Overview dashboard
- [ ] Incident summary includes root cause hypothesis

**Files Affected:**
- New: [`aiops/inference-engine/models/alert_correlator.py`](../aiops/inference-engine/models/alert_correlator.py)
- New: [`aiops/inference-engine/models/causal_graph.py`](../aiops/inference-engine/models/causal_graph.py)
- Modify: [`prometheus/alertmanager.yml`](../prometheus/alertmanager.yml) — add webhook to AIOps engine
- Modify: [`grafana/dashboards/alerting-overview.json`](../grafana/dashboards/alerting-overview.json) — add correlated incidents panel

---

### F-05: Natural Language Metric Querying (NLP)

| Attribute | Detail |
|-----------|--------|
| **ID** | F-05 |
| **Priority** | P2 — Medium |
| **Effort** | Medium (3–5 days) |
| **Dependencies** | F-01 (AIOps Inference Engine) |
| **AIOps Level** | Diagnostic (Level 2) |

**Problem:** Querying Prometheus requires PromQL knowledge (`rate(node_cpu_seconds_total{mode!="idle"}[5m]) * 100`). SMEs may not have dedicated SREs fluent in PromQL, creating a barrier to ad-hoc investigation.

**Proposed Solution:**

1. Add an **NLP-to-PromQL translation module** to the AIOps Inference Engine.
2. Use a lightweight, open-source approach:
   - **Intent classification** — Map natural language queries to query templates (CPU, memory, disk, network, latency, errors, cost).
   - **Entity extraction** — Extract instance names, time ranges, thresholds from the query.
   - **Template-based PromQL generation** — Fill pre-validated PromQL templates with extracted entities.
3. Expose a `/query` endpoint on the AIOps engine:
   ```
   POST /api/v1/nlp/query
   Body: {"query": "Show me CPU usage for web server over the last hour"}
   Response: {
     "promql": "100 - (avg by(instance)(rate(node_cpu_seconds_total{mode='idle',instance=~'web-.*'}[1h])) * 100)",
     "result": [...],
     "explanation": "CPU usage = 100% - idle CPU % for web server instances over 1 hour"
   }
   ```
4. Supported query patterns (v1):
   - "Show me [metric] for [instance] over the last [time]"
   - "What is the average [metric] for [instance] in the past [time]?"
   - "Is [instance] [metric] above [threshold]?"
   - "Compare [metric] between [instance1] and [instance2]"
   - "What alerts are firing right now?"
   - "Show me the top 5 [metric] consumers"
5. Add a simple **NLP Query Panel** to the AI Insights dashboard with a text input and result display.

**Acceptance Criteria:**
- [ ] 6 query patterns correctly translated to PromQL
- [ ] Query results returned in < 2 seconds
- [ ] Invalid or ambiguous queries return helpful error messages
- [ ] NLP Query Panel functional in AI Insights dashboard
- [ ] Query history logged for audit

**Files Affected:**
- New: [`aiops/inference-engine/models/nlp_engine.py`](../aiops/inference-engine/models/nlp_engine.py)
- New: [`aiops/inference-engine/models/query_templates.py`](../aiops/inference-engine/models/query_templates.py)
- Modify: [`grafana/dashboards/ai-insights.json`](../grafana/dashboards/ai-insights.json) — add NLP query panel

---

### F-06: Automated Dynamic Baselining

| Attribute | Detail |
|-----------|--------|
| **ID** | F-06 |
| **Priority** | P1 — High |
| **Effort** | Small (1–2 days) |
| **Dependencies** | F-01 (anomaly detection), F-02 (forecasting) |
| **AIOps Level** | Diagnostic (Level 2) |

**Problem:** Static alert thresholds (`CPU > 80%`) don't adapt to changing workloads. After a legitimate traffic increase (e.g., new customer onboarding), 80% CPU becomes the new normal, but alerts keep firing. Thresholds must be manually tuned — a maintenance burden.

**Proposed Solution:**

1. Implement **dynamic threshold calculation** in the AIOps engine:
   - For each metric, compute the 7-day rolling 95th percentile as the "normal" upper bound.
   - Set the warning threshold at 1.5× the 95th percentile, critical at 2×.
   - Thresholds update automatically every 24 hours after model retraining.
2. Expose dynamic thresholds as Prometheus metrics:
   - `cloudsentinel_dynamic_threshold{metric="cpu_usage", level="warning"}` — current warning threshold
   - `cloudsentinel_dynamic_threshold{metric="cpu_usage", level="critical"}` — current critical threshold
3. Add recording rules that compare current values to dynamic thresholds:
   - `cpu_usage_vs_dynamic_threshold:ratio` — current CPU / dynamic critical threshold
   - `memory_usage_vs_dynamic_threshold:ratio` — current memory / dynamic critical threshold
4. Replace 4 static-threshold alert rules with dynamic-threshold equivalents:
   - `HighCPUUsage` → `DynamicHighCPUUsage` (current > dynamic critical threshold)
   - `HighMemoryUsage` → `DynamicHighMemoryUsage`
   - `HighDiskUsage` → `DynamicHighDiskUsage`
   - `HighRDSConnections` → `DynamicHighRDSConnections`
5. Add a **Threshold Drift Monitor** — if dynamic thresholds shift by > 30% in one week, generate an informational alert ("Workload pattern has changed significantly; verify this is expected").

**Acceptance Criteria:**
- [ ] Dynamic thresholds computed daily and visible in Prometheus
- [ ] Alert rules use dynamic thresholds instead of static values
- [ ] Threshold drift alerts fire when patterns shift significantly
- [ ] No manual threshold tuning required after initial deployment
- [ ] Dynamic thresholds visible as horizontal bands on Grafana panels

**Files Affected:**
- New: [`aiops/inference-engine/models/dynamic_baseliner.py`](../aiops/inference-engine/models/dynamic_baseliner.py)
- Modify: [`prometheus/alert.rules.yml`](../prometheus/alert.rules.yml) — replace static with dynamic threshold alerts
- Modify: [`prometheus/recording.rules.yml`](../prometheus/recording.rules.yml) — add dynamic threshold ratio rules

---

## Horizon 2: Automated Response (3–6 Months)

### Theme: From Human Response to AI-Driven Action

Once the system can intelligently detect and predict issues (Horizon 1), the next step is to close the loop — automate incident response with AI-driven triage, root cause analysis, and self-healing, while keeping humans in control for critical decisions.

---

### F-07: AI-Driven Incident Response Engine

| Attribute | Detail |
|-----------|--------|
| **ID** | F-07 |
| **Priority** | P0 — Critical |
| **Effort** | Large (5–8 days) |
| **Dependencies** | F-04 (alert correlation), F-01 (anomaly scores) |
| **AIOps Level** | Prescriptive (Level 4) |

**Problem:** When an incident is detected, the on-call engineer must manually: (a) assess severity, (b) look up the relevant runbook, (c) execute diagnostic commands, (d) determine the remediation action, (e) apply the fix, (f) verify resolution. This process takes 15–45 minutes per incident. For SMEs without 24/7 ops teams, incidents may go unaddressed for hours.

**Proposed Solution:**

1. Build an **Incident Response State Machine** in the AIOps engine with stages:
   ```
   DETECT → TRIAGE → DIAGNOSE → REMEDIATE → VERIFY → CLOSE
   ```
2. **Triage Stage (AI-driven):**
   - Auto-assign severity based on: number of correlated alerts, affected services, anomaly scores, time of day, forecasted duration.
   - If severity is `SEV1` or `SEV2`, immediately notify on-call via all channels.
   - If severity is `SEV3` or `SEV4`, proceed to automated diagnosis.
3. **Diagnose Stage (AI-driven):**
   - Execute a diagnostic playbook: collect relevant metrics, recent logs, topology state.
   - Run the causal graph model (from F-04) to identify root cause.
   - Generate a diagnostic summary: "Web server web-1 CPU at 94%. Root cause: connection pool exhaustion due to 3x normal traffic from IP range 203.0.113.0/24. RDS connections at 78/100."
4. **Remediate Stage (confidence-gated):**
   - If confidence ≥ 95% AND action is non-destructive → auto-execute.
   - If confidence ≥ 85% AND action is non-destructive → execute with notification.
   - If confidence < 85% OR action is destructive → propose action, require human approval.
5. **Verify Stage:**
   - After remediation, monitor key metrics for 5 minutes.
   - If metrics return to normal → auto-close incident with summary.
   - If metrics still abnormal → escalate to human with updated diagnostic data.
6. Expose incident state machine metrics:
   - `cloudsentinel_incident_state{incident_id, state}` — current state
   - `cloudsentinel_incident_duration_seconds` — time in current state
   - `cloudsentinel_auto_remediation_count_total{result="success|failure"}` — counter

**Acceptance Criteria:**
- [ ] Incident state machine processes incidents end-to-end
- [ ] SEV3/SEV4 incidents auto-resolved within 5 minutes for known patterns
- [ ] Auto-remediation success rate > 80% after 1 month of operation
- [ ] Human approval workflow functional for destructive actions
- [ ] Incident timeline logged for post-mortem analysis

**Files Affected:**
- New: [`aiops/inference-engine/models/incident_state_machine.py`](../aiops/inference-engine/models/incident_state_machine.py)
- New: [`aiops/inference-engine/models/diagnostic_playbook.py`](../aiops/inference-engine/models/diagnostic_playbook.py)
- New: [`aiops/inference-engine/models/remediation_executor.py`](../aiops/inference-engine/models/remediation_executor.py)
- New: [`aiops/remediation-playbooks/`](../aiops/remediation-playbooks/) — playbook definitions
- Modify: [`prometheus/alertmanager.yml`](../prometheus/alertmanager.yml) — route to incident engine

---

### F-08: Intelligent Alert Routing & Escalation

| Attribute | Detail |
|-----------|--------|
| **ID** | F-08 |
| **Priority** | P1 — High |
| **Effort** | Small (1–2 days) |
| **Dependencies** | F-04 (alert correlation), F-07 (incident engine) |
| **AIOps Level** | Prescriptive (Level 4) |

**Problem:** Alertmanager routes alerts based on static labels (`severity: critical` → email + Slack). It doesn't consider: (a) time of day (2 AM alerts should wake someone up; 2 PM alerts can be Slack-only), (b) on-call engineer availability and expertise, (c) incident context (is this the 5th alert in 10 minutes? Escalate!).

**Proposed Solution:**

1. Implement an **intelligent routing engine** that sits between Alertmanager and notification channels.
2. Routing decisions based on ML model that considers:
   - **Time-aware urgency** — Same alert at 3 AM has higher urgency than at 3 PM.
   - **On-call context** — Route database alerts to the DBA, network alerts to the network engineer.
   - **Alert fatigue prevention** — If the same alert has fired 5 times in 30 minutes and been acknowledged each time, suppress further notifications and create a single incident.
   - **Escalation prediction** — If an incident has been unresolved for > 80% of its historical MTTR, auto-escalate to the next tier.
3. Expose routing metrics:
   - `cloudsentinel_alert_routing_decision{channel, reason}` — counter of routing decisions
   - `cloudsentinel_escalation_count_total` — counter of auto-escalations
4. Add an **Escalation Policy** configuration file (YAML) defining tiers, timeouts, and channel preferences.

**Acceptance Criteria:**
- [ ] Alerts routed to appropriate channels based on time, context, and fatigue
- [ ] Auto-escalation triggers when incident exceeds historical MTTR
- [ ] Alert fatigue suppression reduces duplicate notifications by > 70%
- [ ] Routing decisions logged and auditable

**Files Affected:**
- New: [`aiops/inference-engine/models/intelligent_router.py`](../aiops/inference-engine/models/intelligent_router.py)
- New: [`aiops/config/escalation-policy.yml`](../aiops/config/escalation-policy.yml)
- Modify: [`prometheus/alertmanager.yml`](../prometheus/alertmanager.yml) — webhook to routing engine

---

### F-09: AI Root Cause Analysis Engine

| Attribute | Detail |
|-----------|--------|
| **ID** | F-09 |
| **Priority** | P1 — High |
| **Effort** | Large (5–8 days) |
| **Dependencies** | F-04 (alert correlation), F-01 (anomaly scores) |
| **AIOps Level** | Diagnostic (Level 2) |

**Problem:** When an incident occurs, the on-call engineer spends 60–70% of MTTR on diagnosis — manually checking dashboards, grepping logs, and forming hypotheses. There is no automated system that says "The most likely root cause is X because of Y and Z."

**Proposed Solution:**

1. Build a **Root Cause Analysis (RCA) Engine** using a Bayesian network approach:
   - **Topology Model** — Define the dependency graph: Internet → ALB → Web Server → RDS; Monitoring Hub → All Targets.
   - **Metric Correlation Matrix** — Continuously compute Pearson correlation between all metric pairs. When web server CPU spikes, which other metrics spike within 60 seconds?
   - **Causal Inference** — Use Granger causality tests to determine temporal precedence (did CPU spike before latency, or vice versa?).
2. When an incident is created (F-07), the RCA engine:
   - Identifies the metric that deviated first (temporal root).
   - Traces downstream effects through the topology graph.
   - Computes a ranked list of root cause hypotheses with confidence scores.
   - Generates a human-readable explanation.
3. Example RCA output:
   ```
   Incident #42 — Web Server Latency Spike
   
   Root Cause Hypothesis #1 (Confidence: 94%):
   RDS CPU saturation began at 14:32:15 UTC, 45 seconds before web server latency spike.
   RDS CPU correlated with connection count (r=0.91). Slow query log shows 12 queries
   with > 5s duration starting at 14:31:50. Likely cause: unoptimized query introduced
   in recent deployment.
   
   Root Cause Hypothesis #2 (Confidence: 6%):
   Network packet loss on web server (0.2%) preceded latency spike by 30 seconds.
   Unlikely to be primary cause given low loss rate.
   ```
4. Store RCA results in the incident log for continuous learning.
5. Add an **RCA Panel** to the AI Insights dashboard showing the current incident's root cause analysis.

**Acceptance Criteria:**
- [ ] RCA engine identifies root cause with > 75% accuracy (validated against post-mortems)
- [ ] RCA output includes confidence scores and human-readable explanations
- [ ] RCA completes within 30 seconds of incident creation
- [ ] RCA results stored for post-mortem analysis and model improvement

**Files Affected:**
- New: [`aiops/inference-engine/models/rca_engine.py`](../aiops/inference-engine/models/rca_engine.py)
- New: [`aiops/inference-engine/models/topology_model.py`](../aiops/inference-engine/models/topology_model.py)
- New: [`aiops/inference-engine/models/causal_inference.py`](../aiops/inference-engine/models/causal_inference.py)
- Modify: [`grafana/dashboards/ai-insights.json`](../grafana/dashboards/ai-insights.json) — add RCA panel

---

### F-10: Self-Healing Infrastructure

| Attribute | Detail |
|-----------|--------|
| **ID** | F-10 |
| **Priority** | P1 — High |
| **Effort** | Large (5–8 days) |
| **Dependencies** | F-07 (incident engine), F-09 (RCA engine) |
| **AIOps Level** | Prescriptive (Level 4) |

**Problem:** Even after identifying root cause, remediation requires manual execution of runbook steps — SSH into instances, restart services, clear disk space, rotate logs, adjust connection pools. This is slow, error-prone, and requires deep system knowledge.

**Proposed Solution:**

1. Define a **Remediation Playbook DSL** (YAML-based) for common failure modes:
   ```yaml
   name: high_cpu_remediation
   trigger:
     alert: DynamicHighCPUUsage
     confidence_min: 0.85
   actions:
     - name: identify_top_process
       type: ssm_command
       target: "{{ .instance_id }}"
       command: "ps aux --sort=-%cpu | head -6"
     - name: restart_web_service
       type: ssm_command
       target: "{{ .instance_id }}"
       command: "systemctl restart nginx"
       approval_required: true
       max_retries: 2
     - name: scale_out_asg
       type: aws_api
       service: autoscaling
       action: set_desired_capacity
       params:
         increment: 1
         max: 4
       approval_required: false
   verify:
     - metric: cpu_usage
       condition: "< 70"
       duration: 5m
   ```
2. Implement a **Remediation Executor** that:
   - Parses playbooks and matches them to incident types.
   - Executes actions in order, respecting approval gates.
   - Implements circuit breakers: if an action fails twice, stop and escalate.
   - Logs every action with timestamp, target, command, output, and result.
3. Pre-built playbooks for v1:
   - `high_cpu_remediation` — Identify CPU hog, restart service, or scale out.
   - `high_memory_remediation` — Identify memory leak, restart service, or scale out.
   - `disk_full_remediation` — Rotate logs, clean temp files, expand EBS volume.
   - `rds_connection_exhaustion` — Kill idle connections, restart RDS (with approval).
   - `instance_unhealthy` — Replace instance via ASG, verify health checks.
4. Add a **Remediation Log Dashboard** (8th dashboard, UID: `remediation-log`) showing:
   - Remediation actions timeline
   - Success/failure rate by playbook
   - Mean time to auto-remediate (MTTA)
   - Actions awaiting human approval

**Acceptance Criteria:**
- [ ] 5 pre-built remediation playbooks functional
- [ ] Non-destructive actions execute automatically (no approval)
- [ ] Destructive actions require human approval with 1-click approve/deny
- [ ] Circuit breaker prevents infinite retry loops
- [ ] Remediation Log dashboard shows all actions and outcomes
- [ ] MTTA < 5 minutes for automated incidents

**Files Affected:**
- New: [`aiops/remediation-playbooks/high-cpu.yml`](../aiops/remediation-playbooks/high-cpu.yml)
- New: [`aiops/remediation-playbooks/high-memory.yml`](../aiops/remediation-playbooks/high-memory.yml)
- New: [`aiops/remediation-playbooks/disk-full.yml`](../aiops/remediation-playbooks/disk-full.yml)
- New: [`aiops/remediation-playbooks/rds-connections.yml`](../aiops/remediation-playbooks/rds-connections.yml)
- New: [`aiops/remediation-playbooks/instance-unhealthy.yml`](../aiops/remediation-playbooks/instance-unhealthy.yml)
- New: [`aiops/inference-engine/models/remediation_executor.py`](../aiops/inference-engine/models/remediation_executor.py)
- New: [`grafana/dashboards/remediation-log.json`](../grafana/dashboards/remediation-log.json)
- Modify: [`grafana/provisioning/dashboards/dashboard-provider.yml`](../grafana/provisioning/dashboards/dashboard-provider.yml)
- Modify: [`terraform/modules/security/main.tf`](../terraform/modules/security/main.tf) — add SSM permissions for remediation

---

### F-11: ChatOps AI Assistant

| Attribute | Detail |
|-----------|--------|
| **ID** | F-11 |
| **Priority** | P2 — Medium |
| **Effort** | Medium (3–5 days) |
| **Dependencies** | F-05 (NLP querying), F-07 (incident engine) |
| **AIOps Level** | Diagnostic + Prescriptive (Levels 2–4) |

**Problem:** Incident response requires context-switching between Slack, Grafana, Prometheus, AWS Console, and the terminal. An AI assistant embedded in the team's chat platform can reduce friction by answering questions, showing dashboards, and executing actions from a single interface.

**Proposed Solution:**

1. Build a **Slack Bot** (extensible to Teams) that integrates with the AIOps Inference Engine.
2. Supported commands:
   - `@cloudsentinel status` — Show current system health summary with anomaly scores.
   - `@cloudsentinel alerts` — List all firing alerts grouped by incident.
   - `@cloudsentinel incident #42` — Show full incident details, RCA, and suggested actions.
   - `@cloudsentinel query cpu of web server last hour` — NLP metric query (delegates to F-05).
   - `@cloudsentinel forecast disk usage 7 days` — Show forecast chart.
   - `@cloudsentinel approve #42` — Approve a pending remediation action.
   - `@cloudsentinel deny #42 reason="scheduled maintenance in progress"` — Deny with reason.
   - `@cloudsentinel runbook high-cpu` — Display the relevant runbook steps.
   - `@cloudsentinel dashboard network` — Return a link to the Network Performance dashboard.
3. The bot uses the Slack Events API with a Lambda-based backend (or runs on the monitoring hub with a public webhook).
4. All bot actions are logged to the incident timeline for audit.

**Acceptance Criteria:**
- [ ] Slack bot responds to all 9 command types
- [ ] Bot response time < 3 seconds
- [ ] Approval/denial actions update incident state in real-time
- [ ] Bot commands logged to incident audit trail
- [ ] Bot architecture supports adding Microsoft Teams adapter

**Files Affected:**
- New: [`aiops/chatops/slack-bot/`](../aiops/chatops/slack-bot/)
- New: [`aiops/chatops/slack-bot/bot_handler.py`](../aiops/chatops/slack-bot/bot_handler.py)
- New: [`aiops/chatops/slack-bot/commands.py`](../aiops/chatops/slack-bot/commands.py)
- New: [`terraform/modules/chatops/`](../terraform/modules/chatops/) — Lambda + API Gateway for Slack

---

### F-12: Predictive Capacity Management

| Attribute | Detail |
|-----------|--------|
| **ID** | F-12 |
| **Priority** | P2 — Medium |
| **Effort** | Medium (3–5 days) |
| **Dependencies** | F-02 (forecasting), F-06 (dynamic baselining) |
| **AIOps Level** | Predictive (Level 3) |

**Problem:** Capacity planning is reactive — teams upgrade instances after performance degrades. There is no system that says "At current growth, you'll need to upgrade from t3.micro to t3.small in 23 days" or "Your RDS IOPS burst balance will deplete in 4 hours at current usage."

**Proposed Solution:**

1. Extend the forecasting engine (F-02) with capacity-specific models:
   - **Resource exhaustion prediction** — When will CPU/memory/disk/IOPS hit 80% of the instance limit?
   - **Burst balance prediction** — For t3/T3a instances, predict CPU credit depletion time.
   - **RDS storage growth** — Linear regression on storage usage to predict when auto-scaling will trigger.
   - **Cost-optimal instance recommendation** — Based on actual utilization patterns, recommend the cheapest instance class that meets requirements.
2. Expose capacity metrics:
   - `cloudsentinel_days_until_exhaustion{resource="cpu", instance="web-1"}` — days until resource exhausted
   - `cloudsentinel_burst_credit_depletion_seconds{instance="web-1"}` — seconds until CPU credits hit zero
   - `cloudsentinel_recommended_instance_type{current="t3.micro", recommended="t3.small"}` — right-sizing recommendation
3. Add a **Capacity Planning Dashboard** (9th dashboard, UID: `capacity-planning`) with:
   - Resource exhaustion countdowns for all instances
   - CPU credit balance trends with depletion forecasts
   - RDS storage growth projection (30/60/90 day)
   - Right-sizing recommendations with cost savings estimate
   - Capacity headroom by resource (% remaining before threshold)
4. Add predictive capacity alerts:
   - `CapacityExhaustionPredicted` — Any resource predicted to exhaust within 14 days
   - `BurstCreditDepletionPredicted` — CPU credits predicted to deplete within 2 hours

**Acceptance Criteria:**
- [ ] Resource exhaustion predictions accurate within ±20% of actual
- [ ] CPU credit depletion predictions accurate within ±30 minutes
- [ ] Right-sizing recommendations include cost comparison
- [ ] Capacity Planning dashboard deployed with 5 panels
- [ ] Predictive capacity alerts fire with sufficient lead time

**Files Affected:**
- New: [`aiops/inference-engine/models/capacity_planner.py`](../aiops/inference-engine/models/capacity_planner.py)
- New: [`grafana/dashboards/capacity-planning.json`](../grafana/dashboards/capacity-planning.json)
- Modify: [`prometheus/alert.rules.yml`](../prometheus/alert.rules.yml) — add capacity alerts
- Modify: [`grafana/provisioning/dashboards/dashboard-provider.yml`](../grafana/provisioning/dashboards/dashboard-provider.yml)

---

## Horizon 3: Predictive Operations (6–12 Months)

### Theme: From Reactive to Proactive Operations

The final horizon shifts the operational paradigm from "detect and respond" to "predict and prevent." The system anticipates failures, security threats, and cost anomalies days or weeks in advance, enabling truly proactive operations.

---

### F-13: AI-Driven Cost Intelligence & Optimization

| Attribute | Detail |
|-----------|--------|
| **ID** | F-13 |
| **Priority** | P1 — High |
| **Effort** | Medium (3–5 days) |
| **Dependencies** | F-02 (forecasting), F-12 (capacity planning) |
| **AIOps Level** | Predictive (Level 3) |

**Problem:** AWS costs are visible only in the monthly bill or Cost Explorer. There is no real-time cost anomaly detection, no cost forecasting, and no automated optimization recommendations tailored to actual usage patterns.

**Proposed Solution:**

1. Integrate AWS Cost Explorer API into the AIOps engine for daily cost data ingestion.
2. Implement ML models for cost intelligence:
   - **Cost Anomaly Detection** — Isolation Forest on daily cost by service; detect unusual spending patterns (e.g., NAT Gateway data transfer 3x normal).
   - **Cost Forecasting** — Prophet model predicting monthly spend with 80%/95% confidence intervals.
   - **Waste Detection** — Identify idle resources (unattached EBS volumes, unused Elastic IPs, idle load balancers) via AWS Trusted Advisor + custom rules.
   - **Savings Plan/RI Recommendation** — Based on consistent usage patterns, recommend Reserved Instance or Savings Plan purchases with ROI calculation.
3. Expose cost metrics:
   - `cloudsentinel_daily_cost_total` — total daily AWS spend
   - `cloudsentinel_daily_cost_by_service{service="ec2"}` — per-service daily spend
   - `cloudsentinel_cost_anomaly_score` — anomaly score for daily spend
   - `cloudsentinel_forecast_monthly_cost` — predicted month-end total
   - `cloudsentinel_waste_savings_potential` — estimated monthly savings from waste elimination
4. Create a **Cost Intelligence Dashboard** (10th dashboard, UID: `cost-intelligence`) with:
   - Daily cost trend with forecast overlay
   - Cost breakdown by service (treemap)
   - Cost anomaly timeline
   - Waste detection findings with savings estimates
   - RI/Savings Plan recommendations with ROI
   - Month-end cost projection with confidence interval
5. Add cost alerts:
   - `CostAnomalyDetected` — daily spend deviates > 3σ from 30-day baseline
   - `MonthlyCostForecastExceedsBudget` — forecasted month-end cost > budget threshold
   - `WasteDetected` — idle resources identified with savings > $10/month

**Acceptance Criteria:**
- [ ] Daily cost data ingested and visible in Prometheus
- [ ] Cost anomaly detection identifies unusual spending within 24 hours
- [ ] Monthly cost forecast accurate within ±15%
- [ ] Waste detection identifies at least 3 optimization opportunities
- [ ] Cost Intelligence dashboard deployed with 6 panels

**Files Affected:**
- New: [`aiops/inference-engine/models/cost_intelligence.py`](../aiops/inference-engine/models/cost_intelligence.py)
- New: [`grafana/dashboards/cost-intelligence.json`](../grafana/dashboards/cost-intelligence.json)
- Modify: [`prometheus/alert.rules.yml`](../prometheus/alert.rules.yml) — add cost alerts
- Modify: [`grafana/provisioning/dashboards/dashboard-provider.yml`](../grafana/provisioning/dashboards/dashboard-provider.yml)
- Modify: [`terraform/modules/security/main.tf`](../terraform/modules/security/main.tf) — add Cost Explorer IAM permissions

---

### F-14: ML-Driven Security Threat Prediction

| Attribute | Detail |
|-----------|--------|
| **ID** | F-14 |
| **Priority** | P1 — High |
| **Effort** | Large (5–8 days) |
| **Dependencies** | F-01 (anomaly detection), F-07 (GuardDuty integration from v1.0) |
| **AIOps Level** | Predictive (Level 3) |

**Problem:** Security monitoring is purely reactive — GuardDuty detects threats after they manifest. There is no behavioral baseline to detect pre-attack reconnaissance, credential scanning patterns, or unusual data exfiltration behavior before damage occurs.

**Proposed Solution:**

1. Build a **Security Behavior Analytics (SBA)** module in the AIOps engine:
   - **Network Traffic Baselining** — Model normal traffic patterns (bytes/sec, packets/sec, unique destination IPs, ports) per instance using Isolation Forest.
   - **Authentication Anomaly Detection** — Ingest CloudTrail logs via a Lambda → Pushgateway pipeline; detect unusual API call patterns (new regions, new services, unusual hours).
   - **Data Exfiltration Detection** — Model normal outbound data transfer volume; alert on deviations > 5σ (potential data exfiltration).
   - **Port Scan Detection** — Detect rapid sequential connection attempts across ports (SYN packet pattern analysis via VPC Flow Logs).
2. Expose security behavior metrics:
   - `cloudsentinel_security_anomaly_score{category="network_traffic", instance="web-1"}`
   - `cloudsentinel_security_anomaly_score{category="api_calls", user="admin"}`
   - `cloudsentinel_data_exfiltration_risk{instance="web-1"}` — 0.0–1.0 risk score
   - `cloudsentinel_port_scan_detected{source_ip="..."}` — 0 or 1
3. Add predictive security alerts:
   - `DataExfiltrationRisk` — exfiltration risk score > 0.7 for 15 minutes
   - `UnusualAPIActivity` — API call pattern anomaly score > 0.85
   - `PortScanDetected` — port scan pattern detected
   - `UnusualNetworkBaseline` — network traffic deviates > 4σ from baseline
4. Add a **Security Behavior Panel** to the Security Overview dashboard showing behavioral anomaly scores alongside GuardDuty findings.

**Acceptance Criteria:**
- [ ] Network traffic baselines established within 7 days of deployment
- [ ] Data exfiltration detection identifies > 90% of simulated exfiltration tests
- [ ] Port scan detection latency < 5 minutes
- [ ] Security behavior scores visible alongside GuardDuty findings
- [ ] False positive rate < 10% after 2 weeks of baseline training

**Files Affected:**
- New: [`aiops/inference-engine/models/security_behavior.py`](../aiops/inference-engine/models/security_behavior.py)
- New: [`aiops/inference-engine/models/network_baseliner.py`](../aiops/inference-engine/models/network_baseliner.py)
- New: [`scripts/cloudtrail-to-pushgateway.py`](../scripts/cloudtrail-to-pushgateway.py)
- Modify: [`prometheus/alert.rules.yml`](../prometheus/alert.rules.yml) — add security behavior alerts
- Modify: [`grafana/dashboards/security-overview.json`](../grafana/dashboards/security-overview.json) — add behavior panel

---

### F-15: Performance Degradation Prediction

| Attribute | Detail |
|-----------|--------|
| **ID** | F-15 |
| **Priority** | P2 — Medium |
| **Effort** | Medium (3–5 days) |
| **Dependencies** | F-02 (forecasting), F-09 (RCA engine) |
| **AIOps Level** | Predictive (Level 3) |

**Problem:** Performance degradation (gradually increasing latency, slowly decreasing throughput) is the hardest problem to detect with static thresholds. By the time latency crosses 200ms, users have been experiencing degraded performance for days.

**Proposed Solution:**

1. Implement **performance trend analysis** using Mann-Kendall trend detection:
   - Detect monotonic trends in latency percentiles (p50, p95, p99).
   - Detect monotonic trends in error rates (5xx, connection timeouts).
   - Detect monotonic trends in throughput (requests/sec declining).
2. When a statistically significant degradation trend is detected (p < 0.05), compute:
   - **Days until SLA breach** — At current degradation rate, when will p95 latency exceed SLA?
   - **Degradation velocity** — How fast is the metric degrading? (ms/day, errors/day)
3. Expose degradation metrics:
   - `cloudsentinel_degradation_trend{metric="p95_latency", direction="increasing"}` — 0 or 1
   - `cloudsentinel_days_until_sla_breach{metric="p95_latency", sla="200ms"}` — days
   - `cloudsentinel_degradation_velocity{metric="p95_latency"}` — ms/day
4. Add degradation alerts:
   - `PerformanceDegradationDetected` — significant degradation trend with SLA breach predicted within 7 days
   - `ErrorRateDegradationDetected` — error rate trending upward (p < 0.01)
5. Add a **Performance Health Panel** to the AI Insights dashboard showing degradation trends and SLA breach predictions.

**Acceptance Criteria:**
- [ ] Mann-Kendall trend detection identifies degradation within 48 hours of onset
- [ ] SLA breach predictions accurate within ±3 days
- [ ] Degradation velocity metrics visible in Grafana
- [ ] Degradation alerts fire before users report issues

**Files Affected:**
- New: [`aiops/inference-engine/models/degradation_detector.py`](../aiops/inference-engine/models/degradation_detector.py)
- Modify: [`prometheus/alert.rules.yml`](../prometheus/alert.rules.yml) — add degradation alerts
- Modify: [`grafana/dashboards/ai-insights.json`](../grafana/dashboards/ai-insights.json) — add performance health panel

---

### F-16: Intelligent SLO/SLA Management

| Attribute | Detail |
|-----------|--------|
| **ID** | F-16 |
| **Priority** | P2 — Medium |
| **Effort** | Medium (3–5 days) |
| **Dependencies** | F-02 (forecasting), F-15 (degradation prediction) |
| **AIOps Level** | Predictive (Level 3) |

**Problem:** SLOs (Service Level Objectives) are tracked manually in spreadsheets or not tracked at all. Error budgets are consumed without warning, and there is no predictive system that says "At current error rate, your 99.9% SLO will be breached in 4 days."

**Proposed Solution:**

1. Define SLOs as code in a YAML configuration:
   ```yaml
   slos:
     - name: web_service_availability
       target: 99.9
       window: 30d
       metric: probe_success
       filter: {job: "blackbox_http"}
     - name: web_service_latency_p95
       target: 200ms
       window: 30d
       metric: p95_latency
       filter: {job: "blackbox_http"}
     - name: rds_availability
       target: 99.95
       window: 30d
       metric: up
       filter: {job: "cloudwatch_exporter", metric: "DatabaseConnections"}
   ```
2. Implement an **SLO Engine** that:
   - Computes SLI (Service Level Indicator) from Prometheus metrics in real-time.
   - Tracks error budget consumption rate.
   - Forecasts error budget exhaustion date using linear regression on burn rate.
   - Computes error budget burn rate alert thresholds (fast burn: 2% of budget in 1 hour; slow burn: 10% in 3 days).
3. Expose SLO metrics:
   - `cloudsentinel_sli_current{slo="web_service_availability"}` — current compliance %
   - `cloudsentinel_error_budget_remaining{slo="web_service_availability"}` — % of error budget remaining
   - `cloudsentinel_error_budget_exhaustion_days{slo="web_service_availability"}` — days until budget exhausted
   - `cloudsentinel_burn_rate{slo="web_service_availability", severity="critical"}` — current burn rate multiplier
4. Create an **SLO Dashboard** (11th dashboard, UID: `slo-management`) with:
   - SLO compliance gauges (green/yellow/red)
   - Error budget burn-down charts
   - Error budget exhaustion countdowns
   - Burn rate alerts timeline
   - SLO trend (improving/degrading)
5. Add SLO alerts based on burn rate thresholds (aligned with Google SRE workbook):
   - `ErrorBudgetBurnCritical` — 2% of budget burned in 1 hour
   - `ErrorBudgetBurnWarning` — 5% of budget burned in 6 hours
   - `ErrorBudgetExhaustionPredicted` — budget predicted to exhaust within 7 days

**Acceptance Criteria:**
- [ ] 3 SLOs defined and tracked in real-time
- [ ] Error budget burn rate alerts fire within 1 hour of fast burn
- [ ] Error budget exhaustion predictions accurate within ±2 days
- [ ] SLO Dashboard deployed with 6 panels
- [ ] SLO configuration is version-controlled as code

**Files Affected:**
- New: [`aiops/config/slos.yml`](../aiops/config/slos.yml)
- New: [`aiops/inference-engine/models/slo_engine.py`](../aiops/inference-engine/models/slo_engine.py)
- New: [`grafana/dashboards/slo-management.json`](../grafana/dashboards/slo-management.json)
- Modify: [`prometheus/alert.rules.yml`](../prometheus/alert.rules.yml) — add SLO burn rate alerts
- Modify: [`grafana/provisioning/dashboards/dashboard-provider.yml`](../grafana/provisioning/dashboards/dashboard-provider.yml)

---

### F-17: Cross-Region Predictive Analytics

| Attribute | Detail |
|-----------|--------|
| **ID** | F-17 |
| **Priority** | P3 — Low |
| **Effort** | Large (5–8 days) |
| **Dependencies** | F-01 (anomaly detection), F-02 (forecasting), multi-region deployment |
| **AIOps Level** | Predictive (Level 3) |

**Problem:** Organizations with multi-region deployments cannot detect cross-region patterns — a security threat hitting us-east-1 may be a precursor to an attack on eu-west-1. Regional monitoring silos prevent global pattern recognition.

**Proposed Solution:**

1. Deploy AIOps Inference Engines in each region, each analyzing local metrics.
2. Implement a **Global Pattern Aggregator** that:
   - Federates anomaly scores from all regions.
   - Detects cross-region patterns: "Anomalous network traffic pattern detected in us-east-1; similar pattern beginning in eu-west-1 (correlation: 0.87)."
   - Identifies regional disparities: "CPU utilization 40% higher in us-east-1 than eu-west-1 for identical workload — possible configuration drift."
3. Use **cross-region transfer learning** — anomaly models trained in one region can bootstrap new region deployments, reducing cold-start time from 7 days to 1 day.
4. Create a **Global Operations Dashboard** (12th dashboard, UID: `global-operations`) with:
   - World map with regional health indicators
   - Cross-region anomaly correlation matrix
   - Regional comparison panels (CPU, latency, cost side-by-side)
   - Global alert timeline

**Acceptance Criteria:**
- [ ] Anomaly scores federated across regions within 60 seconds
- [ ] Cross-region pattern detection identifies correlated anomalies
- [ ] Transfer learning reduces new region cold-start by > 80%
- [ ] Global Operations dashboard deployed

**Files Affected:**
- New: [`aiops/inference-engine/models/global_aggregator.py`](../aiops/inference-engine/models/global_aggregator.py)
- New: [`aiops/inference-engine/models/transfer_learner.py`](../aiops/inference-engine/models/transfer_learner.py)
- New: [`grafana/dashboards/global-operations.json`](../grafana/dashboards/global-operations.json)
- Modify: [`grafana/provisioning/dashboards/dashboard-provider.yml`](../grafana/provisioning/dashboards/dashboard-provider.yml)

---

### F-18: AIOps Knowledge Graph

| Attribute | Detail |
|-----------|--------|
| **ID** | F-18 |
| **Priority** | P3 — Low |
| **Effort** | Large (5–8 days) |
| **Dependencies** | F-09 (RCA engine), F-04 (alert correlation), F-07 (incident engine) |
| **AIOps Level** | Diagnostic + Predictive (Levels 2–3) |

**Problem:** Knowledge about the system is fragmented across dashboards, runbooks, incident logs, and engineers' minds. When an incident occurs, there is no unified graph showing "This web server depends on this RDS instance, which was recently patched, and the last 3 similar incidents were caused by connection pool exhaustion."

**Proposed Solution:**

1. Build a **Knowledge Graph** using Neo4j (or a lightweight embedded graph database) that models:
   - **Infrastructure Topology** — Instances, databases, load balancers, subnets, and their relationships (`DEPENDS_ON`, `RUNS_ON`, `CONNECTS_TO`).
   - **Incident History** — Past incidents linked to affected resources with root cause, resolution, and duration.
   - **Change Events** — Recent deployments, configuration changes, scaling events linked to resources.
   - **Metric Relationships** — Correlated metrics discovered by the RCA engine.
2. The knowledge graph enables queries like:
   - "What changed recently on the resources that depend on RDS?"
   - "Show me all incidents in the last 90 days with root cause 'connection pool exhaustion'."
   - "What is the blast radius if web-1 fails?" (traverse `DEPENDS_ON` edges)
   - "Has this anomaly pattern been seen before?" (similarity search on incident vectors)
3. Expose knowledge graph metrics:
   - `cloudsentinel_knowledge_graph_nodes_total{type="instance|database|incident|change"}`
   - `cloudsentinel_knowledge_graph_relationships_total{type="depends_on|runs_on|caused_by"}`
4. Add a **Knowledge Graph Explorer** panel to the AI Insights dashboard showing an interactive graph visualization of the current incident's blast radius and related historical incidents.

**Acceptance Criteria:**
- [ ] Knowledge graph populated with all v1.0 infrastructure resources
- [ ] Incident history automatically ingested into graph
- [ ] Blast radius queries return results in < 1 second
- [ ] Similar incident search identifies relevant historical incidents
- [ ] Knowledge Graph Explorer panel functional

**Files Affected:**
- New: [`aiops/knowledge-graph/`](../aiops/knowledge-graph/)
- New: [`aiops/knowledge-graph/graph_builder.py`](../aiops/knowledge-graph/graph_builder.py)
- New: [`aiops/knowledge-graph/graph_querier.py`](../aiops/knowledge-graph/graph_querier.py)
- New: [`aiops/knowledge-graph/schema.cypher`](../aiops/knowledge-graph/schema.cypher)
- Modify: [`grafana/dashboards/ai-insights.json`](../grafana/dashboards/ai-insights.json) — add knowledge graph panel

---

## AI/ML Technology Stack

| Component | Technology | Justification |
|-----------|-----------|---------------|
| **Inference Engine** | Python 3.11 + Flask + Gunicorn | Lightweight, runs on t3.medium alongside Prometheus/Grafana |
| **Time-Series Forecasting** | Facebook Prophet | Purpose-built for business time series; handles seasonality, holidays, changepoints |
| **Anomaly Detection** | scikit-learn (Isolation Forest, DBSCAN) | Mature, well-documented, no GPU required |
| **Statistical Analysis** | SciPy (Mann-Kendall, Granger causality, Pearson correlation) | Standard scientific Python stack |
| **NLP Query Translation** | Custom intent classifier + template engine | Avoids LLM API costs; sufficient for defined query patterns |
| **Knowledge Graph** | Neo4j Community Edition (embedded mode) | Native graph database; Cypher query language ideal for topology queries |
| **Model Storage** | Joblib serialization + S3 backup | Models serialized to disk, backed up to S3 for disaster recovery |
| **Model Monitoring** | Prometheus metrics exposed by inference engine | Unified observability — models are monitored the same way as infrastructure |
| **Feature Store** | Prometheus recording rules + TSDB | No separate feature store needed; Prometheus already stores all training data |

### Model Training Schedule

| Model | Training Frequency | Training Window | Cold Start |
|-------|-------------------|-----------------|------------|
| Isolation Forest (anomaly) | Daily | 7 days | 7 days |
| Prophet (forecast) | Daily | 30 days | 14 days |
| DBSCAN (outlier hours) | Weekly | 30 days | 14 days |
| Dynamic baselines | Daily | 7 days | 3 days |
| Mann-Kendall (degradation) | Hourly | 7 days | 3 days |
| Cost anomaly | Daily | 30 days | 30 days |
| Security behavior | Daily | 14 days | 7 days |

---

## Feature Dependency Graph

```
v1.0 (Data Foundation)
│
├── F-01 ML Anomaly Detection ─────────────────────────────────────────────┐
│   │                                                                        │
│   ├── F-02 Metric Forecasting ───────────────────────────────────────────┤
│   │   │                                                                    │
│   │   ├── F-03 AI Dashboards                                              │
│   │   ├── F-06 Dynamic Baselining                                         │
│   │   ├── F-12 Predictive Capacity ─── F-13 Cost Intelligence             │
│   │   └── F-15 Perf Degradation ─────── F-16 SLO Management               │
│   │                                                                        │
│   ├── F-04 Alert Correlation ────────────────────────────────────────────┤
│   │   │                                                                    │
│   │   ├── F-07 AI Incident Response ─────────────────────────────────────┤
│   │   │   │                                                                │
│   │   │   ├── F-08 Intelligent Routing                                    │
│   │   │   ├── F-10 Self-Healing                                           │
│   │   │   └── F-11 ChatOps Assistant                                      │
│   │   │                                                                    │
│   │   └── F-09 RCA Engine ───────────────────────────────────────────────┤
│   │       │                                                                │
│   │       └── F-18 Knowledge Graph                                        │
│   │                                                                        │
│   ├── F-05 NLP Querying ─── F-11 ChatOps Assistant                        │
│   │                                                                        │
│   └── F-14 Security Threat Prediction                                     │
│                                                                             │
└── Multi-Region Deployment ─── F-17 Cross-Region Analytics                  │
```

---

## Resource Estimation

### Engineering Effort by Horizon

| Horizon | Features | Total Effort (days) | Team Size | Calendar Weeks |
|---------|----------|---------------------|-----------|----------------|
| **Horizon 1** | F-01 through F-06 | 22–33 days | 2 engineers | 3–5 weeks |
| **Horizon 2** | F-07 through F-12 | 26–39 days | 2 engineers | 4–6 weeks |
| **Horizon 3** | F-13 through F-18 | 28–42 days | 2 engineers | 4–7 weeks |
| **Total** | 18 features | 76–114 days | 2 engineers | 11–18 weeks |

### Effort by Feature

| Feature | Effort | Engineer-Days | Skill Requirements |
|---------|--------|---------------|-------------------|
| F-01 ML Anomaly Detection | Large | 5–8 | Python, scikit-learn, Prometheus |
| F-02 Metric Forecasting | Medium | 3–5 | Python, Prophet, time-series analysis |
| F-03 AI Dashboards | Medium | 3–5 | Grafana, JSON modeling, PromQL |
| F-04 Alert Correlation | Medium | 3–5 | Python, DBSCAN, Alertmanager webhooks |
| F-05 NLP Querying | Medium | 3–5 | Python, NLP basics, PromQL |
| F-06 Dynamic Baselining | Small | 1–2 | Python, Prometheus recording rules |
| F-07 AI Incident Response | Large | 5–8 | Python, state machines, AWS Lambda |
| F-08 Intelligent Routing | Small | 1–2 | Python, Alertmanager configuration |
| F-09 RCA Engine | Large | 5–8 | Python, Bayesian networks, causal inference |
| F-10 Self-Healing | Large | 5–8 | Python, AWS SSM, Lambda, YAML DSL |
| F-11 ChatOps Assistant | Medium | 3–5 | Python, Slack API, Lambda |
| F-12 Predictive Capacity | Medium | 3–5 | Python, Prophet, AWS instance types |
| F-13 Cost Intelligence | Medium | 3–5 | Python, AWS Cost Explorer API |
| F-14 Security Threat Prediction | Large | 5–8 | Python, ML, VPC Flow Logs, CloudTrail |
| F-15 Perf Degradation | Medium | 3–5 | Python, SciPy, statistical analysis |
| F-16 SLO Management | Medium | 3–5 | Python, Prometheus, SRE principles |
| F-17 Cross-Region Analytics | Large | 5–8 | Python, distributed systems, ML |
| F-18 Knowledge Graph | Large | 5–8 | Python, Neo4j, graph theory |

### Infrastructure Cost Impact

| Horizon | Additional Monthly Cost | Primary Cost Drivers |
|---------|------------------------|---------------------|
| Horizon 1 | +$15–25/month | AIOps engine CPU overhead on t3.medium (~15% additional utilization) |
| Horizon 2 | +$25–40/month | Lambda invocations for remediation, SSM Run Command, S3 for model storage |
| Horizon 3 | +$40–80/month | Neo4j on monitoring hub, cross-region data transfer, Cost Explorer API calls |

---

## Risk Register

| ID | Risk | Likelihood | Impact | Mitigation |
|----|------|-----------|--------|------------|
| R-01 | **Model Drift** — ML models degrade as workload patterns change, increasing false positives/negatives | Medium | High | Daily model retraining; MAPE/contamination monitoring; automatic rollback to static thresholds if model health degrades |
| R-02 | **Cold Start** — New deployments have no historical data for ML training; 7–14 day gap before AI features work | High | Medium | Ship pre-trained baseline models with the deployment; use transfer learning from similar instance types; static thresholds as fallback during cold start |
| R-03 | **False Positive Storms** — Anomaly models generate excessive alerts during legitimate events (Black Friday traffic, batch jobs) | Medium | Medium | Dynamic baselining adapts to new patterns within 24 hours; alert correlation groups related false positives; human feedback loop to label false positives and retrain |
| R-04 | **Auto-Remediation Cascades** — Automated remediation action triggers a new problem, causing a cascade of automated responses | Low | Critical | Circuit breaker pattern (max 2 retries, then escalate); destructive actions always require human approval; remediation audit log for post-mortem; gradual rollout (start with non-destructive actions only) |
| R-05 | **Resource Contention** — AIOps engine competes with Prometheus/Grafana for CPU/memory on t3.medium | Medium | Medium | Model inference runs on a schedule (not continuous); resource limits via systemd (CPUQuota=30%); monitor AIOps engine resource usage; upgrade to t3.large if needed |
| R-06 | **NLP Misinterpretation** — NLP query engine generates incorrect PromQL, returning misleading results | Medium | Low | All generated PromQL is validated against Prometheus API before execution; query explanation shown alongside results; limited query patterns reduce ambiguity |
| R-07 | **Security Model Evasion** — Attackers learn the anomaly detection baselines and stay below detection thresholds | Low | High | Multiple independent detection models (Isolation Forest + statistical + rule-based); models trained on diverse feature sets; periodic red-team exercises to test evasion |
| R-08 | **Knowledge Graph Staleness** — Infrastructure changes (new instances, decommissioned resources) not reflected in graph | Medium | Medium | Graph rebuilt daily from Terraform state + AWS API; change events trigger incremental updates; staleness metric monitored and alerted |

---

## Change Log

| Version | Date | Author | Changes |
|---------|------|--------|---------|
| 1.0 | 2026-05-13 | AWS Cloud Sentinel Team | Initial feature plan with 18 features across 3 horizons (infrastructure-focused) |
| 2.0 | 2026-05-13 | AWS Cloud Sentinel Team | Complete rewrite — restructured around AIOps as central theme; all 18 features redesigned with ML/AI focus; added AIOps maturity model, ML technology stack, model training schedule, and AI-specific risk register |