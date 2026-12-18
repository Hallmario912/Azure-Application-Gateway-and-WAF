# Project 22 FinOps Report

## Executive summary

**The lab was deployed in West US 3 and [torn down](../screenshots/lab%20destroyed.png).** Terraform destroyed 39 resources. Azure Cost Management recorded **$10.19** for the lab resource group as of December 18, 2026. This is **$4.21 (70.4%) above** the modeled $5.98 three-hour estimate. A subsequent product-level billing review identified a **$4.50 SQL licensing charge omitted from the original estimate** as the primary cause of the overrun. Exact billable runtime was not captured.

Four `Standard_D2as_v7` VMs served the two routes. The Business Critical Gen5 pool used four vCores with zone redundancy disabled on the pool and both databases. The regional comparison records earlier candidate configurations. The [deployment log](troubleshooting/README.md) explains the changes.

SQL compute accounted for about 61% of the modeled three-hour total ($3.65 of $5.98); the SQL elastic pool accounted for **80.5% of the observed resource-group cost ($8.20 of $10.19)**. For a routing-only exercise, omitting SQL would save the largest line item but remove the private connectivity test.

| Modeled West US 3 runtime scenario | Illustrative estimate |
| --- | ---: |
| Effective hourly cost under the usage assumptions below | **about $1.99/hour** |
| 3 hours | **about $5.98 plus Key Vault transaction charges** |
| 730 hours (one month) | **about $1,455.44 plus Key Vault transaction charges** |

The original estimate includes the planned gateway, four VMs, SQL pool compute and storage, networking, disks, and an illustrative monitoring/data-processing allowance. It omits SQL licensing, as confirmed in the reconciliation below. Variable charges depend on actual traffic and log volume. Rates and assumptions should be rechecked before deployment.

## Actual cost reconciliation — December 18, 2026

Azure Portal → Cost Management → Cost analysis → Resource groups → December 2026 → `rg-p22-xir9iu`.

![Azure Cost Management shows the Project 22 resource group total of $10.19, including $8.20 for the SQL elastic pool and $1.41 for Application Gateway.](../screenshots/project-22-cost-breakdown.png)

| Metric | USD |
| --- | ---: |
| Modeled three-hour base estimate (West US 3) | $5.98 |
| Observed resource-group cost | **$10.19** |
| Cost variance (observed minus modeled) | **+$4.21 (+70.4%)** |

| Observed cost driver | Cost | Share of total |
| --- | ---: | ---: |
| SQL elastic pool (Business Critical Gen5, 4 vCores) | $8.20 | 80.5% |
| Application Gateway WAF v2 | $1.41 | 13.8% |
| Orders and Inventory VM scale sets ($0.18 each) | $0.36 | 3.5% |
| Remaining infrastructure (networking, disks, DNS, Key Vault and monitoring) | $0.22 | 2.2% |
| **Total** | **$10.19** | **100%** |

### Root cause: omitted SQL license meter

Azure Portal → Cost Management → Cost analysis → Products → December 2026 → SQL Database → `sql-p22-xir9iu / epool-p22-xir9iu`.

![Azure Cost Management product-level billing evidence: Business Critical SQL License $4.50, Compute Gen5 $3.65 and Storage $0.04 in West US 3.](../screenshots/project-22-sql-billing-meters.png)

| SQL billing component | Modeled 3-hour cost | Observed cost |
| --- | ---: | ---: |
| Business Critical Compute Gen5 (vCore) | $3.65 | $3.65 |
| Business Critical SQL License (vCore) | Not included | **$4.50** |
| Business Critical data stored | $0.03 | $0.04 |
| **SQL elastic pool total** | **$3.68** | **$8.20** |

The three displayed billing lines sum to $8.19; the portal reports $8.20 at the resource level, a one-cent difference consistent with separately rounded line items.

**Root cause:** The original estimate priced Gen5 compute and data storage but omitted the separate SQL license meter. The modeled compute amount matches the observed compute charge to the nearest cent. The $4.50 licensing charge more than explains the project's net $4.21 overrun; the remaining differences partially offset it.

