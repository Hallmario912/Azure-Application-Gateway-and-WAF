![Project 22 - Azure Application Gateway and WAF](screenshots/project-22-header.jpg)

# Project 22 · Azure Application Gateway and WAF

I used Terraform to deploy two private Linux scale sets behind Azure Application Gateway WAF v2 in West US 3. When I stopped Nginx on one Orders instance, **Orders still returned HTTP 200**. I also blocked a test request, traced the **403** to its WAF rule in Log Analytics and confirmed **200** after rollback.

**Lab closed** · [39 resources destroyed](screenshots/lab%20destroyed.png) · [Deployment guide](docs/deployment.md) · [Troubleshooting](docs/troubleshooting/README.md) · [KQL](docs/queries.kql) · [FinOps](docs/finops-report.md)

## What I verified

| Test | Evidence |
| --- | --- |
| Path routing | [Orders](screenshots/orders-placeholder-response.png) and [Inventory](screenshots/inventory-placeholder-response.png) returned distinct Nginx responses. |
| Single-instance failure | Healthy backends went from 4 to [3](screenshots/failover-orders-backend-health-one-unhealthy.png) and [back to 4](screenshots/failover-orders-all-backends-healthy.png). A [client request succeeded](screenshots/failover-orders-http-200-during-test.png) during the interruption. |
| WAF enforcement | The same header produced [403](screenshots/waf-prevention-block-test.png) with the temporary rule enabled and [200](screenshots/waf-test-rule-rollback-verified.png) after rollback. The [firewall log](screenshots/waf-orders-blocked-log-detail.png) identifies the rule. |
| SQL networking | Both scale sets resolved the private endpoint. [Inventory reached TCP 1433](screenshots/inventory-vmss-sql-tcp-connectivity.png). The placeholders did not authenticate to SQL or run queries. |

## Architecture

![Application Gateway routes HTTPS requests to two private scale sets. SQL connectivity was tested separately.](docs/architecture.svg)

The gateway retrieved a self-signed certificate from Key Vault using a user-assigned managed identity with `Key Vault Secrets User`. TLS ended at the gateway. It forwarded `/orders/*` and `/inventory/*` over HTTP port 80 and probed `/healthz`. Unmatched paths defaulted to Orders. Each scale set had two instances observed in zones 2 and 3. Terraform allowed zones 1, 2 and 3.

Both databases shared a Business Critical Gen5 elastic pool with four vCores. Azure rejected the initial zone-redundant request, so I disabled zone redundancy on the pool and both databases. The failure test covered one web server only.

## Threat model and limitations

Internet clients could send malicious HTTP requests to either route. Microsoft Default Rule Set 2.1 inspected requests in Prevention mode. A managed rule can contribute to an anomaly score, while a custom block rule can deny a matching request directly. Neither control enforces which orders a signed-in customer may view. Disabling SQL public access kept the database off the public network. An application would still need its own identity and database permissions.

- **Certificate trust.** The smoke tests used `curl -k` because the lab certificate was self-signed. They established routing and response status only.
- **Key Vault exception.** Checkov recorded **101 passed, 1 failed and 4 skipped**. I accepted `CKV2_AZURE_32` for this temporary lab to allow certificate operations from the Terraform runner without a private network connection. The vault had no private endpoint. Default-deny rules allowed the runner’s /32 and gateway subnet, with the trusted Azure services bypass enabled. RBAC limited certificate and secret access.
- **Cleanup.** Key Vault soft delete and purge protection can retain deleted objects after Terraform teardown.

## What I would do next

1. Replace the placeholders with services that use managed identities. Test an authorized SQL query and a denied cross-database request.
2. Use a trusted certificate, validate backend TLS and move vault access to a private endpoint with private DNS and a connected deployment runner.
3. Verify SQL zone redundancy in a supported configuration and test recovery separately from web-tier failover.

## Screenshots

Project images are stored in [`screenshots/`](screenshots/).

<details>
<summary>Gateway and compute</summary>

### Application Gateway overview

![Application Gateway WAF v2 overview in West US 3](screenshots/application-gateway-overview.png)

### Web application firewall policy

![WAF policy enabled in Prevention mode and associated with one gateway](screenshots/waf-policy-prevention-mode.png)

### Backend health

![Application Gateway reports all four backend instances healthy](screenshots/application-gateway-backend-health.png)

### VM scale set inventory

