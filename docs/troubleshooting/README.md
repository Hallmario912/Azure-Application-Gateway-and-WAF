# Project 22 Troubleshooting and Build Journey

This document tracks the decisions, work completed, checks attempted, and remaining steps for the Terraform portfolio project. It is separate from the [project README](../../README.md) and [FinOps report](../finops-report.md).

**Current stage: Deployment is complete. SQL remains Business Critical Gen5 at 4 vCores; zone redundancy is disabled on the elastic pool and both databases to satisfy Azure's matching requirement. The `Microsoft.Compute/EncryptionAtHost` feature is registered, and VM host encryption remains enabled. The Application Gateway, both VM scale sets, SQL databases, and diagnostic settings are provisioned. The final Terraform plan reports no changes. No resources were destroyed. The accepted Key Vault public-endpoint and missing-private-endpoint lab exceptions remain. See section 8 for the deployment history and verification.**

## 1. Project goal and approved direction

- Build the supplied Orders/Inventory architecture in Terraform in the existing `Project 22 App Gateway & WAF` folder.
- The original design used East US. The approved region is now West US 3.
- Put public HTTPS traffic through Application Gateway WAF v2, then route Orders and Inventory paths to separate private Linux VM scale sets.
- Use two VM instances in each scale set, for four instances total. Each configured VM is now `Standard_D2as_v7` (2 vCPUs), so the deployment needs **8 vCPUs** across the regional and VM-family quotas.
- Use an Azure SQL Business Critical Gen5 elastic pool with 4 vCores, two databases, zone redundancy, and private endpoint connectivity.
- Create a Standard Key Vault and self-signed PFX TLS certificate for the lab. The Application Gateway uses a user-assigned managed identity with only the `Key Vault Secrets User` role.
- Keep Key Vault RBAC enabled; its public endpoint is default-deny and allows only the current Terraform runner `/32` plus the Application Gateway subnet, with the trusted-services bypass required for gateway retrieval. No private endpoint is included. Both endpoint choices are proposed lab exceptions for review. The certificate is self-signed and not browser-trusted by default.
- Keep the SQL alert recipient in local, Git-ignored `infra/terraform.tfvars`, passed through a Terraform variable.
- Do not deploy until the user explicitly approves it.

The VM images are Nginx placeholders, not completed Orders/Inventory applications. They do not connect to SQL until application code, identity mapping, and database permissions are added.

## 2. Terraform and security work completed

- Terraform is organized into modules for networking, gateway/WAF, compute, database, and monitoring.
- Backend VMs are private and use SSH public-key authentication. The gateway WAF and SQL network exposure are configured in Terraform.
- SQL security alerts and auditing use 30-day retention. The alert recipient is supplied through a variable rather than hardcoded in tracked files.
- The private-endpoint subnet has its own NSG, and the approved infrastructure plan inventory was updated to include it and the SQL alert/auditing policies.
- `infra/terraform.tfvars` is Git-ignored and not tracked. Never commit it or share its contents.
- The new certificate is generated in Key Vault by Terraform; certificate contents and private-key material are not inputs to `terraform.tfvars`.
- The subscription and tenant IDs were retrieved from the authenticated Azure CLI and written to the ignored local `infra/terraform.tfvars`.
- Three local public key files were found: `az104-project13.pub`, `az104-project14.pub`, and `id_rsa.pub`. The user selected `id_rsa.pub`; only the public key was read and stored in ignored tfvars.
- The user confirmed the proposed signed-in Entra user as SQL administrator. Its object ID and display name are stored only in ignored tfvars.
- The Terraform deployment identity is discovered from the active provider credentials and receives `Key Vault Certificates Officer` scoped only to the project vault. The gateway identity retains its separate `Key Vault Secrets User` assignment.
- The current public IPv4 `/32` firewall input is stored only in ignored local tfvars. Update it if the Terraform runner's public IP changes before certificate operations.

## 3. Documentation and screenshots

- The main README contains the project banner, architecture diagram, architecture summary, and a link to the separate FinOps report.
- Screenshots are kept in `screenshots/`.
- The FinOps report is separate from the main README. It contains temporary-runtime and teardown cost considerations; the main README presents the work as a portfolio project.

## 4. Local validation results

The current local Terraform checks are:

