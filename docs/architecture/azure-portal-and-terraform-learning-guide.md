# Learn OneSub: Azure Portal to Terraform

This guide explains how the current OneSub Azure environment could be assembled
manually in the Azure portal, how Terraform describes the same resources, and
how Jenkins deploys application releases end to end.

> **Use a disposable sandbox for portal practice.** The active deployment has
> existing Azure resources and Terraform state in a persistent Jenkins
> workspace. Do not manually recreate or modify those resources, run Terraform
> locally against the production subscription, or approve a plan without
> reviewing every change.

## 1. The system in one minute

OneSub has three application tiers:

1. **Frontend:** React files served by Nginx on a Linux VM scale set (VMSS).
   Nginx terminates public HTTPS and proxies API requests into the virtual
   network.
2. **Backend:** a Java 21 Spring Boot JAR on a separate Linux VMSS. The API is
   reached through a private load balancer.
3. **Data:** Azure Database for PostgreSQL Flexible Server stores accounts,
   subscriptions, and related application records.

Supporting services:

- **Azure Blob Storage** holds versioned deployment artifacts (frontend archive,
  backend JAR, and a release manifest). It is not the application database.
- **Azure Key Vault** stores the frontend TLS bundle and backend database
  settings.
- **Azure Artifacts** is the Maven package feed used by CI/CD. Jenkins retrieves
  a backend package from the feed, then publishes the deployable JAR and
  frontend archive to Blob Storage for the VMSS instances.
- **Jenkins** builds, tests, plans and applies infrastructure, deploys releases,
  and runs a smoke test.

The [two-page draw.io diagram](./onesub-azure-security-architecture.drawio)
shows both the user journey and the deployment/security model.

## 2. Follow one user request through the system

1. A user opens the OneSub site. Public DNS points to the static public IP on
   the public Standard Load Balancer.
2. The load balancer forwards HTTP/HTTPS to the frontend VMSS. Nginx serves the
   React app and terminates HTTPS using the TLS bundle read from Key Vault.
3. The browser sends `/api/*` requests through Nginx to the internal load
   balancer at `10.40.3.4:8080`.
4. The internal load balancer forwards the request to the Spring Boot backend.
   Spring Security checks the authenticated session and CSRF token for writes.
5. The backend reads or writes OneSub data in PostgreSQL over TLS.

The frontend-to-backend hop currently uses HTTP on TCP 8080 inside the VNet.
That is private network traffic, but it is not TLS-encrypted; the diagram flags
this for security review.

## 3. How you would assemble the infrastructure manually

The following is the **portal equivalent** of the Terraform resources. The
portal labels can change over time, but the resource names and settings are the
important concepts. For a learning exercise, use a separate subscription or a
new, disposable resource group and review pricing before creating anything.

### Step 1: Create the foundation

In the portal, create a **Resource Group** in Central India, then create a
**Virtual Network** with address space `10.40.0.0/16`.

Add these subnets:

| Subnet | Address range | Service endpoints |
| --- | --- | --- |
| Frontend | `10.40.2.0/24` | `Microsoft.Storage`, `Microsoft.KeyVault` |
| Backend | `10.40.3.0/24` | `Microsoft.Storage`, `Microsoft.KeyVault` |

Service endpoints let the selected subnets reach Storage and Key Vault while
those services still use their public service endpoints. They are **not**
Private Link/private endpoints.

### Step 2: Add Network Security Groups (NSGs)

Create one NSG for each subnet and associate it with the subnet:

- **Frontend NSG:** explicit inbound allows for TCP 80 and 443 from Internet,
  plus the load-balancer health probe on 443.
- **Backend NSG:** explicit inbound allow for TCP 8080 from
  `10.40.2.0/24`, plus the load-balancer health probe on 8080.

Important learning point: Azure NSGs include a default `AllowVnetInBound` rule.
The explicit frontend-subnet rule does **not** by itself make the backend
subnet exclusive to the frontend subnet. Add and verify explicit deny rules if
strict segmentation is required.

### Step 3: Create load balancers and public IP

Create a **Standard static Public IP** and a **Standard public Load Balancer**:

- Attach the Public IP to its public frontend configuration.
- Create a frontend backend pool for the frontend VMSS.
- Add TCP health probing on 443.
- Add inbound TCP rules: 80 → 80 and 443 → 443.
- Add the shared outbound rule used by both VMSS egress pools.

Create a second **Standard internal Load Balancer** with frontend IP
`10.40.3.4` in the backend subnet:

- Create its backend pool for the backend VMSS.
- Add a TCP 8080 probe and an API rule on TCP 8080.

The VMSS instances have no individual public IPs. The public load balancer is
the public frontend and also supplies the shared outbound IP used by the
backend's PostgreSQL firewall rule.

### Step 4: Create Storage and its private container

Create a Standard LRS Storage Account. Configure HTTPS-only access, minimum
TLS 1.2, and disable anonymous/nested public Blob access. Create a private Blob
container for releases.

