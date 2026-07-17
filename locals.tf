locals {
  # Base name applied to all resources: mysql-<app>-<env>-<location>.
  component_base_name = lower("mysql-${var.application_short_name}-${var.environment}-${var.location}")

  # Resource group (name) of the existing virtual network. The MySQL Flexible Server and its
  # private endpoint are deployed into this resource group.
  vnet_resource_group_name = element(split("/", var.virtual_network_resource_id), 4)

  # Derived resource names.
  mysql_server_name     = "${local.component_base_name}-${random_string.suffix.result}"
  subnet_name           = "snet-${local.component_base_name}"
  private_endpoint_name = "pep-${local.component_base_name}"
  vnet_link_name        = "vnl-${local.component_base_name}"

  # Key Vault secret name that holds the generated administrator password.
  admin_password_secret_name = "${local.component_base_name}-admin-password"

  # Network security resource names.
  application_security_group_name = "asg-${local.component_base_name}"
  network_security_group_name     = "nsg-${local.component_base_name}"

  # Administrator login derived from the application short name (reserved names are avoided by the "admin" suffix).
  administrator_login = "${replace(lower(var.application_short_name), "/[^a-z0-9]/", "")}admin"

  # Private DNS zone required for MySQL Flexible Server private endpoints.
  private_dns_zone_name = "privatelink.mysql.database.azure.com"

  # Per-environment sizing, placement, high availability and backup configuration.
  # - dev uses a Burstable SKU with no high availability.
  # - test uses a General Purpose SKU but no high availability (a 24/7 standby is not worth the
  #   cost for a migration-rehearsal environment).
  # - prod uses a General Purpose SKU with Zone Redundant high availability for BCDR.
  # The primary zone is pinned to "1" so prod's standby (zone "2") lands in a different AZ.
  # Storage auto-grow (autoscale) is enabled in every environment; IOPS auto-scaling is enabled
  # on the General Purpose tiers (test/prod). When io_scaling_enabled is true, iops must not be set.
  environment_config = {
    dev = {
      sku_name                     = "B_Standard_B1ms"
      zone                         = "1"
      high_availability            = null
      backup_retention_days        = 7
      geo_redundant_backup_enabled = false
      storage = {
        auto_grow_enabled  = true
        io_scaling_enabled = false
        size_gb            = 20
      }
    }
    test = {
      sku_name                     = "GP_Standard_D2ds_v4"
      zone                         = "1"
      high_availability            = null
      backup_retention_days        = 7
      geo_redundant_backup_enabled = false
      storage = {
        auto_grow_enabled  = true
        io_scaling_enabled = true
        size_gb            = 128
      }
    }
    prod = {
      sku_name = "GP_Standard_D2ds_v4"
      zone     = "1"
      high_availability = {
        mode                      = "ZoneRedundant"
        standby_availability_zone = "2"
      }
      backup_retention_days        = 35
      geo_redundant_backup_enabled = true
      storage = {
        auto_grow_enabled  = true
        io_scaling_enabled = true
        size_gb            = 128
      }
    }
  }

  # Databases to create on the server, shaped to the module's required schema.
  databases = {
    for key, db in var.databases : key => {
      name      = db.name
      charset   = db.charset
      collation = db.collation
    }
  }

  # Server parameters, shaped to the module's required schema (map of { name, value }).
  server_configuration = {
    for name, value in var.server_configuration : name => {
      name  = name
      value = value
    }
  }

  # Optional Microsoft Entra ID administrator. Tenant defaults to the current tenant.
  entra_administrator = var.entra_administrator == null ? null : {
    login       = var.entra_administrator.login
    object_id   = var.entra_administrator.object_id
    tenant_id   = coalesce(var.entra_administrator.tenant_id, data.azurerm_client_config.current.tenant_id)
    identity_id = var.entra_administrator.identity_id
  }

  # A user-assigned identity is required for Entra ID authentication; attach it when supplied.
  managed_identities = try(var.entra_administrator.identity_id, null) == null ? {} : {
    user_assigned_resource_ids = [var.entra_administrator.identity_id]
  }

  # Optional diagnostic settings routed to a Log Analytics workspace.
  diagnostic_settings = var.log_analytics_workspace_resource_id == null ? {} : {
    to_log_analytics = {
      name                  = "diag-${local.component_base_name}"
      workspace_resource_id = var.log_analytics_workspace_resource_id
      log_groups            = ["allLogs"]
      metric_categories     = ["AllMetrics"]
    }
  }
}