- `terraform fmt -check -recursive` — passed.
- `terraform validate` — passed.
- Checkov — **101 passed, 1 failed, 4 skipped, 0 parsing errors**. The only remaining failure is `CKV2_AZURE_32` (Key Vault private endpoint not configured). The public endpoint remains enabled as a proposed lab exception, but its firewall is default-deny and limited to the runner `/32` and Application Gateway subnet. The private endpoint is also a proposed exception, not a suppressed finding.

The four skips are two optional SQL Ledger checks for placeholder databases, a Checkov rule that only evaluates OWASP CRS while the design uses Microsoft Default Rule Set 2.1, and a 90-day SQL auditing-retention check because the approved design uses 30 days. The SQL alert-recipient check passed without suppressing it.

## 5. Azure sign-in and subscription preflight

The regional and VM-family search notes below are historical evidence. The current approved target is West US 3 with `Standard_D2as_v7` and a 4-vCore zone-redundant Business Critical pool.

The requested checks are read-only. They are intended to verify:

- East US VM SKU availability and supported availability zones for `Standard_D2as_v5`.
- Regional vCPU quota and the matching D/As v5 family quota, with at least 8 vCPUs available.
- SQL Business Critical Gen5 2-vCore elastic-pool availability and zone-redundancy support in East US.
- Registration status for the resource providers used by the Terraform configuration.

The Azure CLI previously returned:

```text
AADSTS530035: Access has been blocked by security defaults.
Interactive authentication is needed.
```

The original authentication issue was resolved by signing in interactively with the Azure Resource Manager scope. PowerShell confirms a default subscription is selected and enabled, and subsequent Azure Resource Manager queries completed without the original authentication error.

The VM SKU check was reported as successful: `Standard_D2as_v5` is unrestricted in East US and supports zones 1, 2, and 3.

### Preflight results

- **VM size and zones:** `Standard_D2as_v5` is unrestricted in East US and supports zones 1, 2, and 3. This was confirmed by the user from Azure CLI.
- **Regional vCPU quota:** `az vm list-usage` reported 10 total regional vCPUs available (limit 10, usage 0). The design needs 8, so the regional quota is sufficient at the time checked.
- **Dasv5 family quota:** `az vm list-usage` reported 0 available family vCPUs (limit 0, usage 0). The original VM size is therefore blocked in East US, but this is not a reason to keep checking that family: the alternative-region scan found other families with at least 8 available vCPUs. No quota increase was requested.
- **Azure SQL:** The East US Business Critical query reports “Provisioning is restricted in this region.” A later exact 2-vCore capability filter returned no matching Business Critical configuration in East US 2. Do not treat the Business Critical 2-vCore pool as deployable based on the tier merely being visible.
- **Application Gateway:** The Microsoft.Network provider lists East US among `applicationGateways` locations, and Microsoft documentation lists Application Gateway v2 as supporting zone-redundant deployments. The subscription SKU endpoint returned no explicit WAF_v2 row, so SKU-specific subscription availability was not independently confirmed by that endpoint.
- **Provider registration:** Microsoft.Compute, Microsoft.Network, Microsoft.Sql, Microsoft.OperationalInsights, Microsoft.ManagedIdentity, Microsoft.Authorization, Microsoft.Insights, and Microsoft.KeyVault are `Registered`. Terraform has `resource_provider_registrations = "none"` so it will not register providers automatically. Microsoft.KeyVault was registered explicitly for this task.

### Alternative-region SQL findings

These are read-only Azure SQL capability results for the active subscription:

- **Business Critical:** No matching `BC_Gen5` 2-vCore elastic-pool configuration was returned in the nine SQL-supported US regions checked: East US, East US 2, Central US, North Central US, South Central US, West Central US, West US, West US 2, and West US 3. East US, East US 2, North Central US, West US, and West US 2 explicitly reported that provisioning is restricted. The other checked regions did not return the required 2-vCore configuration. West US 4 could not be checked because the SQL capabilities API does not support that location.
- **General Purpose:** A 2-vCore `GP_Gen5` capability with no restriction reason was returned in Central US, South Central US, West Central US, and West US 3. Zone redundancy was `true` in Central US, South Central US, and West US 3, and `false` in West Central US. East US 2 explicitly reported that General Purpose provisioning is restricted.
- **Business Critical at 4 vCores:** `BC_Gen5` was returned with no restriction reason and `zoneRedundant=true` in Central US, South Central US, and West US 3. Each tier status was `Available`; East US, East US 2, North Central US, West US, and West US 2 continued to report provisioning restrictions. West Central US returned Business Critical at 4 vCores but without zone redundancy.
- **General Purpose fallback:** A 2-vCore `GP_Gen5` capability with no restriction reason was returned in Central US, South Central US, West Central US, and West US 3. Zone redundancy was `true` in Central US, South Central US, and West US 3, and `false` in West Central US. East US 2 explicitly reported that General Purpose provisioning is restricted. It is not needed for the 4-vCore Business Critical candidates above.
- The capability API confirms subscription eligibility, not deployment-time capacity. No SQL tier, region, or Terraform configuration was changed.

