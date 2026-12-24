# OneSub three-tier infrastructure

This directory contains Terraform and runtime scripts for the frontend VMSS,
backend VMSS, PostgreSQL Flexible Server, and shared Azure networking. The
backend runs as a Java 21 service; the frontend uses Nginx. Docker is not part
of the production deployment.

See [the deployment guide](../docs/three-tier-deployment.md) for Jenkins
credentials, the Azure Artifacts release flow, manual GoDaddy DNS/TLS steps,
and deployment operations.

Terraform state is currently local to the persistent Jenkins workspace. Keep
using the existing deployment job and workspace; do not enable workspace
cleanup or run the same state from another agent.

The legacy single-VM resources are being removed from Terraform configuration.
The first plan will propose deleting the tracked POC VM, its NIC and NSG
association, public IP, NSG, POC subnet, and shutdown schedule, along with its
Terraform-only DNS suffix. The shared resource group and virtual network
remain because the three-tier module uses them. Review this plan carefully
before approving it. No Azure resources are changed by editing this
repository.

The local `docker-compose.yml` at the repository root is retained only for
running PostgreSQL during development; production services do not use Docker.

The existing resource group and VNet keep their `onesub-poc-*` names so
Terraform can preserve and reuse the shared Azure foundation. Renaming those
resources is intentionally outside this cleanup.

## VMSS syslog and SRE demo

The three-tier module creates a Log Analytics workspace, an Azure Monitor
Data Collection Rule (DCR), and Azure Monitor Agent extensions for both VMSS
resources. The DCR collects Linux syslog from both the frontend and backend
instances. The cloud-init templates enable `rsyslog` and forward journald
messages to syslog so systemd service failures are visible in Log Analytics.

The module also creates a scheduled log alert named
`onesub-poc-backend-stopped`. It fires when syslog contains both
`onesub-backend.service` and `Stopped` within five minutes. The alert action
group is intentionally empty; connect Azure SRE Agent to the alert in the Azure
portal or configure the SRE Agent's alert integration separately.

The module also creates `onesub-poc-database-unavailable`. It correlates
backend database exception logs with Nginx HTTP 500, 502, 503, or 504 access
records forwarded to syslog within five minutes. The alert is designed for database-outage and
bad-deployment investigations, not ordinary application errors.

Run the controlled scenario through the `one sub-on-demand` Jenkins job:

1. Set `ACTION=SCENARIO`.
2. Set `SCENARIO_ACTION=STOP_BACKEND`.
3. Wait for the alert to appear in Log Analytics and Azure Monitor.
4. Ask Azure SRE Agent to investigate the alert and remediate the backend
   service with approval.
5. Set `ACTION=SCENARIO` and `SCENARIO_ACTION=RESTORE_BACKEND` to restore the
   service if SRE Agent did not do so.

For the database outage scenario:

1. Set `ACTION=SCENARIO`.
2. Set `SCENARIO_ACTION=STOP_DB`.
3. Wait for the database-unavailable alert and inspect PostgreSQL state,
   backend database exception logs, and Nginx 5xx access records.
4. Ask Azure SRE Agent to inspect recent GitHub PRs and suggest a pull request
   when a bad deployment changed database configuration or code.
5. Set `SCENARIO_ACTION=RESTORE_DB` to restore PostgreSQL.

The alert correlates evidence; it does not automatically claim a bad
deployment or create a PR. Azure SRE Agent should compare the deployment
timeline and GitHub history before suggesting a PR, and remediation should
require approval.

## Payment endpoint code-failure demo

This branch adds an opt-in payment failure in `PaymentService`. It is off by
default and is scoped to the payment endpoints; it does not alter data and
does not change database or frontend availability. The alert
`onesub-poc-payment-endpoint-5xx` matches 5xx from payment paths. The service
logs `ONESUB_PAYMENT_DEMO_FAILURE` with a stack trace for SRE investigation.

1. Deploy a backend artifact built from `feature/poc-sre-payment-demo`.
2. Run `ACTION=UP` with that artifact version and approve the Terraform plan
   to create the payment alert.
3. Run `ACTION=SCENARIO`, `SCENARIO_ACTION=PAYMENT_FAILURE`.
4. Sign in to `https://onesub.in`, open **Payments**, and select a subscription
   that belongs to your account. The page calls
   `GET /api/v1/subscriptions/{id}/payments`. Repeat once if needed.
5. In Azure SRE Agent, use the prompt below. Configure a response plan for
   severity `Sev2` and title `onesub-poc-payment-endpoint-5xx`.
6. Run `ACTION=SCENARIO`, `SCENARIO_ACTION=RESTORE_PAYMENT` after the demo.

Suggested prompt:

> Investigate `onesub-poc-payment-endpoint-5xx` in `onesub-poc-rg`. Correlate
> nginx HTTP 5xx, backend syslog and the deployed artifact/revision. Scan
> `amol1501/Onesub` on `feature/poc-sre-payment-demo`, starting at
> `PaymentService.java` and `PaymentController.java`. Identify the exact source
> and propose a minimal code remediation with a regression test. Create a
> draft PR against `feature/poc-sre-payment-demo` for my review; do not merge
> or deploy it. Show the evidence and PR link.

The SRE Agent needs GitHub access with permission to create a PR and a
connected Log Analytics workspace. The fault flag can be disabled without
changing code; the PR should fix the cause and add a test rather than merely
turning off the flag.

The scenario script can also be run directly on the Jenkins agent:

```sh
ONESUB_RESOURCE_GROUP=onesub-poc-rg \
ONESUB_BACKEND_VMSS=onesub-poc-backend-vmss \
bash onesub-infrastructure/scripts/sre-backend-service-scenario.sh stop-backend
```

Use `stop-backend` or `restore-backend` for the backend service scenario.
Use `stop-db` or `restore-db` for the database outage scenario.

For the SRE Agent demo, use this prompt:

> Investigate the OneSub backend stopped alert in `onesub-poc-rg`. Correlate
> the VMSS syslog, Azure Monitor alert, backend service state, and frontend
> endpoint. Identify the root cause and, after approval, start the
> `onesub-backend.service` on the backend VMSS. Verify
> `https://onesub.in/api/v1/auth/csrf` returns HTTP 200.
