# Operational runbook — Application Gateway WAF HTTP 403 investigation

[Project overview](../README.md) · [Deployment guide](deployment.md) · [Incident log](troubleshooting/README.md) · [Log queries](queries.kql)

**Applicability:** Azure Application Gateway WAF v2 in Prevention mode. Project 22 was torn down after validation. This runbook reconstructs the demonstrated WAF block and rollback procedure, with additional diagnostic and escalation guidance for repeat use. No new live execution was performed.

## 1. Purpose and trigger

Use when a legitimate application request returns HTTP 403, or when a WAF alert indicates a blocked request. Identify whether the WAF enforced a rule, distinguish a true block from a rule match, restore legitimate traffic only if authorized and preserve security controls.

## 2. Prerequisites

- Target subscription, resource group, gateway name, affected FQDN/path, request time in UTC and incident/change request. Confirm the reporter's expected access.
- Azure portal and Azure CLI/PowerShell, read access to the gateway and WAF policy, permission to query the target Log Analytics workspace (such as scoped Log Analytics Reader), and an allowed workspace query path.
- A separate authorized network/security owner with scoped WAF policy write permission for any rule change. Obtain the known-good policy configuration and approval for an exception or rollback.
- A safe, repeatable request that contains no credentials or customer data. For production use the correct trusted HTTPS hostname. The original isolated lab used a self-signed certificate.

## 3. Procedure

1. **Capture the symptom.** From an authorized client, record the UTC time, hostname, path, method, HTTP status and request/transaction ID if present. Repeat only a safe request with the correct host and normal certificate validation:

   ```powershell
   $url = "https://<application-fqdn>/orders/"
   (Get-Date).ToUniversalTime().ToString("o")
   curl.exe -sS -i $url
   ```

   Record the response status and redact sensitive headers/body. Do not repeat destructive requests. If the status is 502/503 or timeouts occur, inspect **Application Gateway → Backend health** and route to the backend owner; those symptoms do not establish a WAF block.
2. **Check gateway and policy scope.** Azure portal → Application Gateways → target gateway → Overview / Backend health / Web application firewall. Verify the gateway is running/provisioned and identify the WAF policy attached to the relevant gateway, listener or path. Confirm Prevention mode and inspect the applicable policy under Web Application Firewall policies. To obtain the gateway ARM ID and check existing diagnostic settings:

   ```powershell
   az login
   az account set --subscription "<subscription-id>"
   az account show --query "{name:name,id:id,tenant:tenantId}" -o table
   $rg = "<resource-group>"
   $gateway = "<application-gateway-name>"
   $id = az network application-gateway show -g $rg -n $gateway --query id -o tsv
   if (-not $id) { throw "Application Gateway not found. Verify context." }
   az monitor diagnostic-settings list --resource $id -o json
   ```

   Confirm the access and firewall log categories are enabled and target the expected workspace. If missing, obtain approval to configure diagnostic export and wait for fresh events. An empty query does not prove there was no block.
