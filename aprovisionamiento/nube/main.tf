data "azurerm_client_config" "actual" {}

locals {
  prefijo = "raiz-${var.equipo}-nube"
  etiquetas = {
    proyecto    = "raiz"
    equipo      = var.equipo
    sitio       = "NUBE"
    responsable = var.responsable
    expira      = var.expira
  }
  # Azure Storage exige un nombre global de hasta 24 caracteres, sin guiones.
  sufijo_storage = substr(sha256(data.azurerm_client_config.actual.subscription_id), 0, 12)
}

resource "azurerm_resource_group" "nube" {
  name     = "${local.prefijo}-rg"
  location = var.region
  tags     = local.etiquetas
}

resource "azurerm_virtual_network" "nube" {
  name                = "${local.prefijo}-vnet"
  resource_group_name = azurerm_resource_group.nube.name
  location            = azurerm_resource_group.nube.location
  address_space       = ["10.20.0.0/16"]
  tags                = local.etiquetas
}

resource "azurerm_subnet" "app" {
  name                 = "${local.prefijo}-subred-app"
  resource_group_name  = azurerm_resource_group.nube.name
  virtual_network_name = azurerm_virtual_network.nube.name
  address_prefixes     = ["10.20.1.0/24"]
}

resource "azurerm_network_security_group" "app" {
  name                = "${local.prefijo}-nsg-app"
  resource_group_name = azurerm_resource_group.nube.name
  location            = azurerm_resource_group.nube.location
  tags                = local.etiquetas

  security_rule {
    name                       = "permitir-web"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["80", "443"]
    source_address_prefix      = "Internet"
    destination_address_prefix = "10.20.1.10"
  }

  # Modo lan: el gateway de Xalapa (detrás del NAT de la universidad) inicia el túnel hacia aquí,
  # WireGuard envuelto en TLS por wstunnel (la universidad bloquea el UDP de WireGuard).
  dynamic "security_rule" {
    for_each = var.red_modo == "lan" ? [1] : []
    content {
      name                       = "permitir-wstunnel"
      priority                   = 110
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = tostring(var.wst_puerto)
      source_address_prefix      = "Internet"
      destination_address_prefix = "10.20.1.10"
    }
  }
}

resource "azurerm_subnet_network_security_group_association" "app" {
  subnet_id                 = azurerm_subnet.app.id
  network_security_group_id = azurerm_network_security_group.app.id
}

resource "azurerm_public_ip" "app" {
  name                = "${local.prefijo}-ip-app"
  resource_group_name = azurerm_resource_group.nube.name
  location            = azurerm_resource_group.nube.location
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = "raiz-${var.equipo}-trazabilidad"
  tags                = local.etiquetas
}

resource "azurerm_network_interface" "app" {
  name                  = "${local.prefijo}-nic-app"
  resource_group_name   = azurerm_resource_group.nube.name
  location              = azurerm_resource_group.nube.location
  ip_forwarding_enabled = true
  tags                  = local.etiquetas

  ip_configuration {
    name                          = "app"
    subnet_id                     = azurerm_subnet.app.id
    private_ip_address_allocation = "Static"
    private_ip_address            = "10.20.1.10"
    public_ip_address_id          = azurerm_public_ip.app.id
  }

  depends_on = [azurerm_subnet_network_security_group_association.app]
}

resource "azurerm_linux_virtual_machine" "app" {
  name                            = "${local.prefijo}-app01"
  computer_name                   = "nube-app01"
  resource_group_name             = azurerm_resource_group.nube.name
  location                        = azurerm_resource_group.nube.location
  size                            = var.tamano_vm
  admin_username                  = "raiz"
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.app.id]
  tags                            = local.etiquetas

  admin_ssh_key {
    username   = "raiz"
    public_key = trimspace(var.llave_publica_ssh)
  }

  custom_data = base64encode(templatefile("${path.module}/cloud-init.yaml.tftpl", {
    tailscale_authkey = var.tailscale_authkey
    llave_publica_ssh = trimspace(var.llave_publica_ssh)
    red_modo          = var.red_modo
    wg_privada        = var.wg_privada
    wg_publica_hub    = var.wg_publica_hub
    wg_puerto         = var.wg_puerto
    wst_puerto        = var.wst_puerto
    wst_version       = var.wst_version
    wst_sha256        = var.wst_sha256
    wst_ruta          = var.wst_ruta
  }))

  os_disk {
    name                 = "${local.prefijo}-disco-app"
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Debian"
    offer     = "debian-13"
    sku       = "13-gen2"
    version   = "latest"
  }
}

resource "azurerm_storage_account" "respaldos" {
  name                            = "raiz${var.equipo}nube${local.sufijo_storage}"
  resource_group_name             = azurerm_resource_group.nube.name
  location                        = azurerm_resource_group.nube.location
  account_kind                    = "StorageV2"
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  allow_nested_items_to_be_public = false
  tags                            = local.etiquetas
}

resource "azurerm_storage_container" "respaldos" {
  name                  = "${local.prefijo}-respaldos"
  storage_account_id    = azurerm_storage_account.respaldos.id
  container_access_type = "private"
}

resource "azurerm_consumption_budget_resource_group" "nube" {
  name              = "${local.prefijo}-presupuesto"
  resource_group_id = azurerm_resource_group.nube.id
  amount            = var.presupuesto_mensual
  time_grain        = "Monthly"

  time_period {
    start_date = "${formatdate("YYYY-MM", timestamp())}-01T00:00:00Z"
  }

  # Conservar la fecha inicial del presupuesto cuando cambia el mes.
  lifecycle {
    ignore_changes = [time_period[0].start_date]
  }

  dynamic "notification" {
    for_each = {
      actual_50        = { porcentaje = 50, tipo = "Actual" }
      actual_80        = { porcentaje = 80, tipo = "Actual" }
      actual_100       = { porcentaje = 100, tipo = "Actual" }
      pronosticado_100 = { porcentaje = 100, tipo = "Forecasted" }
    }

    content {
      enabled        = true
      threshold      = notification.value.porcentaje
      operator       = "GreaterThanOrEqualTo"
      threshold_type = notification.value.tipo
      contact_emails = [var.correo_presupuesto]
    }
  }
}
