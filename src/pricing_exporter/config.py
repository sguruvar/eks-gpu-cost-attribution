import os
from typing import Any

REGION_TO_LOCATION: dict[str, str] = {
    "us-east-1": "US East (N. Virginia)",
    "us-east-2": "US East (Ohio)",
    "us-west-1": "US West (N. California)",
    "us-west-2": "US West (Oregon)",
    "eu-west-1": "EU (Ireland)",
    "eu-west-2": "EU (London)",
    "eu-central-1": "EU (Frankfurt)",
    "ap-southeast-1": "Asia Pacific (Singapore)",
    "ap-northeast-1": "Asia Pacific (Tokyo)",
}

GPU_INSTANCE_CONFIG: dict[str, dict[str, Any]] = {
    "g5.12xlarge": {
        "gpus_per_instance": 4,
        "mig_slices_per_gpu": 3,
        "mig_profile": "1g.6gb",
        "gpu_model": "A10G",
    },
    "p4d.24xlarge": {
        "gpus_per_instance": 8,
        "mig_slices_per_gpu": 7,
        "mig_profile": "1g.5gb",
        "gpu_model": "A100",
    },
}


def get_config() -> dict[str, Any]:
    region = os.environ.get("AWS_REGION", "us-west-2")
    instance_types = os.environ.get("INSTANCE_TYPES", "g5.12xlarge").split(",")
    refresh_interval_hours = int(os.environ.get("REFRESH_INTERVAL_HOURS", "6"))
    exporter_port = int(os.environ.get("EXPORTER_PORT", "9100"))

    return {
        "region": region,
        "instance_types": [t.strip() for t in instance_types],
        "refresh_interval_hours": refresh_interval_hours,
        "exporter_port": exporter_port,
    }