In the Storage networking settings, the current Terraform design has public
network access enabled but sets the network default action to **Deny**. It
allows the Jenkins admin `/32`, the two VNet subnets through service endpoints,
and the Azure trusted-services bypass. This is firewall-restricted public
access, not a private endpoint.

### Step 5: Create Key Vaults and configure access

The design uses two RBAC-enabled Key Vaults:

- **Frontend vault:** TLS bundle used by Nginx.
- **Backend vault:** database URL, username, and password used by Spring Boot.

The current configuration enables soft delete for seven days, leaves purge
protection disabled, and uses network default **Deny** with an admin `/32`,
the corresponding subnet service endpoint, and the Azure trusted-services
bypass. Public network access remains enabled.

Create scoped data-plane role assignments:

- Jenkins identity → **Storage Blob Data Contributor**.
- Frontend and backend VMSS identities → **Storage Blob Data Reader**.
- Backend VMSS identity → **Key Vault Secrets User** on the backend vault.
- Jenkins identity → **Key Vault Secrets Officer** for secret publication.
- The frontend VMSS currently has **Key Vault Secrets Officer** on the frontend
  vault; this is broader than a read-only runtime role and is called out in the
  diagram as a hardening opportunity.

The Terraform service principal also needs resource-management permission and
**User Access Administrator** (or **Owner**) at resource-group scope to create
managed-identity role assignments.

### Step 6: Create PostgreSQL Flexible Server

Create a PostgreSQL Flexible Server using the current configuration as a
reference: PostgreSQL 16, the configured General Purpose SKU, zone 2, 32 GiB
storage, and seven-day backups. Create the `onesub` database.

The current design uses the server's **public endpoint** and firewall rules:

- Allow the Jenkins admin `/32` for Flyway migrations.
- Allow the public load-balancer egress IP for backend connections.
- The application connects with PostgreSQL TLS (`sslmode=require`).

Geo-redundant backup and database high availability are not enabled in the
current Terraform configuration.

### Step 7: Create the two VM scale sets

Create Linux VM scale sets with Ubuntu 24.04, SSH public-key authentication,
system-assigned managed identity, and no direct public IPs:

- **Frontend VMSS:** Nginx and the React build, attached to the frontend subnet
  and public load-balancer frontend pool.
- **Backend VMSS:** Java 21 and the Spring Boot service, attached to the backend
  subnet and private load-balancer pool.
- Attach both VMSS NICs to the shared outbound pool as configured.
- Provide cloud-init/custom data to install packages, configure services, and
  install the artifact-refresh service.

The autoscale settings target one instance from 08:00 to 23:30 India Standard
Time and zero instances outside that window. Deployments must account for the
VMSS being scaled to zero overnight.

### Step 8: Configure DNS, certificate, and application release

The frontend public IP is created by Azure; the apex DNS record and certificate
are manual:

1. In GoDaddy DNS, point the apex `A` record to the Terraform public-IP output.
2. Use an ACME DNS-01 challenge and publish the requested TXT record.
3. Validate and upload the certificate bundle as the `onesub-tls-bundle` secret
   in the frontend Key Vault.
4. Publish versioned app artifacts to Blob Storage and trigger the VMSS refresh
   service.

See the [deployment operations guide](../three-tier-deployment.md) for the
exact manual TLS procedure.

## 4. How Terraform automates those portal actions

Think of Terraform as a **declarative resource recipe**:

- A `resource` block says what Azure object should exist and its settings.
- A `variable` supplies a value such as region, CIDR, VM size, or password.
- References such as `azurerm_subnet.frontend.id` connect resources and create
  dependency ordering automatically.
- Terraform state records which Azure resource ID belongs to each Terraform
  address. A `plan` compares the configuration, state, and Azure observations.
- `apply` executes the reviewed plan through Azure Resource Manager.

For example, the portal sequence “create VNet, create subnet, associate NSG”
is expressed as Terraform resources and references. When the subnet ID is
referenced by the VMSS and the NSG association, Terraform knows those objects
must exist first. On later runs, it normally changes only what differs from
the declared configuration.

### Terraform file map

| File | What to study |
| --- | --- |
| [`main.tf`](../../onesub-infrastructure/main.tf) | Resource Group and VNet foundation. |
| [`three-tier.tf`](../../onesub-infrastructure/three-tier.tf) | Connects root inputs to the three-tier module. |
| [`variables.tf`](../../onesub-infrastructure/variables.tf) | Inputs, defaults, validation, and sensitive DB password declaration. |
| [`versions.tf`](../../onesub-infrastructure/versions.tf) | Terraform and AzureRM provider version constraints. |
| [`modules/three-tier/main.tf`](../../onesub-infrastructure/modules/three-tier/main.tf) | Subnets, endpoints, NSGs, load balancers, storage, vaults, PostgreSQL, VMSS, RBAC, and autoscaling. |
| [`modules/three-tier/outputs.tf`](../../onesub-infrastructure/modules/three-tier/outputs.tf) | Values Jenkins reads after apply, such as IPs, names, and database FQDN. |
| [`frontend-cloud-init.yaml.tftpl`](../../onesub-infrastructure/frontend-cloud-init.yaml.tftpl) / [`backend-cloud-init.yaml.tftpl`](../../onesub-infrastructure/backend-cloud-init.yaml.tftpl) | First-boot package and service setup on each VMSS. |
| [`refresh-node.py`](../../onesub-infrastructure/scripts/refresh-node.py) | VMSS managed-identity downloads from Blob/Key Vault and installs the release. |
| [`Jenkinsfile.ci`](../../Jenkinsfile.ci) | Backend tests and Maven package publication. |
| [`Jenkinsfile`](../../Jenkinsfile) | CD stages, Terraform, secrets, Flyway, manual TLS gate, release deployment, and smoke test. |

