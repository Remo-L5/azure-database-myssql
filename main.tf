# Random suffix to keep the globally-unique MySQL server name collision-free.
resource "random_string" "suffix" {
  length  = 4
  lower   = true
  upper   = false
  numeric = true
  special = false
}

# Current Azure context (used to default the Entra ID administrator tenant).
data "azurerm_client_config" "current" {}

# Administrator password is generated and never sourced from a variable.
# It is passed to the server as a write-only argument (not stored on the server resource in state).
# Rotate it by incrementing var.administrator_password_wo_version.
resource "random_password" "admin" {
  length           = 24
  min_lower        = 2
  min_upper        = 2
  min_numeric      = 2
  min_special      = 2
  override_special = "!#$%&*()-_=+[]{}"

  keepers = {
    version = var.administrator_password_wo_version
  }
}

# Store the generated administrator password in Key Vault for future reference (optional).
resource "azurerm_key_vault_secret" "admin_password" {
  count = var.key_vault_resource_id != null ? 1 : 0

  name         = local.admin_password_secret_name
  value        = random_password.admin.result
  key_vault_id = var.key_vault_resource_id
  content_type = "MySQL administrator password"
  tags         = var.tags
}

# Application security group the private endpoint's NIC is associated with.
module "application_security_group" {
  source  = "Azure/avm-res-network-applicationsecuritygroup/azurerm"
  version = "0.1.1"

  name                = local.application_security_group_name
  resource_group_name = local.vnet_resource_group_name
  location            = var.location
  tags                = var.tags
}

# Network security group associated with the private endpoint subnet.
module "network_security_group" {
  source  = "Azure/avm-res-network-networksecuritygroup/azurerm"
  version = "0.5.1"

  name                = local.network_security_group_name
  resource_group_name = local.vnet_resource_group_name
  location            = var.location
  tags                = var.tags

  security_rules = {
    allow_mysql_from_vnet = {
      name                                       = "Allow-MySQL-From-VNet"
      access                                     = "Allow"
      direction                                  = "Inbound"
      priority                                   = 100
      protocol                                   = "Tcp"
      source_address_prefix                      = "VirtualNetwork"
      source_port_range                          = "*"
      destination_port_range                     = "3306"
      destination_application_security_group_ids = [module.application_security_group.resource_id]
    }
  }
}

# New subnet in the existing VNet to host the MySQL Flexible Server private endpoint.
module "private_endpoint_subnet" {
  source  = "Azure/avm-res-network-virtualnetwork/azurerm//modules/subnet"
  version = "0.19.0"

  name                              = local.subnet_name
  parent_id                         = var.virtual_network_resource_id
  address_prefixes                  = var.private_endpoint_subnet_address_prefixes
  private_endpoint_network_policies = "Disabled"

  network_security_group = {
    id = module.network_security_group.resource_id
  }
}

# New private link private DNS zone for MySQL, linked to the existing VNet.
module "private_dns_zone" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "0.5.0"

  domain_name = local.private_dns_zone_name
  parent_id   = var.private_dns_zone_resource_group_resource_id

  virtual_network_links = {
    vnet_link = {
      name               = local.vnet_link_name
      virtual_network_id = var.virtual_network_resource_id
    }
  }

  tags = var.tags
}

# MySQL Flexible Server with public access disabled, reached through a private endpoint
# registered in the private DNS zone above.
module "mysql_flexible_server" {
  source  = "Azure/avm-res-dbformysql-flexibleserver/azurerm"
  version = "0.1.6"

  name                = local.mysql_server_name
  resource_group_name = local.vnet_resource_group_name
  location            = var.location

  administrator_login               = local.administrator_login
  administrator_password_wo         = random_password.admin.result
  administrator_password_wo_version = var.administrator_password_wo_version

  # Optional Microsoft Entra ID administrator and the user-assigned identity used for Entra ID auth.
  active_directory_administrator = local.entra_administrator
  managed_identities             = local.managed_identities

  # Pinned MySQL version so the deployment does not drift to a provider default.
  mysql_version = var.mysql_version

  # Public access disabled; connectivity is only through the private endpoint.
  public_network_access = "Disabled"

  # Per-environment SKU, placement and high availability: Burstable/no HA for dev, General Purpose
  # for test (no HA to save cost) and prod (Zone Redundant HA for BCDR). The primary zone is pinned
  # so prod's standby lands in a different availability zone.
  sku_name          = local.environment_config[var.environment].sku_name
  zone              = local.environment_config[var.environment].zone
  high_availability = local.environment_config[var.environment].high_availability

  # Per-environment backups.
  backup_retention_days        = local.environment_config[var.environment].backup_retention_days
  geo_redundant_backup_enabled = local.environment_config[var.environment].geo_redundant_backup_enabled

  # Per-environment storage with auto-grow (autoscale) enabled.
  storage = local.environment_config[var.environment].storage

  # Server parameters (e.g. max_allowed_packet, character_set_server) for the import workload.
  server_configuration = local.server_configuration

  # Optional diagnostic settings routed to a Log Analytics workspace.
  diagnostic_settings = local.diagnostic_settings

  # Databases to create on the server.
  databases = local.databases

  private_endpoints = {
    primary = {
      name                          = local.private_endpoint_name
      subnet_resource_id            = module.private_endpoint_subnet.resource_id
      subresource_name              = "mysqlServer"
      private_dns_zone_resource_ids = [module.private_dns_zone.resource_id]
      application_security_group_associations = {
        primary = module.application_security_group.resource_id
      }
    }
  }

  tags = var.tags
}