### Alternative VM family and cost scan

The VM quota scan was broadened to all family records in the three regions with zone-redundant 4-vCore Business Critical SQL:

- Regional cores available were 10 in Central US, South Central US, and West US 3.
- `az vm list-usage` returned 109 family quotas with at least 8 vCPUs in Central US, 109 in South Central US, and 113 in West US 3.
- Filtering subscription-visible zonal SKUs for 2 vCPUs, at least 8 GiB, x64, IaaS deployment, zones 1/2/3, and a family quota of at least 8 produced 34 candidates in Central US, 16 in South Central US, and 42 in West US 3.
- **Recommended candidate, not applied:** `Standard_D2as_v7` in West US 3. Its `StandardDasv7Family` quota has 10 vCPUs available; the regional quota has 10. The SKU has 2 vCPUs, 8 GiB, x64, Gen2, zones 1/2/3, `VMDeploymentTypes=IaaS`, and `EncryptionAtHostSupported=True`. `az vm list-skus` returned no subscription restriction. Microsoft Learn's [Dasv7 specifications](https://learn.microsoft.com/en-us/azure/virtual-machines/sizes/general-purpose/dasv7-series) confirm its vCPU and memory; the [Trusted Launch support table](https://learn.microsoft.com/en-us/azure/virtual-machines/trusted-launch) includes the D family, and [VM Scale Sets](https://learn.microsoft.com/en-us/azure/virtual-machine-scale-sets/overview) support availability-zone distribution.
- At $0.09 per VM-hour, four instances cost $1.08 for three hours. The West US 3 4-vCore Business Critical compute meter is $1.21774/hour ($3.65322 for three hours). Their compute-only subtotal is **$4.73322 (about $4.73)**, excluding SQL storage, VM disks, Application Gateway, networking, monitoring, and data transfer.
- VM retail-price comparisons used on-demand, non-Spot hourly records. Central US and West US 3 both had a $0.09/hour `Standard_D2as_v7` candidate; South Central US's lowest compatible candidate was `Standard_D2s_v6` at $0.12/hour. West US 3 has the lowest 4-vCore SQL compute price among the eligible regions.
- The 2-vCore/8-GiB VM, x64, zone, and quota filters were read-only. They supported the later approved West US 3 / `Standard_D2as_v7` selection; the prior statement that Terraform remained on East US / `Standard_D2as_v5` is superseded.

### Sign-in recovery

In the VS Code terminal, sign in with the scope required for Azure Resource Manager:

```powershell
az login --scope https://management.core.windows.net//.default
```

Complete the browser sign-in with the intended Azure account. If the browser cannot open, try:

```powershell
az login --use-device-code --scope https://management.core.windows.net//.default
```

Check the selected subscription locally:

```powershell
az account show --query "{subscription:name, state:state}" --output table
```

If needed, select the intended subscription:

```powershell
az account set --subscription "<subscription name or ID>"
```

If Resource Manager calls return AADSTS530035 again, ask the organization's Azure administrator or IT support whether interactive Azure CLI sign-in is permitted and whether the account has Reader access to the subscription. Do not work around the issue with client secrets or private keys. Do not paste tokens, passwords, private keys, certificate contents, or full sign-in output into chat.

## 6. FinOps estimate status

The [FinOps report](../finops-report.md) retains the original East US scenario as a historical baseline and records the approved West US 3 configuration's full-stack three-hour base estimate.

The latest West US 3 Retail Prices API lookup returned `Standard_D2as_v7` Linux at $0.0908 per VM-hour and Application Gateway WAF v2 discounted meters at $0.20 fixed/hour plus $0.008 per capacity-unit-hour. The 4-vCore Business Critical SQL rate is carried forward from the prior regional query and marked non-primary-region. Key Vault charges per authenticated operation; a West US 3 price row was not returned, so its transaction usage is excluded from the approximately $5.98 three-hour base estimate. Other infrastructure rates are carried forward or explicit assumptions; see the FinOps report.

