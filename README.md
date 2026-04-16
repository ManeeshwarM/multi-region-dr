# Multi-Region DR Architecture

Production-grade multi-region disaster recovery using Terraform, EKS, AKS, Route53, and HPA.

## Key Metrics
- **Uptime SLA**: 99.97%
- **Provisioning Time**: ↓60%
- **Production Workloads**: 20+

## Tech Stack
Terraform · EKS · AKS · Route53 · HPA

## Architecture
```
Route53 (Health-check failover)
    ├── Primary: AWS us-east-1 (EKS)
    │       └── RDS Multi-AZ + S3 cross-region replication
    └── Secondary: Azure eastus (AKS)
            └── Azure SQL + Blob Storage sync
```

## RTO/RPO
| Tier | RTO | RPO |
|------|-----|-----|
| Critical | 5 min | 1 min |
| Standard | 30 min | 15 min |
| Batch | 4 hrs | 1 hr |

## Getting Started
```bash
cd terraform/
terraform init
terraform workspace new production
terraform plan -var-file=environments/production.tfvars
terraform apply -var-file=environments/production.tfvars
```
