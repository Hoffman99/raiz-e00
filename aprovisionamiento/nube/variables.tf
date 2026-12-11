variable "tailscale_authkey" {
  description = "Llave de Tailscale para unir la VM de Azure a la red del proyecto."
  type        = string
  sensitive   = true
  nullable    = false

  validation {
    condition     = trimspace(var.tailscale_authkey) != ""
    error_message = "Se requiere una llave de Tailscale."
  }
}

variable "portal_db_password" {
  description = "Contraseña de PostgreSQL para el portal de trazabilidad."
  type        = string
  sensitive   = true
  nullable    = false

  validation {
    condition     = trimspace(var.portal_db_password) != ""
    error_message = "Se requiere una contraseña para la base de datos del portal."
  }
}

variable "llave_publica_ssh" {
  description = "Llave pública de Ansible para el usuario raiz de la VM."
  type        = string
  nullable    = false

  validation {
    condition     = trimspace(var.llave_publica_ssh) != ""
    error_message = "Se requiere la llave pública SSH de Ansible."
  }
}

variable "equipo" {
  description = "Identificador del equipo para nombres y etiquetas de Azure, en formato eNN."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^e[0-9]{2}$", var.equipo))
    error_message = "El identificador del equipo debe usar el formato eNN con dos dígitos."
  }
}

# Establecer estos valores en el entorno de OpenTofu una vez conocida la suscripción.
variable "region" {
  description = "Código de la región que permite la política de la suscripción educativa."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]+$", var.region))
    error_message = "Indica el código de la región de Azure, sin espacios."
  }
}

variable "tamano_vm" {
  description = "Tamaño de la VM x64, sujeto a disponibilidad y cuota en la región."
  type        = string
  default     = "Standard_B2s"
  nullable    = false
}

variable "responsable" {
  description = "Matrícula que se registra en la etiqueta responsable de Azure."
  type        = string
  nullable    = false

  validation {
    condition     = trimspace(var.responsable) != ""
    error_message = "Indica una matrícula para la etiqueta responsable."
  }
}

variable "expira" {
  description = "Fecha de expiración del laboratorio, en formato AAAA-MM-DD."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", var.expira)) && can(formatdate("YYYY-MM-DD", "${var.expira}T00:00:00Z"))
    error_message = "Indica una fecha válida con el formato AAAA-MM-DD."
  }
}

variable "presupuesto_mensual" {
  description = "Umbral mensual del grupo de recursos en la moneda de facturación. El valor predeterminado corresponde a 15 USD en la suscripción educativa."
  type        = number
  default     = 15
  nullable    = false

  validation {
    condition     = var.presupuesto_mensual > 0
    error_message = "El presupuesto mensual debe ser mayor que cero."
  }
}

variable "correo_presupuesto" {
  description = "Correo de TI o correo institucional que recibe las notificaciones de Azure Cost Management."
  type        = string
  default     = "rsolis@lab.litoralcafe.mx"
  nullable    = false

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.correo_presupuesto))
    error_message = "Indica un correo válido para las notificaciones del presupuesto."
  }
}

# ---- Modo de red "lan" (sin Tailscale): la VM es un par WireGuard del gateway de Xalapa ----
variable "red_modo" {
  description = "Cómo se une la nube a las sedes: tailscale o lan (WireGuard directo)."
  type        = string
  default     = "tailscale"

  validation {
    condition     = contains(["tailscale", "lan"], var.red_modo)
    error_message = "red_modo debe ser tailscale o lan."
  }
}

variable "wg_privada" {
  description = "Llave privada WireGuard de nube-app01 (solo modo lan)."
  type        = string
  sensitive   = true
  default     = ""
}

variable "wg_publica_hub" {
  description = "Llave pública WireGuard del gateway de Xalapa, el que se conecta a la nube (solo modo lan)."
  type        = string
  default     = ""
}

variable "wg_puerto" {
  description = "Puerto UDP local de WireGuard en la VM de Azure (solo modo lan; no se abre a internet)."
  type        = number
  default     = 51820
}

variable "wst_puerto" {
  description = "Puerto TCP público de wstunnel, que lleva WireGuard dentro de TLS (solo modo lan)."
  type        = number
  default     = 8080
}

variable "wst_version" {
  description = "Versión de wstunnel que descarga la VM."
  type        = string
  default     = "11.1.0"
}

variable "wst_sha256" {
  description = "SHA-256 del paquete linux_amd64 de wstunnel; la VM no lo instala si no coincide."
  type        = string
  default     = ""
}

variable "wst_ruta" {
  description = "Prefijo secreto de la ruta HTTP de wstunnel (solo modo lan)."
  type        = string
  sensitive   = true
  default     = ""
}
