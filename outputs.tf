output "mysql_flexible_server_resource_id" {
  description = "The resource ID of the MySQL Flexible Server."
  value       = module.mysql_flexible_server.resource_id
}

output "mysql_flexible_server_name" {
  description = "The name of the MySQL Flexible Server."
  value       = module.mysql_flexible_server.resource_name
}

output "mysql_flexible_server_fqdn" {
  description = "The FQDN of the MySQL Flexible Server (resolves to the private endpoint via the private DNS zone)."
  value       = "${module.mysql_flexible_server.resource_name}.mysql.database.azure.com"
}

output "administrator_login" {
  description = "The administrator login of the MySQL Flexible Server."
  value       = local.administrator_login
}

output "administrator_password" {
  description = "The generated administrator password of the MySQL Flexible Server."
  value       = random_password.admin.result
  sensitive   = true
}

output "administrator_password_key_vault_secret_id" {
  description = "The Key Vault secret ID holding the administrator password, or null if no Key Vault was provided."
  value       = try(azurerm_key_vault_secret.admin_password[0].id, null)
}

output "private_endpoint_subnet_resource_id" {
  description = "The resource ID of the subnet created for the private endpoint."
  value       = module.private_endpoint_subnet.resource_id
}

output "private_dns_zone_resource_id" {
  description = "The resource ID of the private link private DNS zone."
  value       = module.private_dns_zone.resource_id
}

output "application_security_group_resource_id" {
  description = "The resource ID of the application security group associated with the private endpoint."
  value       = module.application_security_group.resource_id
}

output "network_security_group_resource_id" {
  description = "The resource ID of the network security group associated with the private endpoint subnet."
  value       = module.network_security_group.resource_id
}
