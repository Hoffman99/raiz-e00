#!/usr/bin/env bash
# Envoltura para correr Ansible desde un nodo de control (hq-xal-ctl01 o un gateway en desarrollo).
# Fija ANSIBLE_CONFIG (Ansible ignora ansible.cfg en carpetas compartidas con permisos amplios)
# y carga los secretos desde fuera del repo.
# Uso: bash scripts/ansible.sh [playbook] [argumentos extra de ansible-playbook]
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
export ANSIBLE_CONFIG="$REPO/configuracion/ansible.cfg"
for s in /secretos/secretos.yml "$HOME/.raiz/secretos.yml"; do
  [ -f "$s" ] && SECRETOS="$s" && break
done
: "${SECRETOS:?No encuentro secretos.yml en /secretos ni en ~/.raiz}"
PLAYBOOK="${1:-$REPO/configuracion/site.yml}"; shift || true
# Modo de red (tailscale | lan): lo exporta el Makefile; si no, se lee .raiz-red o queda tailscale.
RED="${RAIZ_RED:-$(cat "$REPO/.raiz-red" 2>/dev/null || echo tailscale)}"
exec ansible-playbook -i "$REPO/inventario/hosts.yml" -e "@$SECRETOS" -e "red_modo=$RED" "$PLAYBOOK" "$@"
