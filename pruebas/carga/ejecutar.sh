#!/usr/bin/env bash
# Ejecutado por make carga desde el nodo de control.
set -euo pipefail
cd "$(dirname "$0")/../.."
if [[ -z ${PORTAL_URL:-} ]]; then
  PORTAL_URL="$(python3 - <<'PY'
from pathlib import Path
from urllib.parse import urlsplit

import yaml

url = yaml.safe_load(Path('inventario/group_vars/all/aplicaciones.yml').read_text())['portal_url']
parsed = urlsplit(url)
if parsed.scheme != 'https' or not parsed.hostname or parsed.hostname.endswith('.example') or '{{' in url:
    raise SystemExit('Falta registrar la URL HTTPS real del portal.')
print(url)
PY
  )"
fi
export PORTAL_URL
resultados=pruebas/carga/resultados
mkdir -p "$resultados"
inicio="$(date -u +%Y%m%dT%H%M%SZ)"
echo "Inicio UTC: $inicio. Portal: $PORTAL_URL"
rc=0
k6 run --summary-export "$resultados/$inicio.json" pruebas/carga/portal.js || rc=$?
echo "Fin UTC: $(date -u +%Y%m%dT%H%M%SZ). Resumen: $resultados/$inicio.json"
exit "$rc"
