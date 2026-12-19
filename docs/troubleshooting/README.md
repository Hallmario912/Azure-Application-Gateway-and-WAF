# Project 22 · Deployment and incident log

[Project overview](../../README.md) · [Deployment guide](../deployment.md) · [FinOps](../finops-report.md) · [Log queries](../queries.kql)

**Closed.** Terraform destroyed 39 resources after testing. The clean plan below describes the environment before the operational tests.

## Incident log

The table summarizes deployment failures and diagnostic issues. The detailed chronology and evidence are retained below.

| # | Symptom | Error or observation | Root cause | Fix or verification | Prevention next time |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | SQL elastic pool failed to deploy | `ProvisioningDisabled`: zone-redundant database/pool was unsupported for the request | The capability scan listed zone redundancy, but Azure rejected the actual provisioning request. The underlying rejection reason was not established beyond the error. | Set `zone_redundant = false` on the pool. Retained Business Critical Gen5, 4 vCores. | Treat regional capability results as preliminary eligibility evidence. Check exact SKU, subscription, region and zone settings, and attempt the exact provisioning request early within the approved lab budget. |
| 2 | Orders and Inventory databases failed after pool creation | `ProvisioningDisabled`: database and elastic pool zone resilience must match | The pool had zone redundancy disabled while both databases still requested it. | Set `zone_redundant = false` on both databases. | Use a shared Terraform variable for the pool and databases so their zone-redundancy settings stay aligned. |
| 3 | Application Gateway failed to create | `ApplicationGatewayMinCapacityMustBeLessThanMaxCapacityInAutoscaleConfiguration` (min 2, max 2) | Autoscale maximum equaled minimum. | Increased maximum capacity to 3. | Validate in Terraform that autoscale maximum is greater than minimum before apply. |
| 4 | SQL server diagnostics were rejected | `BadRequest`: category `SQLSecurityAuditEvents` is not supported | The diagnostic category was configured at SQL server scope instead of database scope. | Moved diagnostic settings to each database. | Query supported diagnostic categories for each target resource before configuring diagnostics. |
| 5 | Both VM scale sets failed to create | `InvalidParameter`: `Microsoft.Compute/EncryptionAtHost` was not enabled | The subscription feature was not registered. | Registered the feature and re-registered the Compute provider. Retained `encryption_at_host_enabled = true`. | Check required provider and feature registration, and confirm registration has completed before the first apply. |
| 6 | Log Analytics returned 401, then queries returned no records | HTTP 401 and empty query results | Not established. Restricted workspace network access is an unverified hypothesis for the 401; the cause of the empty queries is also unconfirmed. | Later access allowed a category count showing five gateway access and three firewall records. The exact recovery action was not established. | Check IAM, network isolation and diagnostic settings. Confirm an allowed query path and identify populated tables before filtering. |
| 7 | WAF log actions appeared contradictory | Rule `920350` showed `Matched`; rule `949110` showed `Blocked` | Separate observed events had different actions. A match alone does not establish a final block decision. | Correlated rule, path, action and timestamp; traced the controlled Orders 403 to `BlockTestHeader`. | Pair the client response with the relevant log entry and verify its rule, path, action and timestamp before diagnosing. |

## Regional selection

The original East US design hit VM family quota and SQL provisioning restrictions. West US 3 offered enough quota for four `Standard_D2as_v7` instances (eight vCPUs) and a four-vCore Business Critical pool. The regional capability scan suggested zone redundancy was available. The actual provisioning request failed, so I changed the pool and both databases together.

<details>
<summary>Historical quota checks, pricing comparisons and CLI sign-in recovery</summary>

### Preflight results

- **VM size and zones:** `Standard_D2as_v5` is unrestricted in East US and supports zones 1, 2, and 3. Azure CLI confirmed the zone list.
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
- The capability API provides preliminary evidence of subscription eligibility. It does not guarantee a successful provisioning request or deployment-time capacity. The scan itself made no changes.

### Alternative VM family and cost scan

The VM quota scan was broadened to all family records in the three regions with zone-redundant 4-vCore Business Critical SQL:

