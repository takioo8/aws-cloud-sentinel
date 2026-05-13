# AWS Cloud Sentinel — Operational Runbook

## Table of Contents
1. [Alert Response Procedures](#alert-response-procedures)
2. [Common Incident Scenarios](#common-incident-scenarios)
3. [Health Check Commands](#health-check-commands)
4. [Log Locations](#log-locations)
5. [Backup and Recovery](#backup-and-recovery)
6. [Maintenance Procedures](#maintenance-procedures)

---

## Alert Response Procedures

### Severity Classification

| Severity | Response Time | Escalation |
|----------|--------------|------------|
| **Critical** | 15 minutes | On-call engineer → Team lead |
| **Warning** | 1 hour | On-call engineer |
| **Info** | Next business day | None |

---

### Alert: CriticalCPUUsage

**Severity:** Critical
**Category:** Resource
**Threshold:** CPU > 95% for 2 minutes

**Immediate Actions:**
1. SSH to the affected instance via bastion:
   ```bash
   ssh -i ~/.ssh/aws-cloud-sentinel -J ec2-user@<bastion-ip> ec2-user@<instance-ip>
   ```
2. Identify CPU-consuming processes:
   ```bash
   top -bn1 | head -20
   ps aux --sort=-%cpu | head -10
   ```
3. Check for runaway processes or fork bombs:
   ```bash
   systemctl list-units --state=failed
   dmesg | tail -50
   ```
4. If a specific service is the culprit, restart it:
   ```bash
   sudo systemctl restart <service-name>
   ```
5. If the instance is unresponsive, force-stop and start from AWS Console.

**Root Cause Investigation:**
- Check application logs for traffic spikes
- Review CloudWatch metrics for the preceding hour
- Check if a recent deployment correlates with the spike

**Resolution:**
- Alert auto-resolves when CPU drops below 95% for 2 minutes
- Document the incident in the operations log

---

### Alert: CriticalMemoryUsage

**Severity:** Critical
**Category:** Resource
**Threshold:** Memory > 95% for 2 minutes

**Immediate Actions:**
1. SSH to the affected instance
2. Check memory usage breakdown:
   ```bash
   free -h
   cat /proc/meminfo | grep -E "MemTotal|MemAvailable|Cached|Swap"
   ```
3. Identify top memory consumers:
   ```bash
   ps aux --sort=-%mem | head -10
   ```
4. Check for memory leaks in long-running processes:
   ```bash
   ps -eo pid,etime,rss,cmd --sort=-rss | head -10
   ```
5. If Prometheus is the culprit (common on monitoring hub):
   ```bash
   sudo systemctl restart prometheus
   ```
6. Clear system caches if needed:
   ```bash
   sudo sync && echo 3 | sudo tee /proc/sys/vm/drop_caches
   ```

**Prevention:**
- Review Prometheus retention settings
- Consider increasing instance size for production workloads
- Set up memory limits for containerized services

---

### Alert: InstanceDown

**Severity:** Critical
**Category:** Availability
**Threshold:** Target unreachable for 2 minutes

**Immediate Actions:**
1. Verify the alert is not a false positive:
   ```bash
   curl -s http://<instance-ip>:9100/metrics | head
   ```
2. Check AWS EC2 Console for instance status:
   - Status checks: 2/2 checks passed?
   - System status reachability
3. If instance is stopped/terminated unexpectedly:
   - Check CloudTrail for `StopInstances` or `TerminateInstances` events
   - Verify no unauthorized IAM activity
4. If instance is running but unreachable:
   - Check security group rules haven't changed
   - Verify network ACLs
   - Check if the instance passed its status checks

**Recovery:**
- Restart the instance from AWS Console if stopped
- If terminated, run `terraform apply` to recreate (ensure `skip_final_snapshot` is set appropriately for RDS)

---

### Alert: RDSLowStorage / RDSCriticalLowStorage

**Severity:** Warning / Critical
**Category:** Database
**Threshold:** Free storage < 5 GB (warning) / < 2 GB (critical)

**Immediate Actions:**
1. Check current storage:
   ```bash
   aws rds describe-db-instances --db-instance-identifier aws-cloud-sentinel-db \
     --query 'DBInstances[0].{Allocated:AllocatedStorage,Free:FreeStorageSpace}'
   ```
2. If storage autoscaling is enabled, verify it triggered:
   ```bash
   aws rds describe-db-instances --db-instance-identifier aws-cloud-sentinel-db \
     --query 'DBInstances[0].MaxAllocatedStorage'
   ```
3. Identify space-consuming tables:
   ```sql
   SELECT table_schema, table_name,
          ROUND((data_length + index_length) / 1024 / 1024 / 1024, 2) AS size_gb
   FROM information_schema.tables
   ORDER BY size_gb DESC LIMIT 10;
   ```
4. Clean up old data, logs, or temporary tables
5. If critical, manually modify the instance to increase storage:
   ```bash
   aws rds modify-db-instance --db-instance-identifier aws-cloud-sentinel-db \
     --allocated-storage 50 --apply-immediately
   ```

---

### Alert: WebServerDown

**Severity:** Critical
**Category:** Availability
**Threshold:** HTTP probe fails for 2 minutes

**Immediate Actions:**
1. Verify Nginx status:
   ```bash
   ssh -J ec2-user@<bastion-ip> ec2-user@<web-server-ip>
   sudo systemctl status nginx
   ```
2. Check Nginx error logs:
   ```bash
   sudo tail -50 /var/log/nginx/error.log
   ```
3. Restart Nginx if needed:
   ```bash
   sudo systemctl restart nginx
   ```
4. Check if the instance has network connectivity:
   ```bash
   ping -c 4 <monitoring-hub-ip>
   ```

---

### Alert: RDSConnectivityFailure

**Severity:** Critical
**Category:** Availability
**Threshold:** TCP probe to RDS port 3306 fails for 2 minutes

**Immediate Actions:**
1. Check RDS instance status in AWS Console
2. Verify security group allows inbound from monitoring hub on port 3306
3. Test connectivity manually from monitoring hub:
   ```bash
   nc -zv <rds-endpoint> 3306
   ```
4. Check RDS logs in CloudWatch for errors
5. If RDS is in a failed state, initiate a point-in-time recovery

---

## Common Incident Scenarios

### Scenario 1: Sudden Traffic Spike

**Symptoms:** HighCPUUsage + NetworkBandwidthSaturation firing simultaneously

**Response:**
1. Check Nginx access logs for request rate:
   ```bash
   sudo tail -1000 /var/log/nginx/access.log | wc -l
   ```
2. Identify top source IPs:
   ```bash
   sudo awk '{print $1}' /var/log/nginx/access.log | sort | uniq -c | sort -rn | head -10
   ```
3. If malicious, block the IPs in the security group or NACL
4. If legitimate, consider scaling up or enabling auto-scaling

### Scenario 2: Database Performance Degradation

**Symptoms:** RDSHighCPU + RDSHighReadLatency + RDSHighWriteLatency

**Response:**
1. Check for long-running queries:
   ```sql
   SELECT * FROM information_schema.processlist WHERE time > 10 ORDER BY time DESC;
   ```
2. Check for table locks:
   ```sql
   SELECT * FROM information_schema.innodb_trx;
   ```
3. Kill blocking queries if necessary
4. Analyze slow query log for optimization opportunities
5. Consider upgrading instance class or adding read replicas

### Scenario 3: Disk Space Exhaustion

**Symptoms:** HighDiskUsage → CriticalDiskUsage

**Response:**
1. Find large files:
   ```bash
   sudo du -ah / | sort -rh | head -20
   ```
2. Check log rotation:
   ```bash
   sudo journalctl --disk-usage
   sudo du -sh /var/log/*
   ```
3. Clean old logs:
   ```bash
   sudo journalctl --vacuum-time=7d
   sudo find /var/log -name "*.log.*" -mtime +30 -delete
   ```
4. Check Docker volumes if applicable:
   ```bash
   sudo docker system prune -a --volumes
   ```

---

## Health Check Commands

### Quick System Overview

```bash
# All services status
sudo systemctl status prometheus alertmanager grafana-server node_exporter cloudwatch_exporter

# Resource usage
free -h && df -h / && uptime

# Network connectivity
ip addr show && netstat -tlnp
```

### Prometheus Health

```bash
# Check targets
curl -s http://localhost:9090/api/v1/targets | jq '.data.activeTargets[] | {job: .labels.job, health: .health, lastError: .lastError}'

# Check alert state
curl -s http://localhost:9090/api/v1/alerts | jq '.data.alerts[] | select(.state=="firing") | {name: .labels.alertname, severity: .labels.severity}'

# TSDB stats
curl -s http://localhost:9090/api/v1/status/tsdb | jq '.data'
```

### Grafana Health

```bash
# API health check
curl -s http://localhost:3000/api/health

# List provisioned dashboards
curl -s -u admin:<password> http://localhost:3000/api/search?type=dash-db | jq '.[].title'
```

### RDS Health

```bash
# Instance status
aws rds describe-db-instances --db-instance-identifier aws-cloud-sentinel-db \
  --query 'DBInstances[0].{Status:DBInstanceStatus, Storage:AllocatedStorage, FreeStorage:FreeStorageSpace}'

# Recent events
aws rds describe-events --source-identifier aws-cloud-sentinel-db --duration 1440
```

---

## Log Locations

| Service | Log Path | Command |
|---------|----------|---------|
| Prometheus | journald | `sudo journalctl -u prometheus -f` |
| Alertmanager | journald | `sudo journalctl -u alertmanager -f` |
| Grafana | `/var/log/grafana/grafana.log` | `sudo tail -f /var/log/grafana/grafana.log` |
| Node Exporter | journald | `sudo journalctl -u node_exporter -f` |
| CloudWatch Exporter | journald | `sudo journalctl -u cloudwatch_exporter -f` |
| Nginx Access | `/var/log/nginx/access.log` | `sudo tail -f /var/log/nginx/access.log` |
| Nginx Error | `/var/log/nginx/error.log` | `sudo tail -f /var/log/nginx/error.log` |
| User Data | `/var/log/user-data.log` | `sudo cat /var/log/user-data.log` |
| Cloud Init | `/var/log/cloud-init-output.log` | `sudo tail -f /var/log/cloud-init-output.log` |
| RDS Logs | CloudWatch Logs | AWS Console → CloudWatch → Log groups → `/aws/rds/instance/...` |

---

## Backup and Recovery

### RDS Backups

- **Automated backups:** Daily, retained for 7 days
- **Backup window:** 03:00–04:00 UTC
- **Point-in-time recovery:** Available within backup retention period

**Manual snapshot:**
```bash
aws rds create-db-snapshot \
  --db-instance-identifier aws-cloud-sentinel-db \
  --db-snapshot-identifier aws-cloud-sentinel-manual-$(date +%Y%m%d)
```

**Restore from snapshot:**
```bash
aws rds restore-db-instance-from-db-snapshot \
  --db-instance-identifier aws-cloud-sentinel-db-restored \
  --db-snapshot-identifier aws-cloud-sentinel-manual-20260101
```

### Prometheus TSDB Backup

```bash
# Snapshot the TSDB
curl -XPOST http://localhost:9090/api/v1/admin/tsdb/snapshot

# Backup the snapshot directory
sudo tar -czf prometheus-tsdb-backup-$(date +%Y%m%d).tar.gz /var/lib/prometheus/snapshots/
```

### Grafana Backup

```bash
# Backup Grafana database (sqlite3 by default)
sudo cp /var/lib/grafana/grafana.db /backup/grafana-$(date +%Y%m%d).db

# Export all dashboards via API
curl -s -u admin:<password> http://localhost:3000/api/search?type=dash-db | \
  jq -r '.[].uid' | while read uid; do
    curl -s -u admin:<password> "http://localhost:3000/api/dashboards/uid/$uid" \
      > "dashboard-$uid-$(date +%Y%m%d).json"
  done
```

---

## Maintenance Procedures

### Updating Prometheus Configuration

```bash
# Edit config
sudo vim /etc/prometheus/prometheus.yml

# Validate config
/opt/prometheus/promtool check config /etc/prometheus/prometheus.yml

# Reload without restart
curl -XPOST http://localhost:9090/-/reload
# Or
sudo systemctl reload prometheus
```

### Updating Alert Rules

```bash
# Edit rules
sudo vim /etc/prometheus/alert.rules.yml

# Validate
/opt/prometheus/promtool check rules /etc/prometheus/alert.rules.yml

# Reload
curl -XPOST http://localhost:9090/-/reload
```

### Rotating SSH Keys

```bash
# Generate new key
ssh-keygen -t rsa -b 4096 -f ~/.ssh/aws-cloud-sentinel-new -N ""

# Update terraform.tfvars with new public key
# Then apply:
cd terraform
terraform apply -target=aws_key_pair.main
```

### OS Patching

```bash
# On each instance
sudo dnf check-update
sudo dnf update -y
sudo reboot  # if kernel updated
```

### Scaling Up Instance Types

1. Update `terraform.tfvars`:
   ```hcl
   monitoring_instance_type = "t3.large"
   web_instance_type        = "t3.small"
   ```
2. Apply:
   ```bash
   terraform apply
   ```
3. Instances will be stopped, resized, and restarted (~2 min downtime each)

---

## Escalation Matrix

| Level | Contact | Method | When |
|-------|---------|--------|------|
| L1 — On-Call Engineer | Primary on-call | Phone + Email | All alerts |
| L2 — Team Lead | Secondary contact | Phone | Critical alerts unresolved after 30 min |
| L3 — Engineering Manager | Tertiary contact | Phone | Major outage (>1 hour) or security incident |

---

## Post-Incident Review Template

After every critical alert, document:

```
Incident ID: [auto-generated]
Date/Time: [timestamp]
Alert: [alert name]
Duration: [time from firing to resolution]
Impact: [services affected, users impacted]
Root Cause: [technical explanation]
Resolution: [steps taken]
Prevention: [actions to prevent recurrence]
Reviewed By: [name]