## 7. Terraform execution plan and remaining prerequisites

The approved region/SKU/tier and Key Vault/certificate configuration is deployed. The active subscription and tenant IDs, selected public key, confirmed SQL administrator, and runner IP CIDR are in the ignored local tfvars. The original predeployment plan reported **38 to add, 0 to change, 0 to destroy**. The vault-scoped `Key Vault Certificates Officer` role for Terraform and `Key Vault Secrets User` role for the gateway identity are deployed. The final post-deployment `terraform plan` reports no changes.

The SQL alert email is already supplied locally through the ignored variable file. Do not copy it into tracked Terraform, this README, or command output.

The Terraform identity has subscription `Owner` and `User Access Administrator` permissions. The Key Vault and self-signed certificate are deployed. The public endpoint and missing private endpoint remain the user's accepted lab exceptions. After the initial partial apply, the first recovery plan had **9 additions, 0 changes, and 0 destroys**; it created the SQL pool, Application Gateway, and gateway diagnostic setting. A follow-up plan had **6 additions, 0 changes, and 0 destroys**; all six resources were created successfully. The final plan is clean. See section 8 for errors encountered and their resolution.

## 8. Deployment history and final verification

The first apply began at **2026-12-17 19:22:23.7890754 -05:00**. Azure and Terraform state confirm creation of the resource group, networking resources, SQL server and server policies, SQL private endpoint and DNS, Log Analytics workspace, Key Vault and certificate, gateway user-assigned identity and WAF policy, and both Key Vault role assignments. The SQL `master` database is also present.

The first recovery apply created the SQL elastic pool, Application Gateway, and Application Gateway diagnostic setting. The pool is Business Critical Gen5, 4 vCores, with zone redundancy disabled as approved. That apply also encountered the VM scale set and database errors listed below.

The initial apply errors and their resolutions were:

1. **SQL elastic pool:** `ProvisioningDisabled: Provisioning of zone redundant database/pool is not supported for your current request.` Resolved by setting the pool's `zone_redundant` value to `false`; Business Critical Gen5 and 4 vCores were retained.
2. **Application Gateway:** `ApplicationGatewayMinCapacityMustBeLessThanMaxCapacityInAutoscaleConfiguration` — minimum capacity `2` must be less than maximum capacity `2`. Resolved by setting maximum capacity to `3`; the gateway has now been created.
3. **SQL server diagnostics:** `BadRequest: Category 'SQLSecurityAuditEvents' is not supported.` The category is supported at database scope, not SQL server scope. The configuration targets each database and the gateway diagnostic setting has been created.

The first recovery apply then returned these errors:

1. **Orders and Inventory databases:** Azure returned `ProvisioningDisabled: The zone resilience value of the database and elastic pool should match.` With user approval, both database resources were set to `zone_redundant = false` to match the approved non-zone-redundant pool.
2. **Orders and Inventory VM scale sets:** Azure returned `InvalidParameter: The property 'securityProfile.encryptionAtHost' is not valid because the 'Microsoft.Compute/EncryptionAtHost' feature is not enabled for this subscription.` With user approval, the `Microsoft.Compute/EncryptionAtHost` feature was registered and the Compute resource provider re-registered. Terraform continues to set `encryption_at_host_enabled = true`.

The follow-up recovery plan had **6 additions, 0 changes, and 0 destroys**. Terraform applied all six resources successfully: both VM scale sets, both SQL databases, and their database-scope diagnostic settings. `terraform apply` reported **6 added, 0 changed, 0 destroyed**.

Final verification:

- Azure reports the Application Gateway and both VM scale sets as `Succeeded`.
- Azure reports the SQL elastic pool as `Ready`, with `zoneRedundant=false`; both Orders and Inventory databases are `Online`, also with `zoneRedundant=false`.
- `terraform plan -input=false -detailed-exitcode -no-color` reports no changes.
- The last recorded Checkov result was 101 passed, 1 failed (`CKV2_AZURE_32`), 4 skipped, with no parsing errors. The accepted public-endpoint and missing-private-endpoint lab exceptions remain documented.

No teardown was run. The deployment is complete; retain the Terraform state and resources until the user directs otherwise.