- Regional cores available were 10 in Central US, South Central US, and West US 3.
- `az vm list-usage` returned 109 family quotas with at least 8 vCPUs in Central US, 109 in South Central US, and 113 in West US 3.
- Filtering subscription-visible zonal SKUs for 2 vCPUs, at least 8 GiB, x64, IaaS deployment, zones 1/2/3, and a family quota of at least 8 produced 34 candidates in Central US, 16 in South Central US, and 42 in West US 3.
- **Candidate at preflight, later deployed:** `Standard_D2as_v7` in West US 3. Its `StandardDasv7Family` quota has 10 vCPUs available; the regional quota has 10. The SKU has 2 vCPUs, 8 GiB, x64, Gen2, zones 1/2/3, `VMDeploymentTypes=IaaS`, and `EncryptionAtHostSupported=True`. `az vm list-skus` returned no subscription restriction. Microsoft Learn's [Dasv7 specifications](https://learn.microsoft.com/en-us/azure/virtual-machines/sizes/general-purpose/dasv7-series) confirm its vCPU and memory; the [Trusted Launch support table](https://learn.microsoft.com/en-us/azure/virtual-machines/trusted-launch) includes the D family, and [VM Scale Sets](https://learn.microsoft.com/en-us/azure/virtual-machine-scale-sets/overview) support availability-zone distribution.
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

</details>

## Local validation

Terraform formatting and validation passed. Checkov recorded 101 passes, one failure, four skips and no parsing errors. The failure, `CKV2_AZURE_32`, remained visible because the vault lacked a private endpoint. I restricted its public endpoint with default-deny network rules, the runner /32, the gateway subnet and the Azure services bypass. The runner received Key Vault Certificates Officer and the gateway identity received Key Vault Secrets User at vault scope.

The four skips are two optional SQL Ledger checks for placeholder databases, a Checkov rule that only evaluates OWASP CRS while the design uses Microsoft Default Rule Set 2.1, and a 90-day SQL auditing-retention check because the approved design uses 30 days. The SQL alert-recipient check passed without suppressing it.

## Deployment and recovery

The first apply began at **2026-12-17 19:22:23.7890754 -05:00**. Azure and Terraform state confirm creation of the resource group, networking resources, SQL server and server policies, SQL private endpoint and DNS, Log Analytics workspace, Key Vault and certificate, gateway user-assigned identity and WAF policy, and both Key Vault role assignments. The SQL `master` database was also present.

The first recovery apply created the SQL elastic pool, Application Gateway, and Application Gateway diagnostic setting. The pool is Business Critical Gen5, 4 vCores, with zone redundancy disabled for this deployment. That apply also encountered the VM scale set and database errors listed below.

The initial apply errors and their resolutions were:

1. **SQL elastic pool:** `ProvisioningDisabled: Provisioning of zone redundant database/pool is not supported for your current request.` Resolved by setting the pool's `zone_redundant` value to `false`; Business Critical Gen5 and 4 vCores were retained.
2. **Application Gateway:** `ApplicationGatewayMinCapacityMustBeLessThanMaxCapacityInAutoscaleConfiguration` — minimum capacity `2` must be less than maximum capacity `2`. Resolved by setting maximum capacity to `3`; the gateway has now been created.
3. **SQL server diagnostics:** `BadRequest: Category 'SQLSecurityAuditEvents' is not supported.` The category is supported at database scope, not SQL server scope. The configuration targets each database and the gateway diagnostic setting has been created.

The first recovery apply then returned these errors:

1. **Orders and Inventory databases:** Azure returned `ProvisioningDisabled: The zone resilience value of the database and elastic pool should match.` Both database resources were set to `zone_redundant = false` to match the approved non-zone-redundant pool.
2. **Orders and Inventory VM scale sets:** Azure returned `InvalidParameter: The property 'securityProfile.encryptionAtHost' is not valid because the 'Microsoft.Compute/EncryptionAtHost' feature is not enabled for this subscription.` The `Microsoft.Compute/EncryptionAtHost` feature was registered and the Compute resource provider re-registered. Terraform kept `encryption_at_host_enabled = true`.

The follow-up recovery plan had **6 additions, 0 changes, and 0 destroys**. Terraform applied all six resources successfully: both VM scale sets, both SQL databases, and their database-scope diagnostic settings. `terraform apply` reported **6 added, 0 changed, 0 destroyed**.

Final verification:

- Azure reports the Application Gateway and both VM scale sets as `Succeeded`.
- Azure reports the SQL elastic pool as `Ready`, with `zoneRedundant=false`; both Orders and Inventory databases are `Online`, also with `zoneRedundant=false`.
- `terraform plan -input=false -detailed-exitcode -no-color` reports no changes.
- The last recorded Checkov result was 101 passed, 1 failed (`CKV2_AZURE_32`), 4 skipped, with no parsing errors. The accepted public-endpoint and missing-private-endpoint lab exceptions remain documented.

