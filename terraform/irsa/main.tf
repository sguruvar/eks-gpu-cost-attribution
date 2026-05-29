terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region
}

data "aws_caller_identity" "current" {}

data "aws_iam_policy_document" "pricing_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    effect  = "Allow"

    principals {
      type        = "Federated"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/${var.oidc_provider_url}"]
    }

    condition {
      test     = "StringEquals"
      variable = "${var.oidc_provider_url}:sub"
      values   = ["system:serviceaccount:${var.namespace}:${var.service_account_name}"]
    }

    condition {
      test     = "StringEquals"
      variable = "${var.oidc_provider_url}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "pricing_exporter" {
  name               = "gpu-pricing-exporter-irsa"
  assume_role_policy = data.aws_iam_policy_document.pricing_trust.json
}

data "aws_iam_policy_document" "pricing_permissions" {
  statement {
    actions   = ["pricing:GetProducts"]
    effect    = "Allow"
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "pricing_exporter" {
  name   = "pricing-get-products"
  role   = aws_iam_role.pricing_exporter.id
  policy = data.aws_iam_policy_document.pricing_permissions.json
}
