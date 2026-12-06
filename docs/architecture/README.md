# OneSub Azure architecture

This document includes two diagrams:

1. **Current deployment** — reflects the Terraform and Jenkins configuration in
   this repository.
2. **Enterprise target** — a recommended future design, not a description of
   resources currently deployed.

The current and proposed architecture diagrams below use Mermaid for GitHub
preview. For the editable draw.io diagram with official Azure product logos, see
[Azure icons and diagram assets](#azure-icons-and-diagram-assets).

The editable draw.io file has two pages: **User Journey** explains the app
experience, and **Deployment Model & Security** shows the Azure network,
resources, and security findings. Open
[onesub-azure-security-architecture.drawio](./onesub-azure-security-architecture.drawio)
in [draw.io](https://app.diagrams.net/) and switch pages using the tabs at the
bottom. The deployment page reflects this repository's Terraform
configuration; security findings are called out separately from controls
currently implemented.

For a step-by-step explanation of the Azure portal resource order, Terraform
mapping, and Jenkins release flow, see the
[Azure Portal to Terraform learning guide](./azure-portal-and-terraform-learning-guide.md).

## Current deployment

```mermaid
flowchart LR
  users[Users / browsers]
  dns[GoDaddy DNS]
  jenkins[Jenkins CI/CD]
  feed[Azure Artifacts Maven feed]
  operator[Operator + ACME client]

  subgraph azure[Azure subscription]
    arm[Azure Resource Manager]
    publiclb[Standard public Load Balancer]
    subgraph network[Existing virtual network]
      subgraph front[Frontend subnet + NSG]
        frontend[Frontend VM scale set<br/>Nginx + React]
      end
      subgraph back[Backend subnet + NSG]
        internallb[Standard internal Load Balancer]
        backend[Backend VM scale set<br/>Java 21 + Spring Boot + systemd]
      end
    end

    storage[Storage account<br/>private artifact container<br/>firewall allowlist]
    edgekv[Key Vault<br/>frontend TLS bundle]
    appkv[Key Vault<br/>backend secrets]
    postgres[PostgreSQL Flexible Server<br/>public endpoint + firewall rules]
  end

  users -->|HTTPS| dns
  dns -->|A record| publiclb
  publiclb -->|HTTPS 443| frontend
  frontend -->|API 8080 over VNet| internallb
  internallb --> backend
  backend -->|PostgreSQL TLS| postgres

  jenkins -->|CI package| feed
  feed -->|CD downloads version| jenkins
  jenkins -->|Terraform plan / approved apply| arm
  jenkins -->|Publishes frontend and backend artifacts| storage
  jenkins -->|Flyway via Jenkins IP allowlist| postgres
  frontend -->|Managed identity: read release| storage
  backend -->|Managed identity: read release| storage
  frontend -->|Managed identity: read TLS secret| edgekv
  backend -->|Managed identity: read DB secrets| appkv
  operator -.->|Manual DNS-01 challenge| dns
  operator -.->|Manual TLS bundle upload| edgekv
```

### Current-state notes

- The public Standard Load Balancer exposes frontend HTTP/HTTPS. Nginx serves
  the frontend and terminates HTTPS.
- A separate internal Standard Load Balancer exposes the backend API to the
  frontend subnet.
- PostgreSQL, Blob Storage, and Key Vault have public network access enabled
  with firewall/network allowlists. They are **not** using private endpoints in
  the current configuration.
- Jenkins runs outside the application virtual network. Its deployment
  pipeline plans and applies Terraform, publishes secrets and artifacts, waits
  for manual DNS/TLS work, deploys to the VM scale sets, and runs an HTTPS
  smoke test.
- VM scale sets are scheduled to scale to zero overnight. PostgreSQL and
  supporting resources remain allocated.
- This is a working three-tier deployment, not a claim that the current
  environment meets every enterprise availability or security requirement.

## Enterprise target (proposed, not deployed)

This reference design illustrates a possible hardening path. Validate service
availability, network design, cost, and application requirements before
implementing it.

```mermaid
flowchart LR
  users[Users]
  dns[Azure DNS or approved DNS provider]

  subgraph azure[Azure region / landing zone]
    arm[Azure Resource Manager]
    subgraph vnet[Virtual network with segmented subnets]
      subgraph ingress[Application Gateway subnet]
        appgw[Application Gateway WAF v2<br/>TLS + OWASP policy]
      end
      subgraph management[AzureBastionSubnet]
        bastion[Azure Bastion<br/>privileged administration]
      end
      subgraph build[Private build / management subnet]
        ciagent[Private deployment runner<br/>managed identity]
      end
      subgraph frontend[Private frontend subnet]
        frontvmss[Frontend VM scale set<br/>zone-spread instances]
      end
      subgraph backend[Private backend subnet]
        ilb[Internal Load Balancer]
        backvmss[Backend VM scale set<br/>zone-spread instances]
      end
      subgraph privateendpoints[Private endpoint subnet]
        blobpe[Blob Storage private endpoint]
        kvpe[Key Vault private endpoint]
        statepe[Terraform state private endpoint]
      end
      firewall[NSGs + controlled egress]
    end

    subgraph data[Private data services]
      postgres[PostgreSQL Flexible Server<br/>private networking + HA]
      storage[Private Blob Storage]
      keyvault[Key Vault]
      state[Terraform state storage<br/>versioning + restricted access]
      privatedns[Private DNS zones]
    end

    monitor[Azure Monitor + Log Analytics<br/>alerts and diagnostics]
  end

  jenkins[Jenkins CI/CD<br/>least-privilege identity]
  artifacts[Azure Artifacts]

  users --> dns -->|HTTPS| appgw
  appgw --> frontvmss
  frontvmss --> ilb --> backvmss
  backvmss -->|Private network| postgres
  jenkins -->|Approved pipeline| ciagent
  frontvmss --> blobpe --> storage
  backvmss --> blobpe
  frontvmss --> kvpe --> keyvault
  backvmss --> kvpe
  ciagent --> blobpe
  ciagent --> statepe --> state
  ciagent -->|Terraform plan / approved apply| arm
  ciagent -->|Flyway migrations| postgres
  blobpe -.-> privatedns
  kvpe -.-> privatedns
  statepe -.-> privatedns
  postgres -.-> privatedns
  firewall -.-> frontvmss
  firewall -.-> backvmss
  bastion -.-> frontend
  bastion -.-> backend

  ciagent --> artifacts
  frontvmss -.-> monitor
  backvmss -.-> monitor
  postgres -.-> monitor
  appgw -.-> monitor
```

### Suggested enterprise hardening sequence

Treat these as design considerations, not implemented features:

1. **Private service access:** evaluate private networking and private DNS for
   PostgreSQL, Storage, and Key Vault; remove public access only after
   validating all deployment and runtime paths.
2. **Ingress protection:** put a Web Application Firewall in front of the
   application and define TLS, health-probe, and network policies.
3. **Availability and recovery:** deploy application instances across
   availability zones, review database HA and backup/restore objectives, and
   test recovery procedures.
4. **Operations:** centralize metrics, logs, diagnostics, alerting, and
   security events; define service-level indicators and runbooks.
5. **Identity and state:** use least-privilege role assignments and move
   Terraform state from the Jenkins workspace to a protected remote backend
   with access controls, versioning, and recovery.
6. **Security validation:** review threat model, secrets rotation, vulnerability
   management, patching, and disaster-recovery requirements before describing
   the service as enterprise-ready.

## Azure icons and diagram assets

- [Microsoft Azure Architecture Center: Azure icons](https://learn.microsoft.com/en-us/azure/architecture/icons/)
  — official SVG icon pack download and usage guidance.
- [Download Azure Public Service Icons (SVG)](https://arch-center.azureedge.net/icons/Azure_Public_Service_Icons_V25.zip)
  — Microsoft-hosted icon archive linked from the Architecture Center.
- [Mermaid Live Editor](https://mermaid.live/) — paste a diagram above and
  export it as PNG or SVG. Mermaid diagrams use text shapes rather than the
  official Azure product logos.
- For a branded diagram, download the official SVGs and place them in a
  diagramming tool such as diagrams.net or Visio, then use the current-state
  or target diagram here as the layout and connection reference.

Follow Microsoft's icon terms: use icons to represent the corresponding
products, keep product names near the icons, and do not crop, rotate, distort,
or otherwise change the icon artwork. The target diagram is illustrative; it
does not imply that OneSub currently has those services or controls deployed.

## Project updates

Stay tuned for more project updates and details. Building OneSub has been fun!