## Log Analytics access and empty results

The [workspace returned 401](../../screenshots/log-analytics-logs-access-401.png). I treated authorization and data availability as separate questions. The screenshots do not establish a specific role assignment change, the cause of the 401, or the exact cause of the empty queries. Network isolation is a plausible but unverified hypothesis for the 401 because Terraform disabled public workspace queries and ingestion. The workspace later became accessible, but the exact recovery action was not established.

Once I could query the workspace, a [category count](../../screenshots/application-gateway-logs-after-access.png) showed five access and three firewall records in the selected window. That established which table contained the events before I filtered by rule. For a repeat run, check **Log Analytics workspace → Access control (IAM) → Check access**, then **Network isolation** and the gateway’s **Diagnostic settings**. Terraform disables public workspace queries and ingestion. Confirm an allowed query path before testing.

<details>
<summary>Earlier access and empty-query evidence</summary>

### Application Gateway logs — before

![Initial Application Gateway firewall log query with no results in the prior 24 hours](../../screenshots/application-gateway-logs-before.png)

At the time of this capture, the `AGWFirewallLogs` query returned no results for the selected 24-hour range.

### Application Gateway logs — follow-up check

![Follow-up AzureDiagnostics query for ApplicationGatewayFirewallLog with no results in the prior 24 hours](../../screenshots/application-gateway-logs-after.png)

This follow-up query filtered `AzureDiagnostics` to `ApplicationGatewayFirewallLog` and returned no results for the selected 24-hour range. By itself, this does not establish whether log ingestion is working.

### Log Analytics Logs access

![Log Analytics Logs page returns 401 authorization error; session ID is redacted](../../screenshots/log-analytics-logs-access-401.png)

An earlier attempt to open the workspace Logs page returned HTTP 401. The exact cause remains unverified. A later capture confirms the workspace became accessible and log records were queryable.

### Log Analytics workspace network isolation

![Log Analytics workspace network isolation settings](../../screenshots/log-analytics-network-isolation.png)

The portal snapshot shows restricted public inbound and enabled public outbound for ingestion and query access, with no network security perimeter associated. This configuration snapshot alone does not establish why the gateway log query returned no results.

</details>

## Operational validation

### WAF decisions and rollback

| Observation | Interpretation |
| --- | --- |
| [920350 on a numeric Host header](../../screenshots/application-gateway-waf-rule-matches.png) | The action was `Matched`. This row alone does not establish the request’s final outcome. |
| [949110 on the root path](../../screenshots/waf-blocked-event-log.png) | A separate request reached an anomaly score of 5 and was blocked. |
| [BlockTestHeader on Orders](../../screenshots/waf-orders-blocked-log-detail.png) | The temporary rule denied the test header. The client received [403](../../screenshots/waf-prevention-block-test.png). |
| [Rollback pending](../../screenshots/waf-block-test-rule-disable-pending.png) | I repeated the same request after disabling the rule. The [200 response](../../screenshots/waf-test-rule-rollback-verified.png) confirmed the change had taken effect. |

**Lesson learned.** Pair the client response with the rule, path, action and timestamp. A nearby blocked event on a different route can lead to the wrong diagnosis.

### Orders interruption and recovery

I [stopped Nginx on instance 0](../../screenshots/failover-orders-instance-nginx-stopped.png) with a five-minute restart timer. The gateway marked [10.0.2.6 unhealthy](../../screenshots/failover-orders-backend-health-one-unhealthy.png). Both Inventory instances and the other Orders instance remained healthy. [Orders returned 200](../../screenshots/failover-orders-http-200-during-test.png) during the interruption. After the timer fired, [all four probes passed](../../screenshots/failover-orders-all-backends-healthy.png).

**Lesson learned.** Check the client response during the outage, then verify backend recovery independently. One successful request does not measure continuous availability.

## Private endpoint and teardown

[Orders](../../screenshots/orders-vmss-private-dns-resolution.png) and [Inventory](../../screenshots/inventory-vmss-private-dns-resolution.png) resolved the SQL hostname to `10.0.3.4`. [Inventory opened TCP 1433](../../screenshots/inventory-vmss-sql-tcp-connectivity.png). SQL credentials, permissions and queries were outside this test.

[Terraform reported 39 resources destroyed](../../screenshots/lab%20destroyed.png). Soft-deleted vault objects may remain during retention. See the [cost estimate](../finops-report.md) for the original runtime scenarios.
