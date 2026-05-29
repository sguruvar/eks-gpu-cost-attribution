from prometheus_client import Gauge

gpu_slice_price_per_hour = Gauge(
    "gpu_slice_price_per_hour",
    "Current on-demand price per MIG slice per hour in USD",
    ["instance_type", "region", "gpu_model", "mig_profile"],
)

gpu_price_stale = Gauge(
    "gpu_price_stale",
    "Whether the price data is stale (1=stale, 0=fresh)",
    ["instance_type", "region"],
)

gpu_price_last_refresh_timestamp_seconds = Gauge(
    "gpu_price_last_refresh_timestamp_seconds",
    "Unix timestamp of last successful price refresh",
    ["instance_type", "region"],
)