Terraform manages the Resource Group and VNet in configuration, but this
deployment reuses the established foundation tracked by the existing Jenkins
state. The deployment guide explains the legacy POC transition.

## 5. End-to-end Jenkins automation

### CI job

1. Check out the selected source revision.
2. Run the Maven build and tests.
3. Publish `com.onesub:onesub-backend` to Azure Artifacts with a version based
   on the Jenkins build number.

### CD job

1. The operator enters the exact CI artifact version.
2. Jenkins downloads that Maven package using its read credential.
3. Jenkins runs frontend tests and creates the production frontend build.
4. Jenkins runs Terraform formatting, initialization, and validation.
5. Jenkins authenticates to Azure using its service-principal credentials and
   supplies the subscription ID, admin `/32`, SSH public key, and database
   password as pipeline variables.
6. `terraform plan` creates a saved plan. A person reviews it and approves
   before `terraform apply` changes Azure.
7. Jenkins reads Terraform outputs, publishes backend connection settings into
   the backend Key Vault, and runs Flyway migrations against PostgreSQL.
8. The pipeline pauses for the manual DNS/TLS task and validates the uploaded
   certificate bundle.
9. Jenkins uploads the frontend archive, selected backend JAR, and
   `current.json` to the private Blob container.
10. Jenkins invokes the refresh service on the frontend and backend VMSS
    instances, then checks the HTTPS CSRF endpoint as a smoke test.

### What happens during `terraform plan` and `apply`

- `terraform init` installs the pinned providers.
- `terraform validate` checks the Terraform configuration and types.
- `terraform plan -out=tfplan` calculates resource changes without applying
  them.
- Jenkins pauses for human approval.
- `terraform apply tfplan` executes that exact saved plan.
- Terraform outputs provide names and addresses for later deployment steps.

The saved plan is deleted at the end of the job. The current Terraform state
is **local to the persistent Jenkins workspace**, not a remote Azure Storage
backend. Only the existing Jenkins deployment job/workspace should operate on
that state. Terraform state also contains sensitive values such as the
PostgreSQL administrator password; restrict access accordingly.

## 6. Safe way to learn hands-on

1. Read the [architecture diagram](./onesub-azure-security-architecture.drawio)
   and trace one request from the browser to PostgreSQL.
2. Read the Terraform file map above in that order. For every resource, identify
   its subnet, inbound/outbound path, identity, and dependency.
3. Run the backend and frontend tests locally; this does not create Azure
   resources.
4. In a **separate sandbox**, manually create only a small subset of resources
   in the portal and note each property you selected.
5. Compare the portal settings with the corresponding Terraform blocks.
6. Run Terraform `fmt`, `init`, and `validate` in a safe copy. Treat any
   `plan` as a proposed change, not a harmless preview: it needs the correct
   backend/state and credentials.
7. Do not run `terraform apply` in the active environment as a learning
   experiment. Review cost, destructive actions, identity scope, network
   access, and state handling first.

If a resource was created manually and should later be managed by Terraform,
it must be deliberately imported into the **correct** state and its
configuration must match the live resource. Do not simply run `apply` and hope
Terraform adopts it.

## 7. Current-state security checkpoints

This is a working three-tier deployment, not a declaration that all
enterprise controls are implemented. The current configuration has these
important trade-offs:

- PostgreSQL, Blob Storage, and Key Vault have public network access enabled
  with firewall rules; service endpoints are not private endpoints.
- The public load balancer exposes the frontend directly; no WAF or Azure
  Firewall is configured in this Terraform.
- The default NSG `AllowVnetInBound` rule limits how much isolation the
  explicit backend rule provides.
- The frontend-to-backend hop uses HTTP on the private VNet.
- Terraform state is local to Jenkins and includes sensitive DB settings.
- Key Vault purge protection, PostgreSQL HA, and centralized diagnostics are
  not enabled by this configuration.
- Scaling VMSS instances to zero saves compute costs, but PostgreSQL, Storage,
  Key Vault, load balancers, and the public IP remain allocated and may still
  incur charges.

For the detailed operational setup, see the
[three-tier deployment guide](../three-tier-deployment.md).
