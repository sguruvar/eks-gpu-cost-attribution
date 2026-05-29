variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
  default     = "gpu-cost-attribution"
}

variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-west-2"
}

variable "oidc_provider_url" {
  description = "EKS OIDC provider URL (without https://)"
  type        = string
}

variable "namespace" {
  description = "Kubernetes namespace for the pricing exporter"
  type        = string
  default     = "monitoring"
}

variable "service_account_name" {
  description = "Kubernetes service account name"
  type        = string
  default     = "gpu-pricing-exporter"
}
