# Cost Formula Documentation

## Formulas

### Allocated Cost Per Hour (per namespace)

```
namespace:gpu_allocated_cost_per_hour:sum =
    count(DCGM_FI_PROF_GR_ENGINE_ACTIVE{pod!=""}) by (namespace)
    × gpu_slice_price_per_hour
```

**Meaning**: Number of MIG slices actively assigned to pods in a namespace, multiplied by the per-slice hourly price.

### Effective Cost Per Hour (per namespace)

```
namespace:gpu_effective_cost_per_hour:sum =
    namespace:gpu_allocated_cost_per_hour:sum × namespace:gpu_utilization:avg
```

**Meaning**: The portion of allocated cost that corresponds to actual GPU compute usage.

### Waste Fraction (per namespace)

```
namespace:gpu_waste_fraction:ratio = 1 - namespace:gpu_utilization:avg
```

**Meaning**: Fraction of allocated GPU capacity not being utilized. A value of 0.7 means 70% of the paid GPU capacity is idle.

## Error Margins

| Source | Margin | Cause |
|--------|--------|-------|
| Price accuracy | ±0% (at refresh time) | Price List API returns exact on-demand rate |
| Price staleness | Up to 6h behind | Refresh interval is 6 hours; AWS price changes are rare (weeks/months) |
| Utilization accuracy | ±5% | DCGM samples at 30s intervals; 5-minute avg smooths noise but may miss sub-30s spikes |
| Slice count accuracy | Exact | Count of active DCGM metric series is deterministic |
| Cost attribution | ±5% vs actual AWS bill | Combines utilization smoothing + scrape gaps (OTel restart) |

## Data Freshness Guarantees

| Metric | Freshness | Source |
|--------|-----------|--------|
| GPU utilization (per pod) | ≤30s | DCGM scrape interval |
| Smoothed utilization (per pod) | 5-minute rolling average | Recording rule `avg_over_time[5m]` |
| Namespace aggregation | ≤60s | Recording rule eval interval |
| Per-slice price | ≤6h | Pricing exporter refresh cycle |
| Cost calculation | ≤60s after rule eval | Tier-3 recording rule |
| Alert evaluation | ≤60s after waste change | Prometheus alert eval interval |
| Alert firing | 10 min after threshold breach | `for: 10m` in alert rule |

## Assumptions

- Only on-demand pricing is tracked (no spot, reserved, or savings plans)
- Idle slices (no pod scheduled) are not counted in any namespace's cost
- A pod holding a slice but doing zero compute still counts as "allocated" (waste = 100% for that slice)
- Price is per-slice regardless of workload intensity — there is no per-FLOP pricing
