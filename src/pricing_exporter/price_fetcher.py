import json
import logging
import time

import boto3

from .config import GPU_INSTANCE_CONFIG, REGION_TO_LOCATION

logger = logging.getLogger(__name__)


class PriceFetcher:
    def __init__(self, region: str, instance_types: list[str]):
        self._region = region
        self._instance_types = instance_types
        self._client = boto3.client("pricing", region_name="us-east-1")
        self._cached_prices: dict[str, dict] = {}
        self.is_stale = False
        self.last_refresh_time: float = 0

    def fetch_prices(self) -> dict[str, dict]:
        location = REGION_TO_LOCATION.get(self._region)
        if not location:
            logger.error(f"Unknown region: {self._region}")
            self.is_stale = True
            return self._cached_prices

        prices = {}
        try:
            for instance_type in self._instance_types:
                price = self._fetch_instance_price(instance_type, location)
                if price is not None:
                    gpu_config = GPU_INSTANCE_CONFIG.get(instance_type, {})
                    gpus = gpu_config.get("gpus_per_instance", 1)
                    slices = gpu_config.get("mig_slices_per_gpu", 1)

                    prices[instance_type] = {
                        "hourly_price": price,
                        "gpu_price": price / gpus,
                        "slice_price": price / gpus / slices,
                    }

            if prices:
                self._cached_prices = prices
                self.is_stale = False
                self.last_refresh_time = time.time()
            else:
                self.is_stale = True

        except Exception as e:
            logger.warning(f"Price fetch failed, serving cached: {e}")
            self.is_stale = True

        return self._cached_prices

    def _fetch_instance_price(self, instance_type: str, location: str) -> float | None:
        try:
            response = self._client.get_products(
                ServiceCode="AmazonEC2",
                Filters=[
                    {"Type": "TERM_MATCH", "Field": "instanceType", "Value": instance_type},
                    {"Type": "TERM_MATCH", "Field": "location", "Value": location},
                    {"Type": "TERM_MATCH", "Field": "operatingSystem", "Value": "Linux"},
                    {"Type": "TERM_MATCH", "Field": "tenancy", "Value": "Shared"},
                    {"Type": "TERM_MATCH", "Field": "preInstalledSw", "Value": "NA"},
                    {"Type": "TERM_MATCH", "Field": "capacitystatus", "Value": "Used"},
                ],
                FormatVersion="aws_v1",
                MaxResults=1,
            )

            if not response.get("PriceList"):
                logger.warning(f"No pricing data for {instance_type} in {location}")
                return None

            product = json.loads(response["PriceList"][0])
            on_demand = product["terms"]["OnDemand"]

            for offer_term in on_demand.values():
                for dimension in offer_term["priceDimensions"].values():
                    if dimension["unit"] == "Hrs":
                        return float(dimension["pricePerUnit"]["USD"])

            return None

        except Exception as e:
            logger.error(f"Failed to fetch price for {instance_type}: {e}")
            raise
