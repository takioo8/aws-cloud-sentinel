#!/bin/bash
# AWS Cloud Sentinel — EC2 User Data Bootstrap Script
# Role: ${role}
# Installs monitoring agents and configures services based on instance role.

set -e
exec > >(tee /var/log/user-data.log | logger -t user-data -s 2>/dev/console) 2>&1

echo "============================================"
echo "AWS Cloud Sentinel Bootstrap — Role: ${role}"
echo "============================================"

# =============================================================================
# System Updates & Base Packages
# =============================================================================
dnf update -y
dnf install -y docker git curl wget unzip jq nginx iperf3 stress-ng

# Start and enable Docker
systemctl enable docker
systemctl start docker
usermod -aG docker ec2-user

# =============================================================================
# Node Exporter (all instances)
# =============================================================================
echo "Installing Node Exporter ${node_exporter_version}..."
cd /tmp
wget -q https://github.com/prometheus/node_exporter/releases/download/v${node_exporter_version}/node_exporter-${node_exporter_version}.linux-amd64.tar.gz
tar xzf node_exporter-${node_exporter_version}.linux-amd64.tar.gz
mv node_exporter-${node_exporter_version}.linux-amd64/node_exporter /usr/local/bin/
rm -rf node_exporter-${node_exporter_version}*

cat > /etc/systemd/system/node_exporter.service << 'NODEEXP'
[Unit]
Description=Prometheus Node Exporter
After=network.target

[Service]
Type=simple
User=nobody
ExecStart=/usr/local/bin/node_exporter \
  --collector.cpu \
  --collector.meminfo \
  --collector.diskstats \
  --collector.netdev \
  --collector.filesystem \
  --collector.loadavg \
  --collector.systemd

Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
NODEEXP

systemctl daemon-reload
systemctl enable node_exporter
systemctl start node_exporter
echo "Node Exporter started on :9100"

# =============================================================================
# Role-Specific Configuration
# =============================================================================

if [ "${role}" = "monitoring-hub" ]; then
    echo "Configuring Monitoring Hub..."

    # -------------------------------------------------------------------------
    # Prometheus
    # -------------------------------------------------------------------------
    echo "Installing Prometheus ${prometheus_version}..."
    cd /tmp
    wget -q https://github.com/prometheus/prometheus/releases/download/v${prometheus_version}/prometheus-${prometheus_version}.linux-amd64.tar.gz
    tar xzf prometheus-${prometheus_version}.linux-amd64.tar.gz
    mv prometheus-${prometheus_version}.linux-amd64 /opt/prometheus
    rm -rf prometheus-${prometheus_version}*

    mkdir -p /etc/prometheus /var/lib/prometheus

    # Prometheus config will be uploaded via SCP or provisioned separately
    # For now, create a minimal config that scrapes itself
    cat > /etc/prometheus/prometheus.yml << PROMCFG
global:
  scrape_interval: 15s
  evaluation_interval: 15s
  external_labels:
    environment: "aws-cloud-sentinel"
    region: "${aws_region}"

alerting:
  alertmanagers:
    - static_configs:
        - targets: ['localhost:9093']

rule_files:
  - /etc/prometheus/alert.rules.yml
  - /etc/prometheus/recording.rules.yml

scrape_configs:
  - job_name: 'prometheus'
    static_configs:
      - targets: ['localhost:9090']

  - job_name: 'node_exporter_monitoring'
    static_configs:
      - targets: ['localhost:9100']
        labels:
          instance_type: 'monitoring-hub'

  - job_name: 'node_exporter_web'
    static_configs:
      - targets: ['WEB_SERVER_PLACEHOLDER:9100']
        labels:
          instance_type: 'web-server'

  - job_name: 'cloudwatch_exporter'
    static_configs:
      - targets: ['localhost:9106']
PROMCFG

    cat > /etc/systemd/system/prometheus.service << PROMSVC
[Unit]
Description=Prometheus Monitoring Service
After=network.target

