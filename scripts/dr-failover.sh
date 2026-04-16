#!/bin/bash
# dr-failover.sh - Execute disaster recovery failover to secondary region

set -euo pipefail

ACTION=${1:-"status"}  # status | failover | failback
PRIMARY_CLUSTER="myapp-primary"
DR_CLUSTER="myapp-dr"
ROUTE53_ZONE_ID=${ROUTE53_ZONE_ID:-"YOUR_ZONE_ID"}
RECORD_NAME=${RECORD_NAME:-"app.example.com"}

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"; }
die() { log "ERROR: $*"; exit 1; }

check_primary_health() {
  log "Checking primary cluster health..."
  if kubectl --context="$PRIMARY_CLUSTER" get nodes &>/dev/null; then
    log "Primary cluster is healthy"
    return 0
  else
    log "Primary cluster is NOT responding"
    return 1
  fi
}

promote_dr_cluster() {
  log "Promoting DR cluster to active..."

  # Scale up DR cluster
  kubectl --context="$DR_CLUSTER" scale deployment --all --replicas=3 -n production

  # Wait for pods
  kubectl --context="$DR_CLUSTER" rollout status deployment -n production --timeout=5m

  log "DR cluster scaled up and ready"
}

update_dns_failover() {
  local target=$1
  log "Updating Route53 to point to: $target"

  aws route53 change-resource-record-sets \
    --hosted-zone-id "$ROUTE53_ZONE_ID" \
    --change-batch "{
      \"Changes\": [{
        \"Action\": \"UPSERT\",
        \"ResourceRecordSet\": {
          \"Name\": \"$RECORD_NAME\",
          \"Type\": \"CNAME\",
          \"TTL\": 60,
          \"ResourceRecords\": [{\"Value\": \"$target\"}]
        }
      }]
    }"
  log "DNS updated. Propagation may take up to 60 seconds."
}

promote_rds_replica() {
  log "Promoting RDS read replica to standalone..."
  REPLICA_ID=$(aws rds describe-db-instances \
    --query 'DBInstances[?ReadReplicaSourceDBInstanceIdentifier!=`null`].DBInstanceIdentifier' \
    --output text --region us-west-2)

  aws rds promote-read-replica \
    --db-instance-identifier "$REPLICA_ID" \
    --region us-west-2

  log "Waiting for RDS promotion..."
  aws rds wait db-instance-available \
    --db-instance-identifier "$REPLICA_ID" \
    --region us-west-2
  log "RDS replica promoted successfully"
}

case "$ACTION" in
  status)
    log "=== DR Status Check ==="
    check_primary_health && log "Primary: HEALTHY" || log "Primary: UNHEALTHY"
    kubectl --context="$DR_CLUSTER" get nodes | log "DR Cluster nodes:"
    ;;

  failover)
    log "=== INITIATING FAILOVER ==="
    log "This will switch traffic to DR cluster. Proceed? (yes/no)"
    read -r confirm
    [[ "$confirm" == "yes" ]] || die "Failover aborted by user"

    promote_dr_cluster
    promote_rds_replica
    DR_LB=$(kubectl --context="$DR_CLUSTER" get svc app-service -n production -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
    update_dns_failover "$DR_LB"
    log "=== FAILOVER COMPLETE. Monitor at https://$RECORD_NAME ==="
    ;;

  failback)
    log "=== INITIATING FAILBACK TO PRIMARY ==="
    PRIMARY_LB=$(kubectl --context="$PRIMARY_CLUSTER" get svc app-service -n production -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
    update_dns_failover "$PRIMARY_LB"
    log "=== FAILBACK DNS UPDATED ==="
    ;;

  *)
    die "Usage: $0 [status|failover|failback]"
    ;;
esac
