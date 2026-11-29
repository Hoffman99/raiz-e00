#!/usr/bin/env bash
# Prepara la PC1 (Debian 13) como anfitrión y punto de entrada del proyecto.
# Instala VirtualBox, Vagrant, Tailscale, gitleaks y utilidades. Idempotente.
# Uso: sudo bash scripts/bootstrap-pc1.sh
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
USUARIO="${SUDO_USER:-$USER}"
CODENAME="$(. /etc/os-release; echo "$VERSION_CODENAME")"

apt-get update -qq
apt-get install -y -qq curl gnupg ca-certificates git make python3-yaml openssh-client lsb-release >/dev/null

repo_ok() { curl -fsI "$1" >/dev/null 2>&1; }

# VirtualBox (repo de Oracle)
if ! command -v VBoxManage >/dev/null; then
  curl -fsSL https://www.virtualbox.org/download/oracle_vbox_2016.asc | gpg --dearmor -o /usr/share/keyrings/oracle-vbox.gpg
  D="$CODENAME"; repo_ok "https://download.virtualbox.org/virtualbox/debian/dists/$D/Release" || D=bookworm
  echo "deb [arch=amd64 signed-by=/usr/share/keyrings/oracle-vbox.gpg] https://download.virtualbox.org/virtualbox/debian $D contrib" \
    > /etc/apt/sources.list.d/virtualbox.list
  apt-get update -qq
  PKG="$(apt-cache search --names-only '^virtualbox-7\.[0-9]+$' | awk '{print $1}' | sort -V | tail -1)"
  apt-get install -y -qq "linux-headers-$(uname -r)" "$PKG" >/dev/null
  usermod -aG vboxusers "$USUARIO"
fi

# Vagrant (repo de HashiCorp)
if ! command -v vagrant >/dev/null; then
  curl -fsSL https://apt.releases.hashicorp.com/gpg | gpg --dearmor -o /usr/share/keyrings/hashicorp.gpg
  D="$CODENAME"; repo_ok "https://apt.releases.hashicorp.com/dists/$D/Release" || D=bookworm
  echo "deb [signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $D main" \
    > /etc/apt/sources.list.d/hashicorp.list
  apt-get update -qq && apt-get install -y -qq vagrant >/dev/null
fi

# Tailscale
command -v tailscale >/dev/null || curl -fsSL https://tailscale.com/install.sh | sh

# gitleaks (búsqueda de secretos en el historial)
command -v gitleaks >/dev/null || apt-get install -y -qq gitleaks >/dev/null || echo "Aviso: instala gitleaks a mano"

# VirtualBox y KVM no conviven bien: descarga los módulos de KVM si están cargados
if lsmod | grep -q '^kvm'; then
  modprobe -r kvm_amd kvm_intel kvm 2>/dev/null || echo "Aviso: no pude descargar KVM; apaga VMs de libvirt/GNOME Boxes"
fi

echo "pc1" > "$(cd "$(dirname "$0")/.." && pwd)/.raiz-pc"
echo
echo "Listo. Siguientes pasos:"
echo "  1) Cierra sesión y vuelve a entrar (grupo vboxusers)"
echo "  2) sudo tailscale up --accept-routes"
echo "  3) make secretos   y luego   make prereq"
