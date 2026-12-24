#!/usr/bin/env bash

set -eu

scenario="${1:-}"
resource_group="${ONESUB_RESOURCE_GROUP:-onesub-poc-rg}"
backend_vmss="${ONESUB_BACKEND_VMSS:-onesub-poc-backend-vmss}"
postgres_server="${ONESUB_POSTGRES_SERVER:-onesub-db-e87494}"
frontend_ip="${ONESUB_FRONTEND_IP:-}"
domain="${ONESUB_DOMAIN:-onesub.in}"

case "$scenario" in
    stop-backend|stop)
        service_action="stop"
        ;;
    restore-backend|restore)
        service_action="start"
        ;;
    stop-db)
        service_action=""
        ;;
    restore-db)
        service_action=""
        ;;
    payment-failure|restore-payment)
        service_action=""
        ;;
    *)
        echo "Usage: $0 {stop-backend|restore-backend|stop-db|restore-db|payment-failure|restore-payment}" >&2
        exit 2
        ;;
esac

if [ "$scenario" = "payment-failure" ] || [ "$scenario" = "restore-payment" ]; then
    instance_ids=$(az vmss list-instances \
        --resource-group "$resource_group" \
        --name "$backend_vmss" \
        --query '[].instanceId' \
        --output tsv)
    if [ -z "$instance_ids" ]; then
        echo "No backend VMSS instances are running." >&2
        exit 1
    fi

    if [ "$scenario" = "payment-failure" ]; then
        service_command='install -d -m 0755 /etc/systemd/system/onesub-backend.service.d; printf "%s\n" "[Service]" "Environment=ONESUB_PAYMENT_DEMO_FAILURE=true" > /etc/systemd/system/onesub-backend.service.d/onesub-payment-demo.conf; systemctl daemon-reload; systemctl restart onesub-backend.service'
    else
        service_command='rm -f /etc/systemd/system/onesub-backend.service.d/onesub-payment-demo.conf; systemctl daemon-reload; systemctl restart onesub-backend.service'
    fi

    while IFS= read -r instance_id; do
        [ -n "$instance_id" ] || continue
        az vmss run-command invoke \
            --resource-group "$resource_group" \
            --name "$backend_vmss" \
            --instance-id "$instance_id" \
            --command-id RunShellScript \
            --scripts "$service_command" \
            --only-show-errors \
            --output none
    done <<< "$instance_ids"

    if [ "$scenario" = "payment-failure" ]; then
        echo "Payment failure enabled. Open the authenticated OneSub Payments page and select a subscription."
        echo "After the demo, run RESTORE_PAYMENT; the fault is not enabled by default."
    else
        echo "Payment failure disabled. The backend was restarted."
    fi
    exit 0
fi

if [ "$scenario" = "stop-db" ] || [ "$scenario" = "restore-db" ]; then
    if [ "$scenario" = "stop-db" ]; then
        az postgres flexible-server stop \
            --resource-group "$resource_group" \
            --name "$postgres_server" \
            --only-show-errors \
            --output none
        expected_state="Stopped"
    else
        az postgres flexible-server start \
            --resource-group "$resource_group" \
            --name "$postgres_server" \
            --only-show-errors \
            --output none
        expected_state="Ready"
    fi

    attempt=1
    while [ "$attempt" -le 36 ]; do
        server_state=$(az postgres flexible-server show \
            --resource-group "$resource_group" \
            --name "$postgres_server" \
            --query state \
            --output tsv)
        if [ "$server_state" = "$expected_state" ]; then
            break
        fi
        attempt=$((attempt + 1))
        sleep 10
    done

    if [ "$server_state" != "$expected_state" ]; then
        echo "PostgreSQL did not reach $expected_state." >&2
        exit 1
    fi

    if [ "$scenario" = "stop-db" ]; then
        if [ -z "$frontend_ip" ]; then
            echo "ONESUB_FRONTEND_IP is required for database failure traffic." >&2
            exit 1
        fi
        work_dir=$(mktemp -d "${TMPDIR:-/tmp}/onesub-db-failure.XXXXXX")
        trap 'rm -rf "$work_dir"' EXIT
        curl --max-time 10 --silent --show-error \
            --cookie-jar "$work_dir/cookies" \
            --resolve "$domain:443:$frontend_ip" \
            "https://$domain/api/v1/auth/csrf" > "$work_dir/csrf.json"
        csrf_token=$(python3 -c \
            'import json,sys; print(json.load(open(sys.argv[1]))["data"]["token"])' \
            "$work_dir/csrf.json")

        set +e
        seq 1 20 | xargs -n1 -P5 -I{} curl --max-time 15 --silent --show-error \
            --output "$work_dir/body.{}" \
            --write-out '%{http_code}\n' \
            --cookie "$work_dir/cookies" \
            --resolve "$domain:443:$frontend_ip" \
            -H 'Content-Type: application/json' \
            -H "X-CSRF-TOKEN: $csrf_token" \
            --data '{"email":"sre-db-failure@example.invalid","password":"invalid"}' \
            "https://$domain/api/v1/auth/login" > "$work_dir/codes"
        traffic_status=$?
        set -e

        printf 'Database failure traffic status counts:\n'
        sort "$work_dir/codes" | uniq -c
        if [ "$traffic_status" -ne 0 ] && [ "$traffic_status" -ne 123 ]; then
            echo "Traffic runner failed with exit code $traffic_status." >&2
            exit "$traffic_status"
        fi
        if ! grep -Eq '^(500|502|503|504)$' "$work_dir/codes"; then
            echo "No HTTP 5xx was observed; inspect the status counts and backend logs." >&2
        fi
        cat <<EOF

The OneSub PostgreSQL server was stopped.
Database connection failures and frontend HTTP 5xx responses were generated.

Ask Azure SRE Agent:
"Investigate the OneSub database unavailable alert in resource group
$resource_group. Correlate PostgreSQL state, backend database exception logs,
and Nginx 5xx access logs. Determine whether a bad deployment changed database
configuration or code. Suggest a pull request with exact file changes and tests,
then restore PostgreSQL with approval."
EOF
    fi
    exit 0
fi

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

if [ "$scenario" = "stop-backend" ] || [ "$scenario" = "stop" ]; then
    cat <<EOF
The OneSub backend service was stopped on the backend VMSS.
The alert rule should fire from syslog within five minutes.

Ask Azure SRE Agent:
"Investigate the OneSub backend service stopped alert in resource group
$resource_group. Diagnose the root cause from VMSS syslog and Azure Monitor,
then restore the service with approval."
EOF
fi
