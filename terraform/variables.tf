variable "project" {
  description = "Project name used for resource naming"
  type        = string
  default     = "myapp"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "production"
}

variable "primary_region" {
  description = "AWS primary region"
  type        = string
  default     = "us-east-1"
}

variable "secondary_region" {
  description = "AWS secondary/DR region"
  type        = string
  default     = "us-west-2"
}

variable "azure_region" {
  description = "Azure region for AKS DR cluster"
  type        = string
  default     = "eastus"
}

variable "route53_zone_id" {
  description = "Route53 hosted zone ID"
  type        = string
}

variable "domain" {
  description = "Application domain name"
  type        = string
}