![Azure CLI lists the Orders and Inventory VM scale sets](screenshots/vmss-inventory-orders.png)

The resource group contains both `vmss-orders-xir9iu` and `vmss-inventory-xir9iu`.

### Orders VM scale set instances

![Orders VM scale set instances distributed across availability zones 2 and 3](screenshots/orders-vmss-instances-zones.png)

The Orders scale set has two instances, placed in availability zones 2 and 3.

### Inventory VM scale set instances

![Inventory VM scale set instances distributed across availability zones 2 and 3](screenshots/inventory-vmss-instances-zones.png)

The Inventory scale set also has two instances, placed in availability zones 2 and 3.

</details>

<details>
<summary>Backend failover test</summary>

### Orders backend failover test

![Orders VMSS instance 0 has Nginx stopped while a five-minute restart timer is scheduled](screenshots/failover-orders-instance-nginx-stopped.png)

On Orders instance 0, Nginx reported `inactive` after being stopped; a systemd timer was scheduled to start it again after five minutes. The command capture documents test initiation only; it does not show the resulting gateway health or recovery.

![During the test, Application Gateway reports three healthy backends and one unhealthy Orders backend](screenshots/failover-orders-backend-health-one-unhealthy.png)

During the test, Application Gateway reported **3 of 4** backends healthy: both Inventory backends and the remaining Orders backend returned HTTP 200, while Orders backend `10.0.2.6` was unhealthy. The health snapshot shows backend state during interruption; the client request and recovery evidence are recorded separately.

![During the Orders backend test, a request to the gateway returns HTTP 200](screenshots/failover-orders-http-200-during-test.png)

While one Orders backend was unhealthy, a request to `/orders/` through the public Application Gateway returned `HTTP 200 OK` and the Orders placeholder response. The test used `curl -k`, so it bypassed TLS certificate validation; it demonstrates routing through the remaining healthy backend, not certificate trust.

![After recovery, all four Application Gateway backends are healthy](screenshots/failover-orders-all-backends-healthy.png)

After the scheduled restart, Application Gateway reported **4 of 4** backends healthy, each returning HTTP 200 to its probe. This completes the single-instance interruption and recovery check.

</details>

<details>
<summary>WAF and observability</summary>

### Application Gateway logs — before

![Initial Application Gateway firewall log query with no results in the prior 24 hours](screenshots/application-gateway-logs-before.png)

At the time of this capture, the `AGWFirewallLogs` query returned no results for the selected 24-hour range.

### Application Gateway logs — follow-up check

![Follow-up AzureDiagnostics query for ApplicationGatewayFirewallLog with no results in the prior 24 hours](screenshots/application-gateway-logs-after.png)

This follow-up query filtered `AzureDiagnostics` to `ApplicationGatewayFirewallLog` and returned no results for the selected 24-hour range. By itself, this does not establish whether log ingestion is working.

### Application Gateway logs — after access

![AzureDiagnostics query shows five access-log and three firewall-log records](screenshots/application-gateway-logs-after-access.png)

After the Logs workspace became accessible, the `AzureDiagnostics | summarize Records = count() by Category` query showed **5 `ApplicationGatewayAccessLog` records** and **3 `ApplicationGatewayFirewallLog` records** for the selected 24-hour range. This confirms Application Gateway diagnostic logs are reaching the workspace and are queryable.

### WAF rule matches

![Application Gateway firewall events matching rule 920350 for numeric-IP Host headers](screenshots/application-gateway-waf-rule-matches.png)

A subsequent detail query shows four firewall events matching rule `920350` (“Host header is a numeric IP address”) for requests to `/`, `/orders/`, and `/inventory/`. The displayed action is `Matched`; this screenshot does not show a `Blocked` action.

### WAF prevention test

![A request with the X-Lab-Test blockme header returns HTTP 403 from Application Gateway](screenshots/waf-prevention-block-test.png)

A controlled request to `/orders/` with the `X-Lab-Test: blockme` header returned `HTTP 403 Forbidden` from Azure Application Gateway WAF v2.

### Blocked event in firewall logs

![Application Gateway firewall log records a blocked request under rule 949110](screenshots/waf-blocked-event-log.png)

A separate firewall-log query shows action `Blocked` for rule `949110`, “Inbound Anomaly Score Exceeded (Total Score: 5),” on `/`. This confirms blocked WAF events are recorded in Log Analytics; the screenshot is a separate event from the controlled 403 test above.

