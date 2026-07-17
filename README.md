# azure-database-myssql

Terraform root module that provisions an **Azure Database for MySQL Flexible Server** using the
[Azure Verified Module `Azure/avm-res-dbformysql-flexibleserver`](https://github.com/Azure/terraform-azurerm-avm-res-dbformysql-flexibleserver)
(v0.1.6), with private-only connectivity and per-environment sizing.

It was built to support migrating a self-hosted MariaDB (e.g. an open-source Request Tracker install)
to PaaS while preserving a private, localhost-style network posture.

## What it creates

- **MySQL Flexible Server** with public network access **disabled**.
- A **subnet** in an existing virtual network (AVM virtual network *subnet* submodule) to host the
  private endpoint.
- A **private endpoint** for the server, registered to a private DNS zone
  (`privatelink.mysql.database.azure.com`).
- A **private DNS zone** (created new) plus a **virtual network link** to the existing VNet.
- A generated **administrator password** (never taken from a variable), optionally stored as a
  **Key Vault secret**.
- Optional **databases** and **server parameters** on the server.

### Networking model

This module uses the **private endpoint** approach (public access disabled + PE in a dedicated
subnet). It does **not** use VNet injection (`delegated_subnet_id`); the two are mutually exclusive
for MySQL Flexible Server.

### Resource group placement

- The **MySQL Flexible Server** and its **private endpoint** are deployed into the **virtual
  network's** resource group (derived from `virtual_network_resource_id`).
- The **private DNS zone** is created in the resource group given by
  `private_dns_zone_resource_group_resource_id` (which may be a different resource group).

### Resource naming

All resources share a base name of `mysql-<application_short_name>-<environment>-<location>`
(lowercased), with a resource-type prefix per component (e.g. `snet-`, `pep-`, `asg-`, `nsg-`).
The MySQL server name additionally gets a short random suffix, because the server's FQDN must be
globally unique across Azure.

## Per-environment configuration

Sizing, availability and backups are driven by `var.environment` via a map in `locals.tf`:

| Setting | dev | test | prod |
| --- | --- | --- | --- |
| SKU | `B_Standard_B1ms` (Burstable) | `GP_Standard_D2ds_v4` | `GP_Standard_D2ds_v4` |
| High availability | none | none | `ZoneRedundant` (standby AZ `2`) |
| Primary zone | `1` | `1` | `1` |
| Storage auto-grow | yes | yes | yes |
| IOPS auto-scaling | no | yes | yes |
| Storage size | 20 GB | 128 GB | 128 GB |
| Backup retention | 7 days | 7 days | 35 days |
| Geo-redundant backup | no | no | yes |

> `test` intentionally runs **without** Zone Redundant HA to avoid the cost of a 24/7 standby;
> Zone Redundant HA is reserved for `prod`. Adjust in `locals.tf` if you want `test` to rehearse
> the prod topology.

## Inputs

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `application_short_name` | `string` | yes | Short name used to compose resource names. |
| `environment` | `string` | yes | One of `dev`, `test`, `prod`. |
| `location` | `string` | yes | Azure region. |
| `private_dns_zone_resource_group_resource_id` | `string` | yes | Resource ID of the RG for the new private DNS zone. |
| `virtual_network_resource_id` | `string` | yes | Resource ID of the existing VNet (also hosts the server's RG). |
| `private_endpoint_subnet_address_prefixes` | `list(string)` | yes | CIDR(s) for the new private endpoint subnet. |
| `mysql_version` | `string` | no | MySQL version, pinned. Defaults to `8.0.21`. |
| `databases` | `map(object)` | no | Databases to create (`name`, optional `charset`/`collation`). |
| `server_configuration` | `map(string)` | no | Server parameters. Defaults tuned for large blob imports (`max_allowed_packet`, `character_set_server`). |
| `entra_administrator` | `object` | no | Microsoft Entra ID admin (`login`, `object_id`, optional `tenant_id`/`identity_id`). |
| `log_analytics_workspace_resource_id` | `string` | no | Workspace to send the server's diagnostic logs and metrics to. |
| `administrator_password_wo_version` | `number` | no | Version of the write-only admin password; increment to rotate. Defaults to `1`. |
| `key_vault_resource_id` | `string` | no | Existing Key Vault to store the generated admin password as a secret. |
| `tags` | `map(string)` | no | Tags for all resources. |

## Outputs

| Name | Description |
| --- | --- |
| `mysql_flexible_server_resource_id` | Resource ID of the server. |
| `mysql_flexible_server_name` | Name of the server. |
| `mysql_flexible_server_fqdn` | FQDN of the server (resolves to the private endpoint via the private DNS zone). |
| `administrator_login` | Generated administrator login. |
| `administrator_password` | Generated administrator password (sensitive). |
| `administrator_password_key_vault_secret_id` | Key Vault secret ID for the password, or `null`. |
| `private_endpoint_subnet_resource_id` | Resource ID of the private endpoint subnet. |
| `private_dns_zone_resource_id` | Resource ID of the private DNS zone. |

## Administrator credentials

- The administrator **login** is derived from `application_short_name`; the **password** is
  randomly generated by the module.
- The password is passed to the server as a **write-only** argument (`administrator_password_wo`), so
  it is **not** stored on the server resource in state. Rotate it by incrementing
  `administrator_password_wo_version`.
- If `key_vault_resource_id` is supplied, the password is also written to that vault as secret
  `mysql-<app>-<env>-admin-password` for future reference. The identity running Terraform must have
  permission to set secrets on the vault.
- Optionally set `entra_administrator` to configure a Microsoft Entra ID admin (passwordless admin
  access). Provide `identity_id` (a user-assigned managed identity) for Entra ID authentication to
  function; it is attached to the server automatically.

> Note: the generated password still exists in the `random_password` resource in state, so protect
> state with the remote backend below.

## State

This module is configured for a remote **azurerm** backend (see `terraform.tf`). Supply the storage
details at init, e.g.:

```bash
terraform init \
  -backend-config="resource_group_name=rg-tfstate" \
  -backend-config="storage_account_name=sttfstate" \
  -backend-config="container_name=tfstate" \
  -backend-config="key=azure-database-mysql.tfstate"
```

## Usage

```hcl
terraform init
terraform plan  -var-file=dev.tfvars
terraform apply -var-file=dev.tfvars
```

A ready-to-edit example is provided in [`dev.tfvars`](dev.tfvars). Note that `*.tfvars` is
git-ignored, so real values won't be committed.

## Requirements

- Terraform `>= 1.11, < 2.0` (write-only arguments require 1.11+)
- Providers: `azurerm ~> 4.0`, `azapi ~> 2.4`, `random ~> 3.5`
- Azure credentials with rights to create the resources above (and to set Key Vault secrets if used).