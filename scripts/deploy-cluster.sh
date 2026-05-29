#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
REGION="${AWS_REGION:-us-west-2}"
CLUSTER_NAME="gpu-cost-attribution"

echo "=== Step 1: Creating EKS Cluster ==="
eksctl create cluster -f "$PROJECT_ROOT/eksctl/cluster.yaml"

echo "=== Step 2: Updating kubeconfig ==="
aws eks update-kubeconfig --region "$REGION" --name "$CLUSTER_NAME"

echo "=== Step 3: Creating BU namespaces ==="
kubectl apply -f "$PROJECT_ROOT/namespaces/namespaces.yaml"

echo "=== Step 4: Waiting for GPU node ==="
kubectl wait --for=condition=Ready nodes -l workload=gpu --timeout=600s

echo "=== Step 5: Pre-creating GPU Operator prerequisites ==="
kubectl create namespace gpu-operator --dry-run=client -o yaml | kubectl apply -f -

# Device plugin config (needed before GPU Operator installs device plugin)
kubectl create configmap device-plugin-config -n gpu-operator \
  --from-literal=mig-mixed='version: v1
flags:
  migStrategy: mixed
sharing:
  mig:
    renameByDefault: false' \
  --dry-run=client -o yaml | kubectl apply -f -

# DCGM metrics config (minimal fields to avoid scrape timeout on 56 MIG slices)
kubectl create configmap dcgm-metrics -n gpu-operator \
  --from-literal=dcgm-metrics.csv='DCGM_FI_DEV_GPU_TEMP, gauge, GPU temperature
DCGM_FI_PROF_GR_ENGINE_ACTIVE, gauge, SM activity ratio
' \
  --dry-run=client -o yaml | kubectl apply -f -

echo "=== Step 6: Installing NVIDIA GPU Operator ==="
helm repo add nvidia https://helm.ngc.nvidia.com/nvidia
helm repo update nvidia
helm install gpu-operator nvidia/gpu-operator \
  --namespace gpu-operator \
  -f "$PROJECT_ROOT/helm-values/gpu-operator.yaml" \
  --wait --timeout 10m

echo "=== Step 7: Waiting for GPU Operator components ==="
sleep 30
# Wait for device plugin (may need ConfigMap to mount first)
for i in $(seq 1 20); do
  READY=$(kubectl get pods -n gpu-operator -l app.kubernetes.io/component=nvidia-device-plugin --no-headers 2>/dev/null | grep "Running" | wc -l || echo "0")
  if [ "$READY" -gt 0 ]; then
    echo "  Device plugin running"
    break
  fi
  echo "  Attempt $i/20: Waiting for device plugin..."
  # If stuck, force-add the gpu.present label
  kubectl label nodes -l workload=gpu nvidia.com/gpu.present=true --overwrite 2>/dev/null || true
  sleep 15
done

echo "=== Step 8: Enabling MIG (all-1g.5gb = 56 slices) ==="
kubectl label nodes -l workload=gpu nvidia.com/mig.config=all-1g.5gb --overwrite

echo "Waiting for MIG Manager to configure GPUs (node may reboot)..."
sleep 30
kubectl wait --for=condition=Ready nodes -l workload=gpu --timeout=600s
sleep 60

# Check if deploy labels got stuck in paused state and fix
PAUSED=$(kubectl get nodes -l workload=gpu -o jsonpath='{.items[0].metadata.labels.nvidia\.com/gpu\.deploy\.device-plugin}' 2>/dev/null || echo "")
if [ "$PAUSED" = "paused-for-mig-change" ]; then
  echo "  Unpausing GPU Operator components after MIG change..."
  kubectl label nodes -l workload=gpu \
    nvidia.com/gpu.deploy.device-plugin=true \
    nvidia.com/gpu.deploy.dcgm-exporter=true \
    nvidia.com/gpu.deploy.gpu-feature-discovery=true \
    nvidia.com/gpu.deploy.dcgm=true \
    --overwrite
  sleep 30
fi

echo "=== Step 9: Verifying MIG slices ==="
for i in $(seq 1 30); do
  SLICES=$(kubectl get nodes -l workload=gpu -o jsonpath='{.items[0].status.allocatable.nvidia\.com/gpu}' 2>/dev/null || echo "0")
  if [ "$SLICES" != "0" ] && [ -n "$SLICES" ]; then
    echo "  MIG slices available: $SLICES"
    break
  fi
  echo "  Attempt $i/30: MIG slices not yet advertised, waiting 10s..."
  sleep 10
done

echo "=== Step 10: Configuring DCGM Exporter for MIG scale ==="
# Patch DCGM to use minimal metrics ConfigMap (avoids scrape timeout with 56 slices)
kubectl patch clusterpolicy cluster-policy --type='merge' \
  -p='{"spec":{"dcgmExporter":{"config":{"name":"dcgm-metrics"},"serviceMonitor":{"enabled":true,"honorLabels":true,"interval":"120s","additionalLabels":{"release":"kube-prometheus-stack"}}}}}' 2>/dev/null || true

# Patch automountServiceAccountToken on DCGM DaemonSet (for pod attribution)
sleep 10
kubectl patch ds -n gpu-operator -l app=nvidia-dcgm-exporter --type='json' \
  -p='[{"op": "replace", "path": "/spec/template/spec/automountServiceAccountToken", "value": true}]' 2>/dev/null || true

# Create RBAC for DCGM pod informer
kubectl apply -f - <<EOF
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: dcgm-exporter-pod-reader
rules:
  - apiGroups: [""]
    resources: ["pods", "nodes"]
    verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: dcgm-exporter-pod-reader
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: dcgm-exporter-pod-reader
subjects:
  - kind: ServiceAccount
    name: nvidia-dcgm-exporter
    namespace: gpu-operator
EOF

echo ""
echo "=== Cluster setup complete ==="
echo "  Region: $REGION"
echo "  Cluster: $CLUSTER_NAME"
echo "  GPU: p4d.24xlarge (8× A100)"
echo "  MIG: all-1g.5gb ($SLICES slices available)"
echo ""
echo "Next: make deploy-gpu-stack"
