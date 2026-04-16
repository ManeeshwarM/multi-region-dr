terraform {
  required_version = ">= 1.7.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.0"
    }
  }
  backend "s3" {
    bucket         = "your-terraform-state"
    key            = "multi-region-dr/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-locks"
  }
}

provider "aws" {
  region = var.primary_region
  alias  = "primary"
}

provider "aws" {
  region = var.secondary_region
  alias  = "secondary"
}

provider "azurerm" {
  features {}
}

# EKS Primary Cluster
module "eks_primary" {
  source  = "./modules/eks"
  providers = { aws = aws.primary }

  cluster_name    = "${var.project}-primary"
  cluster_version = "1.29"
  region          = var.primary_region
  vpc_cidr        = "10.0.0.0/16"
  node_groups = {
    general = {
      instance_types = ["m5.xlarge"]
      min_size       = 3
      max_size       = 20
      desired_size   = 5
    }
  }
  tags = local.common_tags
}

# AKS Secondary Cluster (DR)
module "aks_secondary" {
  source = "./modules/aks"

  cluster_name        = "${var.project}-dr"
  location            = var.azure_region
  resource_group_name = "${var.project}-dr-rg"
  kubernetes_version  = "1.29"
  node_pools = {
    default = {
      vm_size    = "Standard_D4s_v3"
      min_count  = 2
      max_count  = 10
      node_count = 3
    }
  }
  tags = local.common_tags
}

# Route53 Health-Check Failover
module "route53_failover" {
  source = "./modules/route53"

  zone_id      = var.route53_zone_id
  domain       = var.domain
  primary_endpoint   = module.eks_primary.load_balancer_hostname
  secondary_endpoint = module.aks_secondary.load_balancer_ip
}

# RDS Multi-AZ with cross-region read replica
module "rds_primary" {
  source    = "./modules/rds"
  providers = { aws = aws.primary }

  identifier        = "${var.project}-primary"
  engine            = "postgres"
  engine_version    = "15.4"
  instance_class    = "db.r6g.xlarge"
  multi_az          = true
  storage_encrypted = true
  backup_retention  = 7
  tags              = local.common_tags
}

# Cross-region read replica
resource "aws_db_instance" "replica" {
  provider               = aws.secondary
  replicate_source_db    = module.rds_primary.arn
  instance_class         = "db.r6g.large"
  storage_encrypted      = true
  skip_final_snapshot    = false
  final_snapshot_identifier = "${var.project}-replica-final"
  tags                   = local.common_tags
}

locals {
  common_tags = {
    Project     = var.project
    Environment = var.environment
    ManagedBy   = "Terraform"
    DR          = "true"
  }
}
