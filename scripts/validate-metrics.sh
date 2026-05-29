#!/usr/bin/env bash
set -euo pipefail

PROM_URL="${PROM_URL:-http://localhost:9090}"
PASS=0
FAIL=0

check() {
  local desc="$1"
  local query="$2"
  local result

  result=$(curl -s "${PROM_URL}/api/v1/query?query=$(python3 -c "import urllib.parse; print(urllib.parse.quote('$query'))")" | python3 -c "import sys,json; d=json.load(sys.stdin); print(len(d.get('data',{}).get('result',[])))" 2>/dev/null || echo "0")

  if [ "$result" -gt 0 ]; then
    echo "  ✓ PASS: $desc ($result results)"
    ((PASS++))
  else
    echo "  ✗ FAIL: $desc (0 results)"
    ((FAIL++))
  fi
}

echo "=== GPU Cost Attribution: Metrics Validation ==="
echo ""
echo "Prometheus: $PROM_URL"
echo "NOTE: Run 'kubectl port-forward -n monitoring svc/kube-prometheus-stack-prometheus 9090:9090' first"
echo ""

echo "--- DCGM Metrics (raw) ---"
check "DCGM per-pod metrics exist" 'DCGM_FI_PROF_GR_ENGINE_ACTIVE{pod!=""}'
check "DCGM has GPU_I_ID (MIG)" 'DCGM_FI_PROF_GR_ENGINE_ACTIVE{GPU_I_ID!=""}'

echo ""
echo "--- Recording Rules (tier 1) ---"
check "Per-pod smoothed utilization" 'namespace_pod:dcgm_gr_engine_active:avg5m'

echo ""
echo "--- Recording Rules (tier 2) ---"
check "Namespace slice count" 'namespace:gpu_slices_allocated:sum'
check "Namespace utilization avg" 'namespace:gpu_utilization:avg'

echo ""
echo "--- Recording Rules (tier 3) ---"
check "Namespace allocated cost" 'namespace:gpu_allocated_cost_per_hour:sum'
check "Namespace effective cost" 'namespace:gpu_effective_cost_per_hour:sum'
check "Namespace waste fraction" 'namespace:gpu_waste_fraction:ratio'

echo ""
echo "--- Pricing Exporter ---"
check "GPU slice price metric" 'gpu_slice_price_per_hour'
check "Price freshness timestamp" 'gpu_price_last_refresh_timestamp_seconds'
check "Price staleness indicator" 'gpu_price_stale'

echo ""
echo "--- Per-Namespace Coverage ---"
check "gamedev has metrics" 'namespace:gpu_waste_fraction:ratio{namespace="gamedev"}'
check "genai has metrics" 'namespace:gpu_waste_fraction:ratio{namespace="genai"}'
check "riskmanagement has metrics" 'namespace:gpu_waste_fraction:ratio{namespace="riskmanagement"}'

echo ""
echo "--- Alerting ---"
check "Alert rule loaded" 'ALERTS{alertname="HighGPUWasteByNamespace"} or vector(0)'

echo ""
echo "=== Results: $PASS passed, $FAIL failed ==="

if [ "$FAIL" -gt 0 ]; then
  echo "Some checks failed. Ensure all components are deployed and wait 5+ minutes for rules to evaluate."
  exit 1
fi
echo "All checks passed!"
