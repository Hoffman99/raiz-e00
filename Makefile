# Proyecto RAÍZ · punto de entrada único. Se ejecuta en la PC1 (Debian 13).
#
#   make up        construye TODO desde vacío (3 PCs + nube + configuración + verificación)
#   make down      destruye TODO (incluida la nube)
#   make help      lista de objetivos
#
# Requisitos: scripts/bootstrap-pc1.sh en PC1, scripts/bootstrap-windows.ps1 en PC2/PC3,
# secretos en ~/.raiz (make secretos) y Tailscale activo en las 3 PCs.

SHELL      := /bin/bash
.SHELLFLAGS := -ec
.ONESHELL:
.DEFAULT_GOAL := help

# PCS: para H2 se puede usar  make up PCS="pc1 pc2"
# PC2_SSH/PC3_SSH: alias en ~/.ssh/config de la PC1 (ver README)
PCS        ?= pc1 pc2 pc3
PC2_SSH    ?= pc2
PC3_SSH    ?= pc3
RAMA       ?= main
LIMIT      ?=
TAGS       ?=
HOST       ?=
# RED: cómo se unen las sedes. tailscale (por defecto) o lan (WireGuard por el switch de raiz-red).
# Se recuerda con: make modo-red RED=lan   (escribe .raiz-red, ignorado por Git)
RED        ?= $(shell cat .raiz-red 2>/dev/null || echo tailscale)
export RAIZ_PC := pc1
export RAIZ_RED := $(RED)

CTL        := vagrant ssh hq-xal-ctl01 -c
REMOTO      = powershell -NoProfile -ExecutionPolicy Bypass -File C:\raiz\scripts\remoto.ps1 -Rama $(RAMA) -Red $(RED)
SSH_OPTS   := -i $(HOME)/.raiz/ansible_ed25519 -o BatchMode=yes -o ConnectTimeout=10
ts          = date '+%H:%M:%S'

.PHONY: help prereq secretos modo-red acceso up down lab-up lab-down pc1-up pc2-up pc3-up pc1-down pc2-down pc3-down \
        control nube-up nube-down config verificar idempotencia rebuild estado escanear-secretos carga azure-login

help: ## Muestra esta ayuda
	@grep -hE '^[a-zA-Z0-9_-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

prereq: ## Verifica herramientas, secretos y conectividad con PC2/PC3
	@set -e
	for c in vagrant VBoxManage git python3 ssh; do command -v $$c >/dev/null || { echo "Falta $$c"; exit 1; }; done
	echo "Modo de red: $(RED)"
	test -f $(HOME)/.raiz/secretos.yml || { echo "Falta ~/.raiz/secretos.yml (make secretos)"; exit 1; }
	test -f inventario/llave_ansible.pub || { echo "Falta inventario/llave_ansible.pub"; exit 1; }
	if [ "$(RED)" = tailscale ]; then
	  command -v tailscale >/dev/null || { echo "Falta tailscale"; exit 1; }
	  grep -q 'tskey-auth-' $(HOME)/.raiz/secretos.yml && ! grep -q PEGAR_AQUI $(HOME)/.raiz/secretos.yml || { echo "Falta la auth key de Tailscale en secretos.yml"; exit 1; }
	else
	  ip -4 addr | grep -q ' 192.168.77.1/' || { echo "La red local está apagada: raiz-red on"; exit 1; }
	  grep -q '^secreto_wg_hq_xal_gw01:' $(HOME)/.raiz/secretos.yml || { echo "Faltan las llaves WireGuard: make secretos"; exit 1; }
	fi
	for p in $(filter-out pc1,$(PCS)); do
	  h=$$([ $$p = pc2 ] && echo $(PC2_SSH) || echo $(PC3_SSH))
	  ssh $(SSH_OPTS) $$h "echo ok" >/dev/null && echo "$$p alcanzable" || { echo "No alcanzo $$p ($$h) por SSH"; exit 1; }
	done
	echo "Prerrequisitos OK"

# Redes de las sedes y de la nube que se abren desde la PC1 con "make acceso" (solo las /24 en uso,
# para no tocar otras redes 10.10.x que pueda tener la PC).
REDES_ACCESO = 10.10.1.0/24 10.10.17.0/24 10.10.33.0/24 10.10.49.0/24 10.20.1.0/24

acceso: ## Abre desde esta PC las IPs de las sedes y la nube (sshuttle por hq-xal-gw01; Ctrl+C cierra)
	@command -v sshuttle >/dev/null || { echo "Falta sshuttle: sudo apt install sshuttle"; exit 1; }
	@mkdir -p $(HOME)/.cache && vagrant ssh-config hq-xal-gw01 > $(HOME)/.cache/raiz-acceso.ssh
	@echo "Acceso abierto a: $(REDES_ACCESO)  (Ctrl+C para cerrar; pide la clave de sudo)"
	@echo "Solo TCP: para DNS usa dig +tcp @10.10.1.20 ..."
	@sshuttle --ssh-cmd "ssh -F $(HOME)/.cache/raiz-acceso.ssh" -r hq-xal-gw01 $(REDES_ACCESO)

modo-red: ## Fija el modo de red (RED=tailscale|lan) y lo recuerda en .raiz-red
	@case "$(RED)" in tailscale|lan) echo "$(RED)" > .raiz-red; echo "Modo de red: $(RED)";; *) echo "RED debe ser tailscale o lan"; exit 1;; esac

