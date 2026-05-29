import pytest
from conftest import P4D_HOURLY_PRICE, P4D_SLICE_PRICE, P4D_GPUS, P4D_MIG_SLICES_PER_GPU


def test_extract_hourly_price(mock_boto3_pricing):
    from src.pricing_exporter.price_fetcher import PriceFetcher

    fetcher = PriceFetcher(region="us-east-1", instance_types=["p4d.24xlarge"])
    prices = fetcher.fetch_prices()

    assert "p4d.24xlarge" in prices
    assert abs(prices["p4d.24xlarge"]["hourly_price"] - P4D_HOURLY_PRICE) < 0.001


def test_per_slice_calculation(mock_boto3_pricing):
    from src.pricing_exporter.price_fetcher import PriceFetcher

    fetcher = PriceFetcher(region="us-east-1", instance_types=["p4d.24xlarge"])
    prices = fetcher.fetch_prices()

    expected_slice_price = P4D_HOURLY_PRICE / P4D_GPUS / P4D_MIG_SLICES_PER_GPU
    assert abs(prices["p4d.24xlarge"]["slice_price"] - expected_slice_price) < 0.0001


def test_stale_price_on_api_failure(mock_boto3_pricing_failure):
    from src.pricing_exporter.price_fetcher import PriceFetcher

    fetcher = PriceFetcher(region="us-east-1", instance_types=["p4d.24xlarge"])

    # First call fails — no cached price yet
    prices = fetcher.fetch_prices()
    assert prices == {}
    assert fetcher.is_stale is True


def test_stale_fallback_returns_last_known_good(mock_boto3_pricing, mock_boto3_pricing_failure):
    from src.pricing_exporter.price_fetcher import PriceFetcher

    fetcher = PriceFetcher(region="us-east-1", instance_types=["p4d.24xlarge"])

    # First call succeeds
    fetcher.fetch_prices()
    assert fetcher.is_stale is False

    # Simulate failure on next call
    fetcher._client.get_products.side_effect = Exception("API unreachable")
    prices = fetcher.fetch_prices()

    # Should return cached price
    assert "p4d.24xlarge" in prices
    assert abs(prices["p4d.24xlarge"]["slice_price"] - P4D_SLICE_PRICE) < 0.0001
    assert fetcher.is_stale is True