[Service]
Type=simple
User=root
ExecStart=/opt/prometheus/prometheus \
  --config.file=/etc/prometheus/prometheus.yml \
  --storage.tsdb.path=/var/lib/prometheus \
  --storage.tsdb.retention.time=30d \
  --web.enable-lifecycle \
  --web.listen-address=0.0.0.0:9090

Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
PROMSVC

    # -------------------------------------------------------------------------
    # Alertmanager
    # -------------------------------------------------------------------------
    echo "Installing Alertmanager ${alertmanager_version}..."
    cd /tmp
    wget -q https://github.com/prometheus/alertmanager/releases/download/v${alertmanager_version}/alertmanager-${alertmanager_version}.linux-amd64.tar.gz
    tar xzf alertmanager-${alertmanager_version}.linux-amd64.tar.gz
    mv alertmanager-${alertmanager_version}.linux-amd64 /opt/alertmanager
    rm -rf alertmanager-${alertmanager_version}*

    mkdir -p /etc/alertmanager /var/lib/alertmanager

    cat > /etc/alertmanager/alertmanager.yml << AMCFG
global:
  smtp_smarthost: 'email-smtp.${aws_region}.amazonaws.com:587'
  smtp_from: '${ses_sender_email}'
  smtp_auth_username: ''
  smtp_auth_password: ''
  smtp_require_tls: true

route:
  receiver: 'email-alerts'
  group_by: ['alertname', 'severity']
  group_wait: 30s
  group_interval: 5m
  repeat_interval: 4h

  routes:
    - match:
        severity: critical
      receiver: 'email-alerts'
      repeat_interval: 1h

receivers:
  - name: 'email-alerts'
    email_configs:
      - to: '${alert_email}'
        send_resolved: true
        headers:
          Subject: '[AWS Cloud Sentinel] {{ .GroupLabels.alertname }}'

  - name: 'sns-alerts'
    sns_configs:
      - topic_arn: '${sns_topic_arn}'
        sigv4:
          region: ${aws_region}
AMCFG

    cat > /etc/systemd/system/alertmanager.service << AMSVC
[Unit]
Description=Prometheus Alertmanager
After=network.target

[Service]
Type=simple
User=root
ExecStart=/opt/alertmanager/alertmanager \
  --config.file=/etc/alertmanager/alertmanager.yml \
  --storage.path=/var/lib/alertmanager \
  --web.listen-address=0.0.0.0:9093

Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
AMSVC

    # -------------------------------------------------------------------------
    # Grafana
    # -------------------------------------------------------------------------
    echo "Installing Grafana ${grafana_version}..."
    cat > /etc/yum.repos.d/grafana.repo << GFREPO
[grafana]
name=grafana
baseurl=https://rpm.grafana.com
repo_gpgcheck=1
enabled=1
gpgcheck=1
gpgkey=https://rpm.grafana.com/gpg.key
sslverify=1
sslcacert=/etc/pki/tls/certs/ca-bundle.crt
GFREPO

    dnf install -y grafana-${grafana_version}

    # Grafana provisioning directories
    mkdir -p /etc/grafana/provisioning/datasources
    mkdir -p /etc/grafana/provisioning/dashboards
    mkdir -p /var/lib/grafana/dashboards

    cat > /etc/grafana/provisioning/datasources/prometheus.yml << GFDS
apiVersion: 1

datasources:
  - name: Prometheus
    type: prometheus
    access: proxy
    url: http://localhost:9090
    isDefault: true
    editable: false
GFDS

    cat > /etc/grafana/provisioning/dashboards/dashboard-provider.yml << GFDP
apiVersion: 1

providers:
  - name: 'default'
    orgId: 1
    folder: ''
    type: file
    disableDeletion: true
    updateIntervalSeconds: 30
    allowUiUpdates: false
    options:
      path: /var/lib/grafana/dashboards
