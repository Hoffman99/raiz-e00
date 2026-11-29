# aprovisionamiento/nube — Persona 3

Código de OpenTofu para Azure for Students. Lo invoca `make nube-up` / `make nube-down`
(a través de `scripts/tofu.sh`, que corre dentro de hq-xal-ctl01 tras `make azure-login`).

Mientras no exista `main.tf`, el Makefile omite este paso.

Contrato completo en `docs/contratos.md`, sección "Nube". Resumen:

- Variables que recibe (por entorno, nunca en archivo): `tailscale_authkey`, `portal_db_password`,
  `llave_publica_ssh`, `equipo`.
- La VM del portal se llama en OpenTofu `azurerm_linux_virtual_machine.app`
  (la usa `make rebuild HOST=nube-app01`), IP privada fija `10.20.1.10`, y usa `cloud-init.yaml.tftpl`.
- Salidas obligatorias: `portal_url`, `ip_publica`, `storage_account`, `contenedor_respaldos`.
- Estado local (`terraform.tfstate`, ignorado por Git). Etiquetas obligatorias de la Ficha 6.6.
