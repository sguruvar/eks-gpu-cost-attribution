import json
import pytest


SAMPLE_GET_PRODUCTS_RESPONSE = {
    "PriceList": [
        json.dumps({
            "product": {
                "productFamily": "Compute Instance",
                "attributes": {
                    "instanceType": "p4d.24xlarge",
                    "location": "US East (N. Virginia)",
                    "operatingSystem": "Linux",
                    "tenancy": "Shared",
                },
            },
            "terms": {
                "OnDemand": {
                    "OFFER123.TERM456": {
                        "priceDimensions": {
                            "OFFER123.TERM456.RATE789": {
                                "unit": "Hrs",
                                "pricePerUnit": {"USD": "32.7726"},
                            }
                        }
                    }
                }
            },
        })
    ]
}

P4D_HOURLY_PRICE = 32.7726
P4D_GPUS = 8
P4D_MIG_SLICES_PER_GPU = 7
P4D_TOTAL_SLICES = P4D_GPUS * P4D_MIG_SLICES_PER_GPU  # 56
P4D_SLICE_PRICE = P4D_HOURLY_PRICE / P4D_GPUS / P4D_MIG_SLICES_PER_GPU


@pytest.fixture
def mock_boto3_pricing(mocker):
    mock_client = mocker.MagicMock()
    mock_client.get_products.return_value = SAMPLE_GET_PRODUCTS_RESPONSE
    mocker.patch("boto3.client", return_value=mock_client)
    return mock_client


@pytest.fixture
def mock_boto3_pricing_failure(mocker):
    mock_client = mocker.MagicMock()
    mock_client.get_products.side_effect = Exception("API unreachable")
    mocker.patch("boto3.client", return_value=mock_client)
    return mock_client
