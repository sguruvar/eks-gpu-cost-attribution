# Known Issues & Limitations

## DCGM Exporter Scrape Timeout at 56 MIG Slices

**Symptom:** With all 56 MIG slices active and the default DCGM metrics file (~100 fields), the Prometheus scrape times out (>120s).

**Root cause:** DCGM Exporter v4.5 generates thousands of metric series (100 fields × 56 instances) which takes too long to serialize.

**Workaround (applied):** Custom `dcgm-metrics` ConfigMap with only 2 fields (`DCGM_FI_PROF_GR_ENGINE_ACTIVE`, `DCGM_FI_DEV_GPU_TEMP`). This reduces scrape time to <2s.

**Impact:** Only GPU utilization and temperature are collected. Other fields (memory usage, power, etc.) are not available in Prometheus.

**Future fix:** NVIDIA DCGM team is aware of this scaling issue. Expect a fix in DCGM v4.6+.

## Workload Replicas Limited to ~7 (Not Full 56)

**Symptom:** We run 7 pods (3+2+2) instead of filling all 56 MIG slices.

**Root cause:** With 56 pods running + DCGM trying to profile all 56 slices via `DCGM_FI_PROF_GR_ENGINE_ACTIVE`, the combined load causes DCGM to crash or timeout. At 7 pods, DCGM responds in <1s.

**Impact:** Cost attribution works correctly for the 7 active slices. The remaining 49 idle slices are filtered out of recording rules.

## gpu-operator Namespace Appears in Raw Metrics

**Symptom:** DCGM reports metrics for all 56 MIG slices regardless of pod occupancy. Unoccupied slices get attributed to the `gpu-operator` namespace.

**Workaround (applied):** Recording rules filter to `{namespace=~"gamedev|genai|riskmanagement"}`.

**Impact:** If you add new BU namespaces, update the regex in `rules/gpu-recording-rules.yaml`.

## MIG Configuration Requires Node Reboot

**Symptom:** After applying `nvidia.com/mig.config=all-1g.5gb`, the MIG Manager may reboot the GPU node (60-120s downtime).

**Impact:** One-time during setup. Subsequent workload deployments don't trigger reboots.

## p4d.24xlarge Availability

**Symptom:** p4d.24xlarge may not be available in all AZs or all regions.

**Workaround:** The cluster.yaml specifies us-west-2 with AZs a/b/c which typically have capacity. If you get `InsufficientInstanceCapacity`, try a different region or use spot pricing.

## OTel Collector Not in Pipeline

**Current state:** Prometheus scrapes DCGM directly (via ServiceMonitor). The OTel Collector helm values exist but are not in the critical path.

**Why:** DCGM's `honorLabels: true` on the ServiceMonitor passes through namespace/pod labels natively. OTel would add metadata enrichment but isn't required for the core cost attribution to work.

## A10G (g5 instances) Do Not Support MIG

If you try to use g5.xlarge/g5.12xlarge/g5.48xlarge: MIG is not supported on A10G GPUs. The GPU Operator will correctly report `nvidia.com/mig.capable=false`. Only A100 (p4d/p4de) and H100 (p5) support MIG.
