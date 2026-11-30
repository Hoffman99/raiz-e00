#!/usr/bin/env bash
# Envoltura de OpenTofu para la nube (se ejecuta en hq-xal-ctl01).
# Pasa a OpenTofu, como variables de entorno TF_VAR_*, lo que necesita de los secretos,
# sin escribirlo en ningún archivo del repo. Requiere 'az login' previo.
# Uso: bash scripts/tofu.sh apply|destroy|plan|output
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
for s in /secretos/secretos.yml "$HOME/.raiz/secretos.yml"; do
  [ -f "$s" ] && SECRETOS="$s" && break
done
: "${SECRETOS:?No encuentro secretos.yml}"
leer() { python3 -c "import yaml,sys; print(yaml.safe_load(open('$SECRETOS'))['$1'])"; }
export TF_VAR_tailscale_authkey="$(leer secreto_tailscale_authkey)"
export TF_VAR_portal_db_password="$(leer secreto_portal_db)"
export TF_VAR_llave_publica_ssh="$(cat "$REPO/inventario/llave_ansible.pub")"
export TF_VAR_equipo="$(python3 -c "import yaml; print(yaml.safe_load(open('$REPO/inventario/group_vars/all/general.yml'))['equipo'])")"
# Valores de la nube sin valor por defecto en OpenTofu. Lista cerrada de variables aceptadas:
#   - nube.yml (dueño P3, público): nube_region, nube_expira, nube_tamano_vm, ...
#   - secretos.yml (privado): nube_responsable (matrícula, fuera del repo público)
# Un TF_VAR_* ya definido en el entorno tiene prioridad. Un YAML inválido detiene el script.
NUBE_VARS="$(python3 - "$REPO/inventario/group_vars/all/nube.yml" "$SECRETOS" <<'PY'
import sys, yaml
aceptadas = ("region", "expira", "responsable", "tamano_vm", "presupuesto_mensual", "correo_presupuesto")
valores = {}
for ruta in sys.argv[1:]:
    datos = yaml.safe_load(open(ruta)) or {}
    for nombre in aceptadas:
        v = datos.get("nube_" + nombre)
        if v is None:
            continue
        v = str(v)
        if "\n" in v or "\0" in v:
            sys.exit(f"Valor inválido para nube_{nombre}")
        valores[nombre] = v
for nombre, v in valores.items():
    print(f"{nombre}={v}")
PY
)"
while IFS='=' read -r nombre valor; do
  [ -n "$nombre" ] || continue
  var="TF_VAR_$nombre"
  [ -n "${!var:-}" ] || export "$var=$valor"
done <<< "$NUBE_VARS"
# AzureRM 4.x exige subscription_id; se toma de la sesión de 'az login' (no es secreto, pero no va al repo).
# Asignación separada de export: así set -e sí detiene el script si 'az account show' falla.
if [ -z "${ARM_SUBSCRIPTION_ID:-}" ]; then
  ARM_SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
fi
[ -n "$ARM_SUBSCRIPTION_ID" ] || { echo "No hay suscripción de Azure: ejecuta 'make azure-login'" >&2; exit 1; }
export ARM_SUBSCRIPTION_ID
# La carpeta del repo se monta en ctl01 sin permiso de ejecución (fmode=664): los providers
# van fuera del montaje. El estado (terraform.tfstate) sigue en la carpeta, ignorado por Git.
export TF_DATA_DIR="${TF_DATA_DIR:-$HOME/.cache/raiz-tofu}"
cd "$REPO/aprovisionamiento/nube"
tofu init -input=false >/dev/null
case "${1:-plan}" in
  apply)   tofu apply -auto-approve -input=false ;;
  destroy) tofu destroy -auto-approve -input=false ;;
  *)       tofu "$@" ;;
esac
