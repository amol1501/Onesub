#!/usr/bin/env bash

set -eu

scenario="${1:-}"
resource_group="${ONESUB_RESOURCE_GROUP:-onesub-poc-rg}"
backend_vmss="${ONESUB_BACKEND_VMSS:-onesub-poc-backend-vmss}"

case "$scenario" in
    stop)
        service_action="stop"
        ;;
    restore)
        service_action="start"
        ;;
    *)
        echo "Usage: $0 {stop|restore}" >&2
        exit 2
        ;;
esac

instance_ids=$(az vmss list-instances \
    --resource-group "$resource_group" \
    --name "$backend_vmss" \
    --query '[].instanceId' \
    --output tsv)

if [ -z "$instance_ids" ]; then
    echo "No backend VMSS instances are running." >&2
    exit 1
fi

while IFS= read -r instance_id; do
    [ -n "$instance_id" ] || continue
    az vmss run-command invoke \
        --resource-group "$resource_group" \
        --name "$backend_vmss" \
        --instance-id "$instance_id" \
        --command-id RunShellScript \
        --scripts "systemctl $service_action onesub-backend.service" \
        --only-show-errors \
        --output none
done <<< "$instance_ids"

if [ "$scenario" = "stop" ]; then
    cat <<EOF
The OneSub backend service was stopped on the backend VMSS.
The alert rule should fire from syslog within five minutes.

Ask Azure SRE Agent:
"Investigate the OneSub backend service stopped alert in resource group
$resource_group. Diagnose the root cause from VMSS syslog and Azure Monitor,
then restore the service with approval."
EOF
fi
