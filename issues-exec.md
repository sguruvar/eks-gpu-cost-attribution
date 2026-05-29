# Deployment Execution Log

**Date**: 2026-05-27 / 2026-05-28 / 2026-05-29
**Profile**: dev (account 865119719287, user sivaaws)
**Final Region**: us-west-2
**Final Instance**: p4d.24xlarge (A100 with MIG)

## Issues Encountered & Resolved

| # | Issue | Fix |
|---|-------|-----|
| 1 | EKS 1.29 deprecated | Bumped to 1.32 |
| 2 | overrideBootstrapCommand needs custom AMI | Removed, used labels field |
| 3 | VPC limit 5/5 in us-east-1 | Deleted orphaned VPCs |
| 4 | p4d spot unavailable us-east-1 | Switched to on-demand |
| 5 | p4d on-demand unavailable us-east-1 (all AZs) | Moved to us-west-2 |
| 6 | g5.48xlarge capacity lost mid-session | Switched to g5.xlarge × 3 |
| 7 | A10G (g5) not MIG-capable | Pivoted back to p4d.24xlarge in us-west-2 |
| 8 | Grafana exposed as LoadBalancer (security alert) | Changed to ClusterIP |
| 9 | DCGM --collect-profiling-metrics flag removed in v4.5 | Removed flag |
| 10 | Prometheus/AlertManager PVCs pending (no StorageClass) | Removed storageSpec |
| 11 | DCGM OOMKilled (128Mi for 8 GPUs) | Increased to 4Gi |
| 12 | NVIDIA device plugin not scheduling (node affinity) | Added nvidia.com/gpu.present label |
| 13 | DCGM exporter missing ServiceAccount token | Patched automountServiceAccountToken |
| 14 | DCGM RBAC — can't list pods | Created ClusterRole + ClusterRoleBinding |
| 15 | Prometheus not honoring DCGM's namespace/pod labels | Set honorLabels: true on ServiceMonitor |
| 16 | OTel Collector can't scrape localhost:9400 (DaemonSet networking) | Switched to Prometheus direct scrape |
| 17 | DCGM timeout with default metrics (100+ fields × 56 slices) | Custom ConfigMap with 2 fields only |
| 18 | GPU Operator device-plugin stuck "paused-for-mig-change" | Manually set deploy labels to true |
| 19 | gpu-operator namespace showing $18/hr phantom cost | Filtered recording rules to BU namespaces only |
| 20 | gpu-burn binary at /root/gpu_burn not /usr/bin | Fixed path in loadgen manifests |
| 21 | CF stack AlreadyExists on retry | Wait for stack-delete-complete before recreating |
| 22 | device-plugin-config ConfigMap missing | Pre-created before GPU Operator install |

## Final Working State

```
==============================================
  EKS GPU COST ATTRIBUTION - PRODUCTION
==============================================

 Namespace            MIG Slices  Cost/hr   Utilization  Waste
 ─────────────────────────────────────────────────────────────
 gamedev              3           $1.18/hr  99.0%        1.0%  ✅
 genai                2           $0.78/hr  38.2%        61.8% ⚠️
 riskmanagement       2           $0.78/hr  59.9%        40.1% ⚠️

 Total: $2.74/hr across 7 MIG slices
 Price: $0.3921/hr per MIG slice (p4d.24xlarge via AWS Price List API)
 Alert: HighGPUWasteByNamespace firing for genai + riskmanagement
==============================================
```

## What's Running

- EKS 1.32 in us-west-2
- p4d.24xlarge with A100 MIG (all-1g.5gb = 56 available slices, 7 in use)
- NVIDIA GPU Operator v26.3 (driver, MIG Manager, DCGM, device plugin)
- kube-prometheus-stack (Prometheus + Grafana + AlertManager)
- Custom Python pricing exporter (AWS Price List API)
- 3 BU workloads: train-resnet50, serve-llm-inference, batch-risk-monte-carlo

## Cleanup

```bash
make destroy
# or
AWS_PROFILE=dev eksctl delete cluster --name gpu-cost-attribution --region us-west-2
```
