# Runbook: HighGPUWasteByNamespace

## What This Alert Means

A business unit namespace has been using less than 60% of its allocated GPU capacity (MIG slices) for more than 10 consecutive minutes. This means the namespace is paying for GPU slices that are not being fully utilized.

**Threshold**: Waste > 40% sustained for 10 minutes
**Severity**: Warning

## Investigation Steps

1. **Identify the namespace**:
   ```promql
   namespace:gpu_waste_fraction:ratio > 0.4
   ```

2. **Check per-pod utilization in that namespace**:
   ```promql
   namespace_pod:dcgm_gr_engine_active:avg5m{namespace="<NAMESPACE>"}
   ```

3. **Identify underutilizing pods**:
   ```promql
   namespace_pod:dcgm_gr_engine_active:avg5m{namespace="<NAMESPACE>"} < 0.3
   ```

4. **Check resource requests vs actual usage**:
   ```bash
   kubectl get pods -n <NAMESPACE> -o custom-columns='NAME:.metadata.name,GPU_REQ:.spec.containers[*].resources.limits.nvidia\.com/mig-1g\.5gb'
   ```

5. **Check if pods are idle or doing light work**:
   ```bash
   kubectl top pods -n <NAMESPACE>
   ```

## Remediation Options

### 1. Right-size GPU Requests
If pods request MIG slices but use minimal GPU, consider:
- Reducing the number of MIG slices requested
- Batching workloads to improve utilization per slice

### 2. Contact Namespace Owner
Notify the business unit (gamedev/genai/riskmanagement) team lead:
- Share the waste percentage and duration
- Ask if workloads can be consolidated or rescheduled

### 3. Scale Down Idle Pods
If pods are idle (utilization near 0):
```bash
kubectl scale deployment <DEPLOYMENT> -n <NAMESPACE> --replicas=0
```

### 4. Implement GPU Autoscaling
Consider adding KEDA or custom HPA based on GPU utilization to automatically scale down when waste is high.

## Resolution

The alert will auto-resolve when the namespace's GPU waste drops below 40% for a sustained period. No manual acknowledgement required.

## Escalation

If waste persists after contacting the namespace owner:
1. Escalate to platform team lead
2. Consider implementing resource quotas on the namespace
3. Review MIG slice allocation policy
