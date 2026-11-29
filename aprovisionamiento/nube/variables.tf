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