| Reconciled project estimate | USD |
| --- | ---: |
| Original three-hour estimate | $5.98 |
| Add observed SQL licensing cost (retrospective adjustment) | +$4.50 |
| **License-adjusted estimate** | **$10.48** |
| Observed total | $10.19 |
| Observed minus adjusted estimate | **-$0.29 (2.8% below adjusted estimate)** |

The license-adjusted estimate is a retrospective reconciliation using the observed license charge, not an independent pre-deployment forecast. Exact billing quantities and runtime were not captured. The original estimate is retained below for auditability.

**Cost-control recommendation:** Before a repeat deployment, validate the exact SQL service tier, region, licensing and storage meters against the subscription pricing; compare an eligible lower-cost SQL configuration if it still satisfies the lab requirements. Retain the original estimate for auditability, track actual resource-level consumption, and reconcile costs again after billing data settles. Terraform teardown was completed, as documented above. The observed figure is Azure consumption cost, not necessarily an out-of-pocket payment.

## Historical East US baseline component estimate

The following table records the original, blocked East US design for comparison; it is not the deployed configuration.

| Component | Assumption | Estimated hourly equivalent | 3 hours | 730 hours |
| --- | --- | ---: | ---: | ---: |
| Linux VM scale sets | 4 × `Standard_D2as_v5` at $0.09/instance-hour | $0.36000 | $1.08 | $262.80 |
| Application Gateway WAF v2 | $0.36 fixed/hour + 20 capacity units × $0.01/unit-hour | $0.56000 | $1.68 | $408.80 |
| Azure SQL elastic pool | Hypothetical Business Critical Gen5, 2 vCores at $0.60887/hour; no matching capability returned in the checked US regions | $0.60887 | $1.83 | $444.48 |
| Standard public IPs | 2 × $0.01/address-hour | $0.02000 | $0.06 | $14.60 |
| NAT Gateway | $0.045/hour | $0.04500 | $0.14 | $32.85 |
| SQL Private Endpoint | $0.01/endpoint-hour | $0.01000 | $0.03 | $7.30 |
| VM OS disks | 4 × Standard SSD E4 at $2.40/disk-month | $0.01315 | $0.04 | $9.60 |
| SQL data storage | Conservative assumption: all 32 GB stored at $0.25/GB-month | $0.01096 | $0.03 | $8.00 |
| Log Analytics ingestion | Illustrative 1 GB/day × $2.30/GB; no free allowance applied | $0.09583 | $0.29 | $69.00 |
| NAT data processing | Illustrative 1 GB/day × $0.045/GB | $0.00188 | $0.01 | $1.35 |
| **Total** | Hourly/monthly storage prorated; rounded from unrounded amounts | **$1.72569** | **$5.18** | **$1,258.78** |

The modeled SQL Private Endpoint data-processing volume is zero because the current Nginx placeholders do not query SQL. No additional internet egress is modeled. The 1 GB/day log and NAT-processing figures are planning assumptions, not measured usage or Azure service limits.

## Historical regional eligibility and compute comparison

This table retains the read-only, subscription-eligible 4-vCore Business Critical options and lowest-cost VM candidate found in each region. VM prices are Linux, on-demand consumption rates; the subtotal includes only VM and SQL compute for three hours.

| Region | SQL capability | SQL compute/hour | SQL compute, 3 hours | Lowest compatible VM candidate | Four VM compute, 3 hours | VM + SQL compute, 3 hours |
| --- | --- | ---: | ---: | --- | ---: | ---: |
| Central US | `BC_Gen5`, 4 vCores, zone-redundant | $1.461288 | $4.383864 | `Standard_D2as_v7` at $0.09/hour | $1.08 | $5.463864 |
| South Central US | `BC_Gen5`, 4 vCores, zone-redundant | $1.461288 | $4.383864 | `Standard_D2s_v6` at $0.12/hour | $1.44 | $5.823864 |
| West US 3 | `BC_Gen5`, 4 vCores, zone-redundant | $1.217740 | $3.653220 | `Standard_D2as_v7` at $0.0908/hour | $1.089600 | **$4.742820** |

