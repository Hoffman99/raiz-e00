#!/usr/bin/env bash
# Prepara un nodo de control (hq-xal-ctl01, o un gateway para desarrollo local).
# Instala Ansible, colecciones, OpenTofu, Azure CLI y k6. Idempotente.
# Uso dentro de la VM:  sudo bash /raiz/aprovisionamiento/vagrant/preparar-control.sh [minimo]
#   minimo = solo Ansible (para usar un gateway como nodo de control de desarrollo)
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
MODO="${1:-completo}"

apt-get update -qq
apt-get install -y -qq ansible python3-winrm python3-ldap python3-requests python3-jmespath \
  git make jq curl gnupg ca-certificates unzip sshpass yamllint ldap-utils dnsutils iputils-ping >/dev/null

# OpenTofu (repositorio oficial)
if [ "$MODO" = completo ] && ! command -v tofu >/dev/null; then
  curl -fsSL https://get.opentofu.org/install-opentofu.sh -o /tmp/install-opentofu.sh
  bash /tmp/install-opentofu.sh --install-method deb >/dev/null
fi

# Azure CLI (repositorio oficial de Microsoft; usa bookworm si aún no hay paquete para trixie)
if [ "$MODO" = completo ] && ! command -v az >/dev/null; then
  curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor -o /usr/share/keyrings/microsoft.gpg
  echo "deb [arch=amd64 signed-by=/usr/share/keyrings/microsoft.gpg] https://packages.microsoft.com/repos/azure-cli/ bookworm main" \
    > /etc/apt/sources.list.d/azure-cli.list
  apt-get update -qq && apt-get install -y -qq azure-cli >/dev/null
fi

# k6 para pruebas de carga
if [ "$MODO" = completo ] && ! command -v k6 >/dev/null; then
  curl -fsSL https://dl.k6.io/key.gpg | gpg --dearmor -o /usr/share/keyrings/k6.gpg
  echo "deb [signed-by=/usr/share/keyrings/k6.gpg] https://dl.k6.io/deb stable main" > /etc/apt/sources.list.d/k6.list
  apt-get update -qq && apt-get install -y -qq k6 >/dev/null
fi

# Llave privada del equipo (viene de /secretos, fuera del repo) con permisos correctos
U=vagrant
if [ -f /secretos/ansible_ed25519 ]; then
  install -m 600 -o $U -g $U /secretos/ansible_ed25519 /home/$U/.ssh/raiz_ansible
elif [ -f /home/$U/.raiz/ansible_ed25519 ]; then
  install -m 600 -o $U -g $U /home/$U/.raiz/ansible_ed25519 /home/$U/.ssh/raiz_ansible
fi

sudo -u $U ansible-galaxy collection install -r /raiz/configuracion/requirements.yml >/dev/null
echo "Nodo de control listo ($MODO): $(ansible --version | head -1)"