### Orders-path WAF log detail

![Orders firewall log query shows a BlockTestHeader block and a numeric-IP Host-header match](screenshots/waf-orders-blocked-log-detail.png)

The `/orders/` firewall-log query shows a `Blocked` event under the custom `BlockTestHeader` rule, with an access-denied 403 for the `blockme` pattern. It also shows the separate `920350` numeric-IP Host-header match.

### Rolling back the temporary WAF test rule

![BlockTestHeader is shown as Disabled with unsaved portal changes](screenshots/waf-block-test-rule-disable-pending.png)

At capture time, the portal showed `BlockTestHeader` as Disabled and indicated that changes were pending. The screenshot records the rollback in progress; the later HTTP 200 test below verifies that the same request was no longer blocked.

The rollback was subsequently verified with the same test request: `/orders/` with `X-Lab-Test: blockme` returned HTTP 200 and the Orders placeholder response.

![After rollback, the X-Lab-Test blockme request returns HTTP 200](screenshots/waf-test-rule-rollback-verified.png)

This confirms the test request is no longer blocked; it does not imply that the WAF is disabled or that other rules will not block different requests.

### Log Analytics Logs access

![Log Analytics Logs page returns 401 authorization error; session ID is redacted](screenshots/log-analytics-logs-access-401.png)

An earlier attempt to open the workspace Logs page returned 401 because the signed-in identity lacked authorization to query it. A later capture confirms the workspace became accessible and log records are queryable.

### Log Analytics workspace network isolation

![Log Analytics workspace network isolation settings](screenshots/log-analytics-network-isolation.png)

The portal snapshot shows restricted public inbound and enabled public outbound for ingestion and query access, with no network security perimeter associated. This configuration snapshot alone does not establish why the gateway log query returned no results.

</details>

<details>
<summary>Application endpoints and SQL networking</summary>

### Orders endpoint smoke test

![The Orders endpoint returns HTTP 200 with its Nginx placeholder response](screenshots/orders-placeholder-response.png)

### Inventory endpoint smoke test

![The Inventory endpoint returns HTTP 200 with its Nginx placeholder response](screenshots/inventory-placeholder-response.png)

### SQL database status

![Orders and Inventory databases online at the Elastic Business Critical tier](screenshots/sql-databases-online.png)

### SQL server network access

![SQL server public network access is disabled](screenshots/sql-server-public-access-disabled.png)

Public network access is disabled on the SQL server; the private endpoint was approved for the network tests.

### SQL private endpoint connection

![SQL server private endpoint connection is approved](screenshots/sql-private-endpoint-approved.png)

The SQL server networking page shows the project's private endpoint connection in the `Approved` state.

![SQL private endpoint provisioning succeeded with an approved SQL Server connection](screenshots/sql-private-endpoint-provisioned-approved.png)

### SQL private endpoint DNS

![SQL private endpoint DNS configuration and private IP mapping](screenshots/sql-private-endpoint-dns.png)

The portal shows the SQL endpoint resolving through the `privatelink.database.windows.net` private DNS zone to private IP `10.0.3.4`.

### SQL DNS resolution from the Orders VM scale set

![Orders VM scale set instance resolves the SQL hostname to private IP 10.0.3.4](screenshots/orders-vmss-private-dns-resolution.png)

From Orders VMSS instance 0, `getent ahostsv4` resolves the SQL server hostname to `10.0.3.4`. This test verifies private DNS resolution only.

### SQL DNS resolution from the Inventory VM scale set

![Inventory VM scale set instance resolves the SQL hostname to private IP 10.0.3.4](screenshots/inventory-vmss-private-dns-resolution.png)

The Inventory VMSS instance also resolves the SQL server hostname to `10.0.3.4`, confirming DNS resolution from both backend scale sets.

### SQL TCP connectivity from the Inventory VM scale set

![Inventory VM scale set instance successfully opens a TCP connection to SQL port 1433](screenshots/inventory-vmss-sql-tcp-connectivity.png)

From Inventory VMSS instance 0, a TCP connection to the SQL server on port `1433` succeeded. This verifies network reachability only; it does not test SQL authentication or query execution.

</details>

<details>
<summary>Teardown</summary>

![Terraform destroy completed: 39 resources destroyed](screenshots/lab%20destroyed.png)

Terraform reported `Destroy complete! Resources: 39 destroyed.`

</details>
