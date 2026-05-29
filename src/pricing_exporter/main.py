import logging
import threading
import time
from http.server import HTTPServer, BaseHTTPRequestHandler

from prometheus_client import generate_latest, CONTENT_TYPE_LATEST

from .config import get_config, GPU_INSTANCE_CONFIG
from .metrics import gpu_slice_price_per_hour, gpu_price_stale, gpu_price_last_refresh_timestamp_seconds
from .price_fetcher import PriceFetcher

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
logger = logging.getLogger(__name__)


class ExporterHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/metrics":
            output = generate_latest()
            self.send_response(200)
            self.send_header("Content-Type", CONTENT_TYPE_LATEST)
            self.end_headers()
            self.wfile.write(output)
        elif self.path == "/healthz":
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b"ok")
        elif self.path == "/readyz":
            if _fetcher and _fetcher.last_refresh_time > 0:
                self.send_response(200)
                self.end_headers()
                self.wfile.write(b"ready")
            else:
                self.send_response(503)
                self.end_headers()
                self.wfile.write(b"not ready")
        else:
            self.send_response(404)
            self.end_headers()

    def log_message(self, format, *args):
        pass


_fetcher: PriceFetcher | None = None


def refresh_loop(fetcher: PriceFetcher, config: dict):
    region = config["region"]

    while True:
        logger.info("Refreshing GPU prices...")
        prices = fetcher.fetch_prices()

        for instance_type, price_data in prices.items():
            gpu_config = GPU_INSTANCE_CONFIG.get(instance_type, {})
            gpu_slice_price_per_hour.labels(
                instance_type=instance_type,
                region=region,
                gpu_model=gpu_config.get("gpu_model", "unknown"),
                mig_profile=gpu_config.get("mig_profile", "unknown"),
            ).set(price_data["slice_price"])

            stale_val = 1.0 if fetcher.is_stale else 0.0
            gpu_price_stale.labels(instance_type=instance_type, region=region).set(stale_val)
            gpu_price_last_refresh_timestamp_seconds.labels(
                instance_type=instance_type, region=region
            ).set(fetcher.last_refresh_time)

        interval = config["refresh_interval_hours"] * 3600
        logger.info(f"Next refresh in {config['refresh_interval_hours']}h")
        time.sleep(interval)


def main():
    global _fetcher

    config = get_config()
    logger.info(f"Starting GPU Pricing Exporter: region={config['region']}, types={config['instance_types']}")

    _fetcher = PriceFetcher(region=config["region"], instance_types=config["instance_types"])

    refresh_thread = threading.Thread(target=refresh_loop, args=(_fetcher, config), daemon=True)
    refresh_thread.start()

    server = HTTPServer(("0.0.0.0", config["exporter_port"]), ExporterHandler)
    logger.info(f"Serving metrics on :{config['exporter_port']}/metrics")
    server.serve_forever()


if __name__ == "__main__":
    main()
