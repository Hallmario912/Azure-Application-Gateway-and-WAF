# Deploy and verify the lab

[Project overview](../README.md) · [Build history](troubleshooting/README.md) · [Cost assumptions](finops-report.md)

These PowerShell steps describe a fresh lab run. The original deployment was destroyed. A new apply creates billable resources, including a Business Critical SQL pool. Review the estimate and reserve time for teardown.

## 1. Check prerequisites

- Install Terraform 1.6 or later and Azure CLI. Start at the repository root with an isolated subscription or lab scope. The deployment identity needs resource group creation, resource deployment and role assignment permissions.
- In **Subscriptions → Usage + quotas**, check eight regional and eight Dasv7 family vCPUs in West US 3. Check VM size and SQL tier availability again. In **Subscriptions → Preview features**, verify `Microsoft.Compute/EncryptionAtHost`.
- The [provider configuration](../infra/providers.tf) disables automatic registration. Check **Subscriptions → Resource providers** for Compute, Network, Sql, KeyVault, ManagedIdentity, Insights, OperationalInsights and Authorization before deployment.
- Plan a permitted network path to Log Analytics. The [monitoring module](../infra/modules/monitoring/main.tf) disables public ingestion and query access. The repository does not provision a private monitoring access path.
- Review the [compute module](../infra/modules/compute/main.tf). It passes a [cloud-init template](../infra/modules/compute/cloud-init.yaml.tftpl) as `user_data`. The historical screenshots establish that Nginx ran. They do not establish unattended installation on a fresh VM. Verify the image’s provisioning behavior before relying on it. See [Azure custom data](https://learn.microsoft.com/azure/virtual-machines/custom-data).

## 2. Prepare local inputs

```powershell
az login
az account set --subscription "<lab-subscription-id>"
az account show --query "{name:name,id:id,tenant:tenantId}" -o table
az feature show --namespace Microsoft.Compute --name EncryptionAtHost --query properties.state -o tsv
Set-Location infra
if (-not (Test-Path terraform.tfvars)) { Copy-Item terraform.tfvars.example terraform.tfvars }
```

Edit the local copy of [terraform.tfvars.example](../infra/terraform.tfvars.example). Supply the selected subscription and tenant IDs, the Entra SQL administrator’s object ID and display name, an alert email address, the SSH **public** key and the runner’s actual public IPv4 address with a /32 prefix. Replace the example IP. Keep state, plans, certificates and local inputs out of Git.

## 3. Review and deploy

```powershell
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan
```

Stop on any error. Confirm the target subscription, region, role assignments, cost and resource changes. Review the interactive apply plan before accepting it.

```powershell
terraform apply
$rg = terraform output -raw resource_group_name
$ip = terraform output -raw application_gateway_public_ip
$sql = terraform output -raw sql_server_fqdn
terraform plan -detailed-exitcode
```

Exit code 0 means no pending changes, 1 means an error and 2 means changes remain. For a partial apply, keep state and review the [recovery notes](troubleshooting/README.md) before replanning.

## 4. Verify the deployment

1. In **Application Gateway → Backend health**, expect four healthy targets. If probes fail, use **VM scale set → Instances → Run command** to inspect `cloud-init status --long`, `systemctl status nginx` and `curl -i http://localhost/healthz` before drawing conclusions about routing.
2. Run the client checks below. Expect HTTP 200 with the corresponding service name. The lab-only `-k` option skips certificate validation.

```powershell
curl.exe -ki "https://$ip/orders/"
curl.exe -ki "https://$ip/inventory/"
```

3. In **SQL server → Networking**, verify public access is disabled and the private endpoint is approved. On a VM in each pool, substitute the value of `$sql` into `getent ahostsv4 <sql-fqdn>`. Compare the result with the endpoint NIC. On Inventory, run `timeout 5 bash -c 'echo > /dev/tcp/<sql-fqdn>/1433'` and check `echo $?`. Zero means the TCP connection succeeded.
4. In **Log Analytics workspace → Logs**, run the [KQL blocks](queries.kql) individually for the test window. The custom rule was temporary and is absent from Terraform. To repeat the test in this isolated lab, use **WAF policy → Custom rules** to add `BlockTestHeader` with an unused priority, match request header `X-Lab-Test` equal to `blockme` and select Block. Save and wait for the policy update. Run the command below, confirm 403 and look for the named blocked event. Disable the temporary rule, save, wait and repeat for 200. Remove the temporary rule and leave Prevention enabled.

```powershell
curl.exe -ki -H "X-Lab-Test: blockme" "https://$ip/orders/"
```

5. For the optional interruption test, start with four healthy backends. On **one Orders instance only**, run `sudo systemd-run --on-active=5m /usr/bin/systemctl start nginx && sudo systemctl stop nginx`. Confirm one unhealthy target, repeat the Orders request and verify all four recover. If needed, run `sudo systemctl start nginx` on that instance.

## 5. Tear down

From the same `infra` directory with the original state and subscription, check that the plan targets only this lab. Keep the runner IP current for vault operations. Confirm the interactive destroy only after reviewing the resources.

```powershell
terraform plan -destroy
terraform destroy
terraform state list
az group exists --name $rg
```

Expect an empty state list and `false` for the resource group. The original run [destroyed 39 resources](../screenshots/lab%20destroyed.png). Check **Cost Management → Cost analysis** after charges post. Soft-deleted vault objects can remain during retention.
