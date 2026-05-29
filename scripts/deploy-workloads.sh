#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

echo "=== Deploying GPU workloads per Business Unit ==="
echo ""
echo "  gamedev:        train-resnet50 (continuous burn ~100% utilization)"
echo "  genai:          serve-llm-inference (3s/7s duty cycle ~30% utilization)"
echo "  riskmanagement: batch-risk-monte-carlo (6s/4s duty cycle ~60% utilization)"
echo ""

kubectl apply -f "$PROJECT_ROOT/test/loadgen-gamedev.yaml"
kubectl apply -f "$PROJECT_ROOT/test/loadgen-genai.yaml"
kubectl apply -f "$PROJECT_ROOT/test/loadgen-riskmanagement.yaml"

echo ""
echo "=== Waiting for pods to schedule ==="
sleep 30

GAMEDEV=$(kubectl get pods -n gamedev --no-headers 2>/dev/null | grep -c Running || echo "0")
GENAI=$(kubectl get pods -n genai --no-headers 2>/dev/null | grep -c Running || echo "0")
RISK=$(kubectl get pods -n riskmanagement --no-headers 2>/dev/null | grep -c Running || echo "0")

echo "  gamedev:        $GAMEDEV pods running"
echo "  genai:          $GENAI pods running"
echo "  riskmanagement: $RISK pods running"
echo ""

TOTAL=$((GAMEDEV + GENAI + RISK))
if [ "$TOTAL" -eq 0 ]; then
  echo "WARNING: No pods running yet. MIG slices may not be advertised."
  echo "Check: kubectl get nodes -l workload=gpu -o jsonpath='{.items[0].status.allocatable.nvidia\\.com/gpu}'"
  echo ""
  echo "If 0, the MIG Manager may still be configuring. Wait 2-3 minutes and try:"
  echo "  kubectl get pods -n gamedev"
else
  echo "=== Workloads deployed ($TOTAL pods using MIG slices) ==="
fi

echo ""
echo "Wait 5-10 minutes for recording rules to produce cost metrics."
echo "Then check:"
echo "  make grafana     → http://localhost:3000 (admin / prom-operator)"
echo "  make validate    → automated metrics check"