West US 3 was the lowest compute-only three-hour option among the regions checked. Four `Standard_D2as_v7` instances use 8 vCPUs; its family and regional quota each showed 10 available vCPUs. The size has 2 vCPUs, 8 GiB, x64, and zones 1, 2, and 3. The subtotal excludes SQL storage, VM disks, Application Gateway/WAF, networking, monitoring, data transfer, taxes, and discounts.

The exact Business Critical Gen5 4-vCore SQL meter was returned for each region by the Retail Prices API, but the records were marked `isPrimaryMeterRegion=false`. Treat those figures as indicative retail rates and verify them in the Azure Pricing Calculator before deployment.

## Modeled West US 3 full-stack estimate

The original estimate includes configured fixed resources and stated usage assumptions. It excluded the separately billed SQL license meter; see the actual cost reconciliation above. The deployed gateway used a minimum of two and a maximum of three instances. The two billable capacity units below are an illustrative pricing assumption, separate from the autoscale instance count. Storage and daily usage allowances are prorated to the three-hour run.

| Component | Assumption | Estimated hourly equivalent | 3 hours | 730 hours |
| --- | --- | ---: | ---: | ---: |
| Linux VM scale sets | 4 × `Standard_D2as_v7` at $0.0908/instance-hour | $0.363200 | $1.089600 | $265.14 |
| Application Gateway WAF v2 | $0.20 fixed/hour + 2 capacity units × $0.008/unit-hour | $0.216000 | $0.648000 | $157.68 |
| Azure SQL elastic pool | Business Critical Gen5, 4 vCores at $1.21774/hour | $1.217740 | $3.653220 | $888.95 |
| Azure Key Vault Standard | Metered certificate/secret operations; no West US 3 price returned | Usage-based | Not priced | Not priced |
| Standard public IPs | 2 × $0.01/address-hour | $0.020000 | $0.060000 | $14.60 |
| NAT Gateway | 1 × $0.045/hour | $0.045000 | $0.135000 | $32.85 |
| NAT data processing | Assumed 1 GB/day × $0.045/GB | $0.001875 | $0.005625 | $1.37 |
| SQL Private Endpoint | 1 × $0.01/endpoint-hour | $0.010000 | $0.030000 | $7.30 |
| VM OS disks | 4 × Standard SSD E4 at $2.40/disk-month | $0.013151 | $0.039452 | $9.60 |
| SQL data storage | Conservative assumption: all 32 GB stored at $0.25/GB-month | $0.010959 | $0.032877 | $8.00 |
| Log Analytics ingestion | Assumed 1 GB/day × $2.30/GB | $0.095833 | $0.287500 | $69.96 |
| **Base total** | Excludes SQL license and Key Vault operation charges; hourly/monthly storage prorated | **$1.993758** | **$5.981274** | **$1,455.44** |

The West US 3 VM and Application Gateway rates were returned by the Azure Retail Prices API. The SQL rate is carried forward from the prior West US 3 query, whose result was marked `isPrimaryMeterRegion=false`. The latest pricing lookup did not return matching West US 3 meters for Key Vault, disks, public IPs, SQL storage, NAT Gateway, Private Endpoint, or Log Analytics; those line items use previously recorded rates or explicit assumptions and should be verified before deployment. Azure Key Vault Standard has no fixed hourly vault charge in this estimate, but authenticated certificate and secret operations are billed per transaction; that variable charge is not included in the base total. This estimate excludes taxes, discounts, backup overages, and unmodeled bandwidth or traffic.

## Pricing and billing assumptions

