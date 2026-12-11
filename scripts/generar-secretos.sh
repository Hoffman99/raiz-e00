#!/usr/bin/env bash
# Genera los secretos del equipo FUERA del repositorio, en ~/.raiz/
#   ~/.raiz/secretos.yml        contraseñas, llaves de cliente OIDC, DKIM, etc.
#   ~/.raiz/ansible_ed25519     llave SSH privada del equipo (Ansible)
# y copia SOLO la llave pública a inventario/llave_ansible.pub (esa sí va al repo).
# Nunca sobrescribe un archivo existente. Lo ejecuta la Persona 1 una sola vez y
# comparte ~/.raiz por un canal privado (no por Git, no por el chat del grupo).
set -euo pipefail
DIR="${RAIZ_SECRETOS:-$HOME/.raiz}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
umask 077
mkdir -p "$DIR"

if [ ! -f "$DIR/ansible_ed25519" ]; then
  ssh-keygen -q -t ed25519 -N "" -C "raiz-ansible" -f "$DIR/ansible_ed25519"
fi
cp "$DIR/ansible_ed25519.pub" "$REPO/inventario/llave_ansible.pub"
chmod 644 "$REPO/inventario/llave_ansible.pub"

# Llave privada de WireGuard (X25519, 32 bytes en base64) para el modo de red "lan".
wg_llave() { openssl genpkey -algorithm X25519 -outform DER | tail -c 32 | base64; }
# Agrega a un secretos.yml existente las llaves WireGuard de los gateways que falten.
agregar_wireguard() {
  for gw in hq_xal_gw01 ben_coa_gw01 ben_cor_gw01 nube_app01; do
    grep -q "^secreto_wg_${gw}:" "$1" || echo "secreto_wg_${gw}: \"$(wg_llave)\"" >> "$1"
  done
  # Prefijo secreto de la ruta HTTP de wstunnel: sin él, el servidor de Azure rechaza la conexión.
  grep -q "^secreto_wst_ruta:" "$1" || echo "secreto_wst_ruta: \"$(openssl rand -hex 16)\"" >> "$1"
}

if [ -f "$DIR/secretos.yml" ]; then
  agregar_wireguard "$DIR/secretos.yml"
  echo "Ya existe $DIR/secretos.yml (solo se agregaron las llaves WireGuard que faltaban)."
  exit 0
fi

r() { openssl rand -base64 32 | tr -dc 'A-Za-z0-9' | head -c "${1:-24}"; }
DKIM="$(openssl genrsa 2048 2>/dev/null | sed 's/^/  /')"

cat > "$DIR/secretos.yml" <<YAML
# Secretos del Proyecto RAÍZ. NO subir a Git. Formato: variables de Ansible.
# Rotar cualquiera que se exponga por accidente (Compromisos éticos, sección 11).

# --- Persona 1: red e identidad ---
secreto_tailscale_authkey: "${TS_AUTHKEY:-PEGAR_AQUI_LA_AUTH_KEY_tskey-auth-...}"
secreto_ldap_admin: "$(r)"
secreto_ldap_bind_keycloak: "$(r)"
secreto_ldap_bind_correo: "$(r)"
secreto_ldap_bind_nas: "$(r)"
secreto_ldap_bind_zabbix: "$(r)"
secreto_usuarios_prueba: "$(r 16)"
secreto_keycloak_admin: "$(r)"
secreto_keycloak_db: "$(r)"
secreto_oidc_portal: "$(r 32)"
secreto_oidc_webmail: "$(r 32)"

# --- Persona 2: correo, almacenamiento, portal ---
secreto_dkim_privada: |
${DKIM}
secreto_buzones: "$(r 16)"
secreto_samba_admin: "$(r)"
secreto_portal_db: "$(r)"
secreto_portal_sesion: "$(r 48)"
secreto_respaldo_cifrado: "$(r 32)"

# --- Persona 3: Windows, monitoreo, nube ---
secreto_windows_admin: "Raiz-$(r 14)!"
secreto_ad_safemode: "Raiz-$(r 14)!"
secreto_zabbix_db: "$(r)"
secreto_zabbix_admin: "$(r)"
YAML
agregar_wireguard "$DIR/secretos.yml"
chmod 600 "$DIR/secretos.yml"
echo "Secretos generados en $DIR."
grep -q PEGAR_AQUI "$DIR/secretos.yml" && echo "Falta pegar la auth key de Tailscale en secreto_tailscale_authkey."
exit 0