secretos: ## Genera ~/.raiz (secretos y llave del equipo) si no existen
	@bash scripts/generar-secretos.sh

up: prereq lab-up control nube-up config verificar ## Construye todo desde vacío
	@echo "[$$($(ts))] RAÍZ construido."

down: nube-down lab-down ## Destruye todo (nube y laboratorio)
	@echo "[$$($(ts))] RAÍZ destruido."

lab-up: ## Crea las VM en las PCs indicadas en PCS, en paralelo
	@echo "[$$($(ts))] Creando VM en: $(PCS)"
	$(MAKE) --no-print-directory -j3 $(addsuffix -up,$(PCS))

lab-down: ## Destruye las VM de las PCs indicadas en PCS
	@$(MAKE) --no-print-directory -j3 $(addsuffix -down,$(PCS))

pc1-up:
	@vagrant up
pc1-down:
	@vagrant destroy -f
pc2-up:
	@ssh $(SSH_OPTS) $(PC2_SSH) "$(REMOTO) -Accion up"
pc2-down:
	@ssh $(SSH_OPTS) $(PC2_SSH) "$(REMOTO) -Accion down"
pc3-up:
	@ssh $(SSH_OPTS) $(PC3_SSH) "$(REMOTO) -Accion up"
pc3-down:
	@ssh $(SSH_OPTS) $(PC3_SSH) "$(REMOTO) -Accion down"

control: ## Prepara hq-xal-ctl01 (Ansible, OpenTofu, Azure CLI, k6)
	@$(CTL) "sudo bash /raiz/aprovisionamiento/vagrant/preparar-control.sh"

azure-login: ## Inicia sesión en Azure dentro de ctl01 (una vez por VM)
	@$(CTL) "az login --use-device-code"

nube-up: ## Crea los recursos de nube con OpenTofu
	@if [ -f aprovisionamiento/nube/main.tf ]; then $(CTL) "cd /raiz && RAIZ_RED=$(RED) bash scripts/tofu.sh apply"; \
	 else echo "aprovisionamiento/nube aún vacío (Persona 3): se omite"; fi

nube-down: ## Destruye los recursos de nube con OpenTofu (obligatorio al cierre)
	@if [ -f aprovisionamiento/nube/main.tf ]; then $(CTL) "cd /raiz && RAIZ_RED=$(RED) bash scripts/tofu.sh destroy"; fi

config: ## Configura todo con Ansible (LIMIT=host|grupo, TAGS=etiqueta)
	@$(CTL) "cd /raiz && RAIZ_RED=$(RED) bash scripts/ansible.sh configuracion/site.yml $(if $(LIMIT),-l '$(LIMIT)') $(if $(TAGS),-t '$(TAGS)')"

verificar: ## Ejecuta las verificaciones de la sección 3 (evidencias)
	@$(CTL) "cd /raiz && RAIZ_RED=$(RED) bash scripts/ansible.sh pruebas/verificar.yml"

idempotencia: ## Corre la configuración dos veces y exige changed=0 en la segunda
	@$(CTL) "cd /raiz && RAIZ_RED=$(RED) bash scripts/ansible.sh configuracion/site.yml >/dev/null && RAIZ_RED=$(RED) bash scripts/ansible.sh configuracion/site.yml | tee /tmp/idem.log | tail -25 && ! grep -E 'changed=[1-9]' /tmp/idem.log"

rebuild: ## Simulacro: reconstruye un host (HOST=ben-coa-mail01) y mide el tiempo
	@test -n "$(HOST)" || { echo "Uso: make rebuild HOST=<host>"; exit 1; }
	inicio=$$(date +%s); pc=$$(python3 scripts/inventario.py pc-de $(HOST))
	echo "[$$($(ts))] Reconstruyendo $(HOST) en $$pc"
	case $$pc in
	  pc1) vagrant destroy -f $(HOST) && vagrant up $(HOST) ;;
	  pc2) ssh $(SSH_OPTS) $(PC2_SSH) "$(REMOTO) -Accion rebuild -Maquina $(HOST)" ;;
	  pc3) ssh $(SSH_OPTS) $(PC3_SSH) "$(REMOTO) -Accion rebuild -Maquina $(HOST)" ;;
	  nube) $(CTL) "cd /raiz && RAIZ_RED=$(RED) bash scripts/tofu.sh apply -replace=azurerm_linux_virtual_machine.app" ;;
	esac
	if [ "$(HOST)" = hq-xal-ctl01 ]; then $(MAKE) --no-print-directory control; fi
	$(MAKE) --no-print-directory config LIMIT=$(HOST)
	echo "[$$($(ts))] $(HOST) reconstruido en $$(( $$(date +%s) - inicio )) s"

estado: ## Muestra el estado de las VM en las 3 PCs y de Tailscale
	@vagrant status; tailscale status | grep -i raiz || true
	ssh $(SSH_OPTS) $(PC2_SSH) "$(REMOTO) -Accion status" || true
	ssh $(SSH_OPTS) $(PC3_SSH) "$(REMOTO) -Accion status" || true

escanear-secretos: ## Busca secretos en todo el historial de Git (condición de aprobación 2)
	@gitleaks git --redact -v . 2>/dev/null || gitleaks detect --redact -v --source .

carga: ## Prueba de carga contra el portal (Persona 2)
	@$(CTL) "cd /raiz && bash pruebas/carga/ejecutar.sh"
