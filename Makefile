SHELL := /bin/bash
.DEFAULT_GOAL := help
REGION ?= us-west-2
CLUSTER_NAME := gpu-cost-attribution

export AWS_REGION := $(REGION)

.PHONY: help all create-cluster deploy-gpu-stack deploy-workloads validate grafana prometheus destroy

help:
	@echo "EKS GPU Cost Attribution"
	@echo ""
	@echo "  make all              Full deploy: cluster → stack → workloads (~25 min)"
	@echo "  make create-cluster   EKS + GPU Operator + MIG (~15 min)"
	@echo "  make deploy-gpu-stack Prometheus + Pricing Exporter + Rules + Dashboard (~5 min)"
	@echo "  make deploy-workloads GPU workloads per BU namespace (~1 min)"
	@echo "  make validate         Verify metrics pipeline end-to-end"
	@echo "  make grafana          Port-forward Grafana to localhost:3000"
	@echo "  make prometheus       Port-forward Prometheus to localhost:9090"
	@echo "  make destroy          Delete everything"
	@echo ""
	@echo "Prerequisites: eksctl, helm, kubectl, terraform, aws (configured)"
	@echo "Cost: ~$$33/hr (p4d.24xlarge on-demand)"

all: create-cluster deploy-gpu-stack deploy-workloads
	@echo ""
	@echo "=============================="
	@echo "  DEPLOY COMPLETE"
	@echo "=============================="
	@echo ""
	@echo "Wait 5-10 minutes for metrics to populate, then:"
	@echo "  make grafana  → http://localhost:3000 (admin / prom-operator)"
	@echo "  make validate → check metrics pipeline"
	@echo ""
	@echo "When done: make destroy"

create-cluster:
	bash scripts/deploy-cluster.sh

deploy-gpu-stack:
	bash scripts/deploy-gpu-stack.sh

deploy-workloads:
	bash scripts/deploy-workloads.sh

validate:
	@kubectl port-forward -n monitoring svc/kube-prometheus-stack-prometheus 9090:9090 & \
	PF=$$!; sleep 5; \
	echo "=== GPU Cost Attribution Validation ==="; echo ""; \
	echo "Slices:"; \
	curl -s 'http://localhost:9090/api/v1/query' --data-urlencode 'query=namespace:gpu_slices_allocated:sum' | \
	  python3 -c "import sys,json;[print(f'  {r[\"metric\"][\"namespace\"]}: {r[\"value\"][1]}') for r in json.loads(sys.stdin.read()).get('data',{}).get('result',[])]"; \
	echo ""; echo "Cost/hr:"; \
	curl -s 'http://localhost:9090/api/v1/query' --data-urlencode 'query=namespace:gpu_allocated_cost_per_hour:sum' | \
	  python3 -c "import sys,json;[print(f'  {r[\"metric\"][\"namespace\"]}: \$${float(r[\"value\"][1]):.2f}') for r in json.loads(sys.stdin.read()).get('data',{}).get('result',[])]"; \
	echo ""; echo "Waste:"; \
	curl -s 'http://localhost:9090/api/v1/query' --data-urlencode 'query=namespace:gpu_waste_fraction:ratio' | \
	  python3 -c "import sys,json;[print(f'  {r[\"metric\"][\"namespace\"]}: {float(r[\"value\"][1]):.1%}') for r in json.loads(sys.stdin.read()).get('data',{}).get('result',[])]"; \
	echo ""; kill $$PF 2>/dev/null

grafana:
	@echo "Grafana: http://localhost:3000 (admin / prom-operator)"
	@kubectl port-forward -n monitoring svc/kube-prometheus-stack-grafana 3000:80

prometheus:
	@echo "Prometheus: http://localhost:9090"
	@kubectl port-forward -n monitoring svc/kube-prometheus-stack-prometheus 9090:9090

destroy:
	@echo "Deleting cluster and all resources..."
	-cd terraform/irsa && terraform destroy -auto-approve 2>/dev/null
	eksctl delete cluster --name $(CLUSTER_NAME) --region $(REGION) --force
	@echo "Done. All resources deleted."
