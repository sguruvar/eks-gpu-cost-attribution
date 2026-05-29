# EKS GPU Cost Attribution with NVIDIA MIG

Per-namespace GPU cost attribution for multi-tenant EKS clusters using NVIDIA A100 MIG, DCGM Exporter, and Prometheus recording rules.

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│  EKS Cluster                                                │
│                                                             │
│  ┌─────────────┐  ┌─────────────┐  ┌──────────────────┐   │
│  │ gamedev     │  │ genai       │  │ riskmanagement   │   │
│  │ 3 MIG slices│  │ 2 MIG slices│  │ 2 MIG slices     │   │
│  │ ~97% util   │  │ ~32% util   │  │ ~59% util        │   │
│  └──────┬──────┘  └──────┬──────┘  └────────┬─────────┘   │
│         └─────────────────┼──────────────────┘             │
│                           ▼                                 │
│  ┌──────────────────────────────────────────────────────┐  │
│  │ p4d.24xlarge (8× A100, MIG all-1g.5gb = 56 slices)  │  │
│  │ NVIDIA GPU Operator (Driver + MIG Mgr + DCGM)       │  │
│  └────────────────────────┬─────────────────────────────┘  │
│                           │ DCGM metrics                    │
│  ┌────────────────────────▼─────────────────────────────┐  │
│  │ Prometheus → Recording Rules → Grafana + Alerts      │  │
│  │                                                      │  │
│  │ Tier 1: per-pod smoothed utilization                 │  │
│  │ Tier 2: per-namespace slice count + avg util         │  │
│  │ Tier 3: cost = slices × price, waste = 1 - util     │  │
│  └──────────────────────────────────────────────────────┘  │
│                                                             │
│  ┌──────────────────────────────────────────────────────┐  │
│  │ GPU Pricing Exporter (AWS Price List API)            │  │
│  │ $32.77/hr ÷ 8 GPUs ÷ 7 slices = $0.585/slice/hr    │  │
│  └──────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────┘
```

## Quick Start

```bash
# Prerequisites: eksctl, helm, kubectl, terraform, AWS credentials

# Deploy everything (~20 min)
make all

# Access Grafana
make grafana
# → http://localhost:3000 (admin / prom-operator)

# Tear down
make destroy
```

## What It Demonstrates

| Namespace | Workload | Slices | Utilization | Cost/hr | Waste |
|-----------|----------|--------|-------------|---------|-------|
| gamedev | train-resnet50 | 3 | ~97% | $1.18 | ~0% |
| genai | serve-llm-inference | 2 | ~32% | $0.78 | ~65% |
| riskmanagement | batch-risk-monte-carlo | 2 | ~59% | $0.78 | ~41% |

## Stack

- **EKS 1.32** on AWS (us-west-2)
- **NVIDIA GPU Operator** v26.3 (manages driver, MIG, DCGM, device plugin)
- **p4d.24xlarge** with A100 MIG (all-1g.5gb, 56 slices)
- **kube-prometheus-stack** (Prometheus + Grafana + AlertManager)
- **Custom Python Pricing Exporter** (AWS Price List API)
- **Prometheus Recording Rules** (3-tier cost calculation)

## Project Structure

```
├── eksctl/cluster.yaml           # EKS cluster definition
├── helm-values/
│   ├── gpu-operator.yaml         # NVIDIA GPU Operator config
│   ├── kube-prometheus-stack.yaml
│   └── otel-collector.yaml
├── src/pricing_exporter/         # Custom pricing exporter (Python)
├── deploy/pricing-exporter/      # K8s manifests
├── rules/
│   ├── gpu-recording-rules.yaml  # The cost math (PrometheusRule)
│   └── gpu-alerting-rules.yaml   # Waste alerting (>40% for 10m)
├── dashboards/                   # Grafana JSON
├── test/loadgen-*.yaml           # Per-BU GPU workloads
├── terraform/irsa/               # IAM role for pricing API
├── scripts/                      # Deployment automation
└── Makefile                      # Single-command deploy
```

## Key Technical Decisions

1. **MIG all-1g.5gb** — smallest slices (7 per GPU) for maximum multi-tenancy
2. **Custom DCGM metrics ConfigMap** — limits to 2 fields to avoid scrape timeout on 56 slices
3. **honorLabels: true** on ServiceMonitor — preserves DCGM's native namespace/pod labels
4. **Recording rules** (not query-time joins) — pre-computed cost for fast dashboards
5. **Dynamic pricing** (not hardcoded) — auto-adapts when AWS changes rates

## Cost to Run

| Resource | Cost/hr |
|----------|---------|
| EKS Control Plane | $0.10 |
| p4d.24xlarge | $32.77 |
| m5.large × 2 | $0.19 |
| **Total** | **~$33/hr** |

Recommended: run for 1-2 hours for demo, then `make destroy`.