- The historical baseline uses East US pay-as-you-go rates. The approved estimate uses the West US 3 VM rate ($0.0908/instance-hour) and WAF v2 discounted meter rates ($0.20 fixed/hour and $0.008/capacity-unit-hour).
- The SQL rate of $1.21774/hour for 4-vCore Business Critical Gen5 is indicative: the prior Retail Prices API records were marked `isPrimaryMeterRegion=false`. The latest lookup returned no matching SQL meter.
- Key Vault Standard is charged for authenticated operations; the latest West US 3 pricing lookup returned no meter. The three-hour base estimate excludes that usage-based charge. The certificate is self-signed and stored as a PFX in the vault.
- Standard public IP ($0.01/address-hour), Standard SSD E4 ($2.40/disk-month), SQL storage ($0.25/GB-month), Log Analytics ($2.30/GB), NAT Gateway ($0.045/hour and $0.045/GB processed), and Private Endpoint ($0.01/hour) are carried forward from the earlier estimate or treated as assumptions; matching West US 3 meters were not returned in the latest lookup.
- Actual Application Gateway capacity and request load vary. Actual capacity-unit consumption was not measured.
- Log Analytics ingestion is modeled at the configured 1 GB/day workspace quota. The quota limits ingestion; it is not a spending cap. Actual log volume could be lower, and data may be incomplete if the quota is reached.
- SQL storage assumes the full 32 GB maximum is billable. Actual charges depend on the billing meter and data stored.
- The scenario assumes exactly three billable hours for the short run. Azure billing granularity and partial-hour rules can make actual charges differ.
- This scenario does not include taxes, contractual discounts, backup overages, or variable outbound bandwidth beyond the stated zero-egress assumption.
- Virtual network, subnet, NSG, private DNS zone, managed identity, role assignment, and diagnostic-setting configuration have no separate fixed hourly line item in this estimate. Diagnostic ingestion is included under Log Analytics.
- Key Vault public network access is enabled so the local Terraform runner can create the certificate. RBAC still controls data-plane access, and the Application Gateway identity receives only `Key Vault Secrets User` at the vault scope. Private networking for Key Vault would require a reachable private endpoint and private DNS configuration for the Terraform runner.
- The self-signed certificate is not trusted automatically by browsers or public clients and is intended only for this lab.

## Preflight and cost-control notes

- The original `Standard_D2as_v5` size is reported unrestricted in East US and supports zones 1, 2, and 3, but the `standardDASv5Family` quota has **0 available** there. No quota increase was requested.
- No matching Business Critical Gen5 2-vCore capability was returned in the nine SQL-supported US regions checked. At 4 vCores, `BC_Gen5` returned `Available`, no restriction reason, and zone redundancy in Central US, South Central US, and West US 3; West Central US returned Business Critical at 4 vCores without zone redundancy.
- The all-family quota scan found 109 family records with at least 8 available vCPUs in Central US and South Central US, and 113 in West US 3. Filtering for subscription-visible x64, 2-vCPU, at-least-8-GiB, three-zone IaaS sizes with at least 8 family vCPUs yielded 34, 16, and 42 candidate sizes in those regions respectively.
- General Purpose 2-vCore capability was also returned without restriction in Central US, South Central US, West Central US, and West US 3, but it is not needed for the 4-vCore Business Critical alternative.
- Keep runtime short and destroy resources after the exercise. Terraform will not stop or destroy them automatically.
- The completed lab used Terraform destroy. Check Cost Management after billing data settles and account for retained vault objects.

## Pricing references

- [Azure Retail Prices API](https://prices.azure.com/api/retail/prices)
- [Application Gateway pricing](https://azure.microsoft.com/pricing/details/application-gateway/)
- [Azure SQL Database elastic pool pricing](https://azure.microsoft.com/pricing/details/azure-sql-database/elastic-pool/)
- [Azure Key Vault pricing](https://azure.microsoft.com/en-us/pricing/details/key-vault/)
- [Azure NAT Gateway pricing](https://azure.microsoft.com/pricing/details/azure-nat-gateway/)
- [Azure Private Link pricing](https://azure.microsoft.com/pricing/details/private-link/)
- [Azure Monitor Logs pricing](https://learn.microsoft.com/azure/azure-monitor/logs/cost-logs)
