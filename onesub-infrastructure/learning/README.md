# OneSub learning lifecycle

The learning job separates long-lived shared resources from the transient
application environment. Both Terraform roots have local state files and are
independent of production state. The transient VNet is unpeered from production.

## Persistent shared resources

`shared/` provisions `onesub-learning-shared-rg`, a private artifact storage
account/container, and one learning Key Vault. The Key Vault stores
`dynatrace-platform-token` and `onesub-tls-bundle`. These resources are retained
by `DOWN` and protected by Terraform `prevent_destroy`.

The token is copied from the configured source Key Vault only if it is missing
from the learning Key Vault, so ordinary UP runs do not create new secret
versions. Upload the TLS bundle once; replace it only when the certificate
needs renewal.

Both transient VM identities receive Key Vault Secrets User at the shared
vault scope, so either VM can read both learning secrets. Keep production
secrets out of this learning vault.

On the first UP, Jenkins creates the shared resources and seeds the token, then
checks for `onesub-tls-bundle` before it plans the transient stack. If the
secret is missing, create a private JSON file with `fullchain` and `privateKey`
string fields, then upload it:

```sh
az keyvault secret set \
  --vault-name "$(terraform -chdir=onesub-infrastructure/learning/shared output -raw shared_key_vault_name)" \
  --name onesub-tls-bundle \
  --file /secure/path/onesub-tls-bundle.json \
  --only-show-errors \
  --output none
```

Keep that file outside the repository and remove it securely after upload. Rerun
UP after the bundle is available.

## Transient resources

`transient/` provisions `onesub-learning-transient-rg`, the learning VNet,
VM scale sets, load balancers, PostgreSQL, and a backend Key Vault containing
the current database URL, username, and password. `DOWN` deletes this root,
including the database and all its data. The database URL is refreshed each
time PostgreSQL is recreated.

On UP, the pipeline temporarily adds the transient subnet IDs to shared
resource network allowlists. On DOWN, it removes those subnet rules before
deleting the VNet. VM managed-identity role assignments are part of the
transient state and are removed with it.

## Jenkins setup

Create a separate Pipeline job with **Script Path** set to
`Jenkinsfile.learning`. The pipeline checks out the repository at its root.
Use a persistent Jenkins workspace on the same agent for every build; do not
enable workspace cleanup. The job disables concurrent builds. It needs these
existing Jenkins credentials:

- `onesub-azure-client-id`
- `onesub-azure-client-secret`
- `onesub-azure-tenant-id`
- `onesub-azure-subscription-id`
- `onesub-admin-cidr` — the current Jenkins public IP as `/32`
- `onesub-ssh-public-key`
- `onesub-postgres-admin-password`
- `onesub-azure-artifacts-read-pat`

The service principal must be able to create Azure resources and role
assignments, read the configured source Key Vault, and write secrets to the
persistent learning Key Vault. It also needs access to the Jenkins agent's
allowed IP in the Key Vault and Storage firewalls.

## UP

Run with `ACTION=UP` and the exact backend artifact version published by CI.
Review and approve the shared and transient Terraform plans. The pipeline
reuses the persistent storage account and secrets, creates the transient stack,
publishes fresh database connection secrets, runs Flyway, and deploys the
application.

Because the transient public IP changes after DOWN, update the `learn.onesub.in`
A record to the IP shown by Jenkins on each UP. The TLS bundle remains in the
shared Key Vault and does not need to be reissued or uploaded each run. Renew it
when it approaches expiry, then replace the Key Vault secret.

The VMSS uses the module's existing 08:00 to 23:30 IST schedule. Run UP during
those hours so the application instances stay available through deployment.
The low-cost SKUs are starting points, not a price guarantee. Storage and Key
Vault have ongoing usage charges; PostgreSQL and load balancers still dominate
the transient stack's cost while it is UP. Release artifacts remain in shared
storage after DOWN; remove obsolete release blobs carefully if storage usage
grows, retaining the release referenced by `current.json`.

## DOWN

Run with `ACTION=DOWN`. Jenkins removes the transient subnet allowlists, shows a
destroy plan, and requires explicit approval. It permanently deletes the
transient resources, including PostgreSQL and its data, while retaining the
shared storage account, artifacts, learning Key Vault, Dynatrace token, and TLS
bundle. After a successful destroy, Jenkins also removes Terraform's transient
state backup so it does not retain the previous database credentials. Remove
the `learn.onesub.in` A record after destroy completes.

Keep both state files in the persistent Jenkins workspace and out of source
control. The state files are required to update/destroy their respective
resources; `.gitignore` excludes state, plans, and Terraform working files.
