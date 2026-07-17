variable "application_short_name" {
  type        = string
  description = "Short name of the application used to compose resource names (e.g. \"orders\"). Lowercase letters and numbers are recommended."

  validation {
    condition     = can(regex("^[a-zA-Z0-9-]{1,20}$", var.application_short_name))
    error_message = "application_short_name must be 1-20 characters and contain only letters, numbers and dashes."
  }
}

variable "environment" {
  type        = string
  description = "The deployment environment. Allowed values are 'dev', 'test' and 'prod'."

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment must be one of 'dev', 'test' or 'prod'."
  }
}

variable "location" {
  type        = string
  description = "Azure region where the MySQL Flexible Server, subnet and private endpoint are deployed."
}

variable "private_dns_zone_resource_group_resource_id" {
  type        = string
  description = "Resource ID of the resource group where the new private link private DNS zone is created. This may differ from the virtual network's resource group."

  validation {
    condition     = can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+$", var.private_dns_zone_resource_group_resource_id))
    error_message = "private_dns_zone_resource_group_resource_id must be a valid resource group resource ID (/subscriptions/<sub>/resourceGroups/<name>)."
  }
}

variable "virtual_network_resource_id" {
  type        = string
  description = "Resource ID of the existing virtual network in which the private endpoint subnet is created and the private DNS zone is linked. The MySQL Flexible Server and private endpoint are deployed into this virtual network's resource group."

  validation {
    condition     = can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\\.Network/virtualNetworks/[^/]+$", var.virtual_network_resource_id))
    error_message = "virtual_network_resource_id must be a valid virtual network resource ID."
  }
}

variable "private_endpoint_subnet_address_prefixes" {
  type        = list(string)
  description = "Address prefix(es) (CIDR) for the new subnet created in the existing virtual network to host the MySQL Flexible Server private endpoint."

  validation {
    condition     = length(var.private_endpoint_subnet_address_prefixes) > 0
    error_message = "At least one address prefix must be supplied for the private endpoint subnet."
  }
}

variable "tags" {
  type        = map(string)
  default     = {}
  description = "Tags to assign to the created resources."
}

variable "databases" {
  type = map(object({
    name      = string
    charset   = optional(string, "utf8mb4")
    collation = optional(string, "utf8mb4_0900_ai_ci")
  }))
  default     = {}
  description = <<-EOT
Map of MySQL databases to create on the Flexible Server. The map key is an arbitrary identifier.

- `name` - (Required) The name of the MySQL database.
- `charset` - (Optional) The charset of the database. Defaults to `utf8mb4`.
- `collation` - (Optional) The collation of the database. Defaults to `utf8mb4_0900_ai_ci`.
EOT
}

variable "mysql_version" {
  type        = string
  default     = "8.0.21"
  description = "The version of the MySQL Flexible Server. Pinned so the deployment does not drift to a provider default."

  validation {
    condition     = contains(["5.7", "8.0.21"], var.mysql_version)
    error_message = "mysql_version must be one of '5.7' or '8.0.21'."
  }
}

variable "server_configuration" {
  type = map(string)
  default = {
    max_allowed_packet   = "1073741824"
    character_set_server = "utf8mb4"
  }
  description = <<-EOT
Map of MySQL server parameters (`azurerm_mysql_flexible_server_configuration`) to set, keyed by parameter name.

Defaults are tuned for importing a large, blob-heavy database:
- `max_allowed_packet` - `1073741824` (1 GiB) so large blob rows do not abort the import.
- `character_set_server` - `utf8mb4`.

Override or extend as needed (e.g. add `sql_mode`). Set to `{}` to apply no custom parameters.
EOT
}

variable "key_vault_resource_id" {
  type        = string
  default     = null
  description = "Optional resource ID of an existing Key Vault. When set, the generated administrator password is stored there as a secret for future reference. The identity running Terraform must have permission to set secrets on the vault."

  validation {
    condition     = var.key_vault_resource_id == null ? true : can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\\.KeyVault/vaults/[^/]+$", var.key_vault_resource_id))
    error_message = "key_vault_resource_id must be a valid Key Vault resource ID."
  }
}

variable "administrator_password_wo_version" {
  type        = number
  default     = 1
  description = "Version of the write-only administrator password. Increment to rotate the generated password (the password is a write-only argument and is not stored on the server resource in state)."
}

variable "entra_administrator" {
  type = object({
    login       = string
    object_id   = string
    tenant_id   = optional(string)
    identity_id = optional(string)
  })
  default     = null
  description = <<-EOT
Optional Microsoft Entra ID (Azure AD) administrator for the MySQL Flexible Server.

- `login` - Display name / UPN of the principal (user, group or service principal).
- `object_id` - The object ID of the principal.
- `tenant_id` - (Optional) Azure tenant ID. Defaults to the current tenant.
- `identity_id` - (Optional) Resource ID of a user-assigned managed identity used for Entra ID
  authentication. Required for Entra ID auth to function; when set it is attached to the server.
EOT
}

variable "log_analytics_workspace_resource_id" {
  type        = string
  default     = null
  description = "Optional resource ID of a Log Analytics workspace. When set, diagnostic settings (all logs and metrics) for the MySQL Flexible Server are sent to it."

  validation {
    condition     = var.log_analytics_workspace_resource_id == null ? true : can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\\.OperationalInsights/workspaces/[^/]+$", var.log_analytics_workspace_resource_id))
    error_message = "log_analytics_workspace_resource_id must be a valid Log Analytics workspace resource ID."
  }
}


