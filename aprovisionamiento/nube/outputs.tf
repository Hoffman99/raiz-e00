output "portal_url" {
  description = "URL HTTPS que configura P2 en el portal y P1 en Keycloak."
  value       = "https://${azurerm_public_ip.app.fqdn}"
}

output "ip_publica" {
  description = "Dirección IPv4 pública estática del portal."
  value       = azurerm_public_ip.app.ip_address
}

output "storage_account" {
  description = "Nombre de la cuenta de Azure Storage para los respaldos."
  value       = azurerm_storage_account.respaldos.name
}

output "contenedor_respaldos" {
  description = "Nombre del contenedor privado de Azure Blob para P2."
  value       = azurerm_storage_container.respaldos.name
}
