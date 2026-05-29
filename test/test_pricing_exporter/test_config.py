def test_region_to_location_mapping():
    from src.pricing_exporter.config import REGION_TO_LOCATION

    assert REGION_TO_LOCATION["us-east-1"] == "US East (N. Virginia)"
    assert REGION_TO_LOCATION["us-west-2"] == "US West (Oregon)"
    assert REGION_TO_LOCATION["eu-west-1"] == "EU (Ireland)"


def test_gpu_config_p4d():
    from src.pricing_exporter.config import GPU_INSTANCE_CONFIG

    p4d = GPU_INSTANCE_CONFIG["p4d.24xlarge"]
    assert p4d["gpus_per_instance"] == 8
    assert p4d["mig_slices_per_gpu"] == 7
    assert p4d["mig_profile"] == "1g.5gb"
    assert p4d["gpu_model"] == "A100"
