#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
REGION="${AWS_REGION:-us-west-2}"
CLUSTER_NAME="gpu-cost-attribution"
HELM_NS="monitoring"

echo "=== Step 1: Creating monitoring namespace ==="
kubectl create namespace "$HELM_NS" --dry-run=client -o yaml | kubectl apply -f -

echo "=== Step 2: Installing kube-prometheus-stack ==="
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update prometheus-community
helm install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  --namespace "$HELM_NS" \
  -f "$PROJECT_ROOT/helm-values/kube-prometheus-stack.yaml" \
  --wait --timeout 5m

echo "=== Step 3: Deploying GPU Pricing Exporter ==="
# Create IRSA role
OIDC_URL=$(aws eks describe-cluster --region "$REGION" --name "$CLUSTER_NAME" \
  --query 'cluster.identity.oidc.issuer' --output text | sed 's|https://||')
ACCOUNT_ID=$(aws sts get-caller-identity --query 'Account' --output text)

cd "$PROJECT_ROOT/terraform/irsa"
terraform init -input=false
terraform apply -auto-approve -var="oidc_provider_url=$OIDC_URL"
ROLE_ARN=$(terraform output -raw role_arn)
cd "$PROJECT_ROOT"

# Create pricing exporter code ConfigMap
kubectl create configmap pricing-exporter-code -n "$HELM_NS" \
  --from-file=__init__.py="$PROJECT_ROOT/src/pricing_exporter/__init__.py" \
  --from-file=config.py="$PROJECT_ROOT/src/pricing_exporter/config.py" \
  --from-file=metrics.py="$PROJECT_ROOT/src/pricing_exporter/metrics.py" \
  --from-file=price_fetcher.py="$PROJECT_ROOT/src/pricing_exporter/price_fetcher.py" \
  --from-file=main.py="$PROJECT_ROOT/src/pricing_exporter/main.py" \
  --dry-run=client -o yaml | kubectl apply -f -

# Update service account with IRSA role ARN
sed "s|REPLACE_WITH_TERRAFORM_OUTPUT|$ROLE_ARN|g" \
  "$PROJECT_ROOT/deploy/pricing-exporter/serviceaccount.yaml" | kubectl apply -f -

# Deploy remaining pricing exporter resources
kubectl apply -f "$PROJECT_ROOT/deploy/pricing-exporter/configmap.yaml"
kubectl apply -f "$PROJECT_ROOT/deploy/pricing-exporter/deployment.yaml"
kubectl apply -f "$PROJECT_ROOT/deploy/pricing-exporter/service.yaml"
kubectl apply -f "$PROJECT_ROOT/deploy/pricing-exporter/servicemonitor.yaml"

echo "=== Step 4: Applying Prometheus Rules ==="
kubectl apply -f "$PROJECT_ROOT/rules/gpu-recording-rules.yaml"
kubectl apply -f "$PROJECT_ROOT/rules/gpu-alerting-rules.yaml"

echo "=== Step 5: Deploying Grafana Dashboard ==="
kubectl create configmap gpu-cost-attribution-dashboard \
  --from-file=gpu-cost-attribution.json="$PROJECT_ROOT/dashboards/gpu-cost-attribution.json" \
  -n "$HELM_NS" --dry-run=client -o yaml | kubectl apply -f -
kubectl label configmap gpu-cost-attribution-dashboard -n "$HELM_NS" grafana_dashboard=1 --overwrite

echo ""
echo "=== GPU observability stack deployed ==="
echo ""
echo "Access:"
echo "  Prometheus: kubectl port-forward -n $HELM_NS svc/kube-prometheus-stack-prometheus 9090:9090"
echo "  Grafana:    kubectl port-forward -n $HELM_NS svc/kube-prometheus-stack-grafana 3000:80"
echo "              Login: admin / prom-operator"
echo ""
echo "Next: make deploy-workloads"
