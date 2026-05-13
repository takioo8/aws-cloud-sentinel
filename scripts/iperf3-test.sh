#!/bin/bash
# =============================================================================
# AWS Cloud Sentinel — iPerf3 Network Validation Script
# =============================================================================
# Run this script from the monitoring hub to test network throughput and
# latency against the web server. Results are logged and can be correlated
# with Prometheus metrics on the Network Performance dashboard.
#
# Usage:
#   chmod +x iperf3-test.sh
#   ./iperf3-test.sh <WEB_SERVER_PRIVATE_IP>
#
# Example:
#   ./iperf3-test.sh 10.0.2.10

set -e

# =============================================================================
# Configuration
# =============================================================================
WEB_SERVER_IP="${1:?Usage: $0 <WEB_SERVER_PRIVATE_IP>}"
IPERF_PORT=5201
RESULTS_DIR="./iperf3-results"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
RESULTS_FILE="${RESULTS_DIR}/iperf3_${TIMESTAMP}.log"
SUMMARY_FILE="${RESULTS_DIR}/iperf3_summary_${TIMESTAMP}.txt"

mkdir -p "$RESULTS_DIR"

# =============================================================================
# Banner
# =============================================================================
echo "============================================" | tee "$SUMMARY_FILE"
echo "AWS Cloud Sentinel — iPerf3 Network Test" | tee -a "$SUMMARY_FILE"
echo "============================================" | tee -a "$SUMMARY_FILE"
echo "Target: ${WEB_SERVER_IP}:${IPERF_PORT}" | tee -a "$SUMMARY_FILE"
echo "Timestamp: $(date)" | tee -a "$SUMMARY_FILE"
echo "============================================" | tee -a "$SUMMARY_FILE"
echo "" | tee -a "$SUMMARY_FILE"

# =============================================================================
# Pre-flight Check
# =============================================================================
echo "[*] Checking iPerf3 installation..." | tee -a "$SUMMARY_FILE"
if ! command -v iperf3 &> /dev/null; then
    echo "[!] iPerf3 not found. Installing..."
    sudo dnf install -y iperf3
fi
echo "[+] iPerf3 version: $(iperf3 --version | head -1)" | tee -a "$SUMMARY_FILE"

echo "[*] Checking connectivity to ${WEB_SERVER_IP}:${IPERF_PORT}..." | tee -a "$SUMMARY_FILE"
if timeout 5 bash -c "echo > /dev/tcp/${WEB_SERVER_IP}/${IPERF_PORT}" 2>/dev/null; then
    echo "[+] iPerf3 server is reachable on ${WEB_SERVER_IP}:${IPERF_PORT}" | tee -a "$SUMMARY_FILE"
else
    echo "[!] Cannot reach iPerf3 server on ${WEB_SERVER_IP}:${IPERF_PORT}" | tee -a "$SUMMARY_FILE"
    echo "[!] Ensure the web server is running and iPerf3 service is active." | tee -a "$SUMMARY_FILE"
    exit 1
fi

# =============================================================================
# Test 1: TCP Throughput (Default)
# =============================================================================
echo "" | tee -a "$SUMMARY_FILE"
echo "--- Test 1: TCP Throughput (10 seconds) ---" | tee -a "$SUMMARY_FILE"
iperf3 -c "$WEB_SERVER_IP" -p "$IPERF_PORT" -t 10 -i 1 --json 2>&1 | tee -a "$RESULTS_FILE"

# Parse JSON result for summary
TCP_RESULT=$(iperf3 -c "$WEB_SERVER_IP" -p "$IPERF_PORT" -t 10 --json 2>/dev/null)
TCP_BPS=$(echo "$TCP_RESULT" | jq -r '.end.sum_received.bits_per_second // .end.sum_sent.bits_per_second // "N/A"')
TCP_MBPS=$(echo "scale=2; $TCP_BPS / 1000000" | bc 2>/dev/null || echo "N/A")
echo "TCP Throughput: ${TCP_MBPS} Mbps" | tee -a "$SUMMARY_FILE"

# =============================================================================
# Test 2: TCP Throughput (Reverse Direction)
# =============================================================================
echo "" | tee -a "$SUMMARY_FILE"
echo "--- Test 2: TCP Reverse Throughput (10 seconds) ---" | tee -a "$SUMMARY_FILE"
iperf3 -c "$WEB_SERVER_IP" -p "$IPERF_PORT" -t 10 -R -i 1 --json 2>&1 | tee -a "$RESULTS_FILE"