3. **Correlate the logs.** Azure portal → Log Analytics workspaces → target workspace → Logs. Select the incident UTC time window (include a margin for ingestion delay) and replace the resource ID in all three queries with the value from step 2. Replace `/orders/` with the affected path. These queries use the lab's AzureDiagnostics schema; if diagnostics land in resource-specific tables, use their corresponding schemas.

   ```kusto
   AzureDiagnostics
   | where _ResourceId =~ "<gateway-resource-id>"
   | where Category in ("ApplicationGatewayAccessLog", "ApplicationGatewayFirewallLog")
   | summarize Records = count(), Latest = max(TimeGenerated) by Category
   ```

   ```kusto
   AzureDiagnostics
   | where _ResourceId =~ "<gateway-resource-id>"
   | where Category == "ApplicationGatewayAccessLog"
   | where requestUri_s startswith "/orders/" and httpStatus_d == 403
   | project TimeGenerated, requestUri_s, httpStatus_d,
       TransactionId = tostring(column_ifexists("transactionId_g", ""))
   | order by TimeGenerated desc
   ```

   ```kusto
   AzureDiagnostics
   | where _ResourceId =~ "<gateway-resource-id>"
   | where Category == "ApplicationGatewayFirewallLog"
   | where requestUri_s startswith "/orders/"
   | project TimeGenerated, requestUri_s, ruleId_s, action_s, Message,
       TransactionId = tostring(column_ifexists("transactionId_g", ""))
   | order by TimeGenerated desc
   ```

   Inspect the same transaction ID when available. Otherwise compare UTC timestamps and path, and obtain additional evidence before attributing the 403. If the workspace returns 401 or no data, check workspace Access control (IAM), network isolation and gateway diagnostic settings. The [incident log](troubleshooting/README.md#log-analytics-access-and-empty-results) records the original unconfirmed access issue.
4. **Determine the cause.** `Matched` alone is not a denial. A managed anomaly-scoring rule may block a transaction after contributing matches; inspect all records for the transaction. A custom `Blocked` event establishes enforcement for that event when correlated with the client request. If there is no corresponding WAF block after checking available logs, investigate backend authorization or other layers with the application owner. Do not change the WAF on the basis of an unrelated event.
5. **Remediate only an authorized false positive or lab rule.** Confirm the request is acceptable with the application owner and security reviewer. Save the current policy configuration and obtain approval for a narrowly scoped correction. For the previously tested temporary lab rule only, open WAF policy → Custom rules → `BlockTestHeader` → disable → Save. Wait for the update to succeed. Leave Prevention enabled. For a genuine managed-rule false positive, prefer a reviewed rule/request-attribute-specific exclusion; escalate rather than broadly disabling protections. A valid security block requires no exception.

   **Historical lab reproduction only:** after confirming the temporary rule exists and a controlled test is authorized, the original request used:

   ```powershell
   $ip = "<lab-gateway-public-ip>"
   curl.exe -ki -H "X-Lab-Test: blockme" "https://$ip/orders/"
   ```

   The `-k` flag was used exclusively for the isolated self-signed lab. It bypasses certificate validation and must not be used as a production remediation.

## 4. Verification and closeout

1. Repeat the same authorized request under the same conditions after the policy update. For the original lab request, the expected status was HTTP 200. Confirm the normal Inventory route still responds as expected and check gateway backend health.
2. Re-run the log queries over the new UTC test window. Verify that the relevant request is no longer blocked by the identified rule. Confirm the intended WAF policy is still in Prevention mode and required protections remain enabled. A single successful request does not prove all traffic is healthy.
3. Document the incident, transaction ID if present, specific rule, approved change, before/after HTTP status, WAF mode and any remaining limitations. Reconcile approved configuration changes with the authoritative Terraform configuration to prevent drift.
4. Original evidence: [403 response](../screenshots/waf-prevention-block-test.png), [BlockTestHeader firewall event](../screenshots/waf-orders-blocked-log-detail.png), [200 after rollback](../screenshots/waf-test-rule-rollback-verified.png). The separate [920350 match](../screenshots/application-gateway-waf-rule-matches.png) and [949110 block](../screenshots/waf-blocked-event-log.png) illustrate why event correlation matters.

## 5. Rollback

If a policy exception causes a security regression or breaks other traffic, restore the specifically approved previous rule configuration from the captured baseline, save, wait for deployment and verify both legitimate traffic and required security enforcement. Escalate if a safe previous state is unavailable. In controlled lab testing, remove the temporary test rule once the test window is complete and verify Prevention remains enabled. Do not restore an intentionally retired temporary rule outside an approved test.

## 6. Escalation

| Condition | Escalate to |
|---|---|
| Confirmed malicious request or unapproved exception | Security operations / WAF policy owner |
| Legitimate request still blocked or multiple applications affected | Network and application owners |
| No correlated firewall logs, 401 or restricted query access | Monitoring workspace owner and IAM administrator |
| Gateway unhealthy or backend errors persist | Application Gateway / compute owner |

Supply incident ID, gateway and applicable policy, UTC window, affected path, client status, rule/action, transaction ID if available, diagnostic results, authorized changes and rollback results. Redact credentials and sensitive payloads.

**References:** [WAF troubleshooting](https://learn.microsoft.com/en-us/azure/web-application-firewall/ag/web-application-firewall-troubleshoot) · [Investigate legitimate HTTP 403 blocks](https://learn.microsoft.com/en-us/troubleshoot/azure/application-gateway/troubleshoot-waf-blocking-legitimate-requests-403) · [Log Analytics workspace access](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/manage-access?tabs=portal).