GFDP

    systemctl daemon-reload
    systemctl enable grafana-server
    systemctl start grafana-server

    # -------------------------------------------------------------------------
    # CloudWatch Exporter
    # -------------------------------------------------------------------------
    echo "Installing CloudWatch Exporter ${cloudwatch_exporter_version}..."
    cd /tmp
    wget -q https://github.com/prometheus/cloudwatch_exporter/releases/download/v${cloudwatch_exporter_version}/cloudwatch_exporter-${cloudwatch_exporter_version}-linux-amd64.tar.gz
    tar xzf cloudwatch_exporter-${cloudwatch_exporter_version}-linux-amd64.tar.gz
    mv cloudwatch_exporter-${cloudwatch_exporter_version}-linux-amd64 /opt/cloudwatch_exporter
    rm -rf cloudwatch_exporter-${cloudwatch_exporter_version}*

    mkdir -p /etc/cloudwatch_exporter

    cat > /etc/cloudwatch_exporter/config.yml << CWECFG
region: ${aws_region}
metrics:
  - aws_namespace: AWS/RDS
    aws_metric_name: CPUUtilization
    aws_dimensions: [DBInstanceIdentifier]
    aws_statistics: [Average]

  - aws_namespace: AWS/RDS
    aws_metric_name: DatabaseConnections
    aws_dimensions: [DBInstanceIdentifier]
    aws_statistics: [Sum]

  - aws_namespace: AWS/RDS
    aws_metric_name: FreeStorageSpace
    aws_dimensions: [DBInstanceIdentifier]
    aws_statistics: [Average]

  - aws_namespace: AWS/RDS
    aws_metric_name: ReadLatency
    aws_dimensions: [DBInstanceIdentifier]
    aws_statistics: [Average]

  - aws_namespace: AWS/RDS
    aws_metric_name: WriteLatency
    aws_dimensions: [DBInstanceIdentifier]
    aws_statistics: [Average]

  - aws_namespace: AWS/RDS
    aws_metric_name: ReadIOPS
    aws_dimensions: [DBInstanceIdentifier]
    aws_statistics: [Average]

  - aws_namespace: AWS/RDS
    aws_metric_name: WriteIOPS
    aws_dimensions: [DBInstanceIdentifier]
    aws_statistics: [Average]
CWECFG

    cat > /etc/systemd/system/cloudwatch_exporter.service << CWESVC
[Unit]
Description=Prometheus CloudWatch Exporter
After=network.target

[Service]
Type=simple
User=root
ExecStart=/opt/cloudwatch_exporter/cloudwatch_exporter \
  --config.file=/etc/cloudwatch_exporter/config.yml \
  --web.listen-address=:9106

Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
CWESVC

    # -------------------------------------------------------------------------
    # Start all services
    # -------------------------------------------------------------------------
    systemctl daemon-reload
    systemctl enable prometheus alertmanager cloudwatch_exporter
    systemctl start prometheus alertmanager cloudwatch_exporter

    echo "Monitoring Hub bootstrap complete."
    echo "Grafana: http://$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4):3000"
    echo "Prometheus: http://$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4):9090"

elif [ "${role}" = "web-server" ]; then
    echo "Configuring Web Server..."

    # -------------------------------------------------------------------------
    # Nginx Web Server
    # -------------------------------------------------------------------------
    systemctl enable nginx
    systemctl start nginx

    # Simple health-check endpoint
    cat > /usr/share/nginx/html/index.html << NGINXIDX
<!DOCTYPE html>
<html>
<head><title>AWS Cloud Sentinel — Web Server</title></head>
<body>
<h1>AWS Cloud Sentinel</h1>
<p>Web Server — Operational</p>
<p>Host: $(hostname)</p>
</body>
</html>
NGINXIDX

    # -------------------------------------------------------------------------
    # iPerf3 Server (for network testing)
    # -------------------------------------------------------------------------
    cat > /etc/systemd/system/iperf3.service << IPERFSVC
[Unit]
Description=iPerf3 Server for Network Testing
After=network.target

[Service]
Type=simple
User=nobody
ExecStart=/usr/bin/iperf3 -s -p 5201

Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
IPERFSVC

    systemctl daemon-reload
    systemctl enable iperf3
    systemctl start iperf3

    echo "Web Server bootstrap complete."
fi

echo "============================================"
echo "Bootstrap finished for role: ${role}"
echo "============================================"