REV_RESULT=$(iperf3 -c "$WEB_SERVER_IP" -p "$IPERF_PORT" -t 10 -R --json 2>/dev/null)
REV_BPS=$(echo "$REV_RESULT" | jq -r '.end.sum_received.bits_per_second // .end.sum_sent.bits_per_second // "N/A"')
REV_MBPS=$(echo "scale=2; $REV_BPS / 1000000" | bc 2>/dev/null || echo "N/A")
echo "TCP Reverse Throughput: ${REV_MBPS} Mbps" | tee -a "$SUMMARY_FILE"

# =============================================================================
# Test 3: UDP Throughput
# =============================================================================
echo "" | tee -a "$SUMMARY_FILE"
echo "--- Test 3: UDP Throughput (10 seconds, 100M target) ---" | tee -a "$SUMMARY_FILE"
iperf3 -c "$WEB_SERVER_IP" -p "$IPERF_PORT" -t 10 -u -b 100M -i 1 --json 2>&1 | tee -a "$RESULTS_FILE"

UDP_RESULT=$(iperf3 -c "$WEB_SERVER_IP" -p "$IPERF_PORT" -t 10 -u -b 100M --json 2>/dev/null)
UDP_BPS=$(echo "$UDP_RESULT" | jq -r '.end.sum.bits_per_second // "N/A"')
UDP_LOSS=$(echo "$UDP_RESULT" | jq -r '.end.sum.lost_percent // "N/A"')
UDP_MBPS=$(echo "scale=2; $UDP_BPS / 1000000" | bc 2>/dev/null || echo "N/A")
echo "UDP Throughput: ${UDP_MBPS} Mbps" | tee -a "$SUMMARY_FILE"
echo "UDP Packet Loss: ${UDP_LOSS}%" | tee -a "$SUMMARY_FILE"

# =============================================================================
# Test 4: Parallel Streams (4 streams)
# =============================================================================
echo "" | tee -a "$SUMMARY_FILE"
echo "--- Test 4: TCP Parallel Streams (4 streams, 10 seconds) ---" | tee -a "$SUMMARY_FILE"
iperf3 -c "$WEB_SERVER_IP" -p "$IPERF_PORT" -t 10 -P 4 -i 1 --json 2>&1 | tee -a "$RESULTS_FILE"

PAR_RESULT=$(iperf3 -c "$WEB_SERVER_IP" -p "$IPERF_PORT" -t 10 -P 4 --json 2>/dev/null)
PAR_BPS=$(echo "$PAR_RESULT" | jq -r '.end.sum_received.bits_per_second // .end.sum_sent.bits_per_second // "N/A"')
PAR_MBPS=$(echo "scale=2; $PAR_BPS / 1000000" | bc 2>/dev/null || echo "N/A")
echo "Parallel (4 streams) Throughput: ${PAR_MBPS} Mbps" | tee -a "$SUMMARY_FILE"

# =============================================================================
# Test 5: Latency Test (small packets, high frequency)
# =============================================================================
echo "" | tee -a "$SUMMARY_FILE"
echo "--- Test 5: Latency Test (small packets, 30 seconds) ---" | tee -a "$SUMMARY_FILE"
iperf3 -c "$WEB_SERVER_IP" -p "$IPERF_PORT" -t 30 -l 64 -i 1 --json 2>&1 | tee -a "$RESULTS_FILE"

# =============================================================================
# Summary
# =============================================================================
echo "" | tee -a "$SUMMARY_FILE"
echo "============================================" | tee -a "$SUMMARY_FILE"
echo "Test Summary" | tee -a "$SUMMARY_FILE"
echo "============================================" | tee -a "$SUMMARY_FILE"
echo "TCP Throughput:        ${TCP_MBPS} Mbps" | tee -a "$SUMMARY_FILE"
echo "TCP Reverse Throughput: ${REV_MBPS} Mbps" | tee -a "$SUMMARY_FILE"
echo "UDP Throughput:        ${UDP_MBPS} Mbps (Loss: ${UDP_LOSS}%)" | tee -a "$SUMMARY_FILE"
echo "Parallel (4x) TCP:     ${PAR_MBPS} Mbps" | tee -a "$SUMMARY_FILE"
echo "" | tee -a "$SUMMARY_FILE"
echo "Full results saved to: ${RESULTS_FILE}" | tee -a "$SUMMARY_FILE"
echo "Summary saved to:      ${SUMMARY_FILE}" | tee -a "$SUMMARY_FILE"
echo "" | tee -a "$SUMMARY_FILE"
echo "[*] Check Grafana Network Performance dashboard to correlate results."
echo "[*] URL: http://<monitoring-hub-ip>:3000/d/network-performance"