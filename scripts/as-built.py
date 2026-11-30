#!/usr/bin/env python3
"""Genera docs/as-built.md a partir del código: inventario, variables y salidas de OpenTofu.

Uso (en hq-xal-ctl01, después de make nube-up):
  cd /raiz/aprovisionamiento/nube && TF_DATA_DIR=$HOME/.cache/raiz-tofu tofu output -json > /tmp/tofu.json
  python3 /raiz/scripts/as-built.py /tmp/tofu.json > /raiz/docs/as-built.md
Sin el JSON de OpenTofu, la sección de nube muestra "sin desplegar".
"""
import datetime
import json
import sys
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parent.parent
INV = yaml.safe_load((REPO / "inventario/hosts.yml").read_text())


def recolectar(nodo, grupo, hosts, grupos):
    for nombre, vars_ in ((nodo or {}).get("hosts") or {}).items():
        hosts.setdefault(nombre, {}).update(vars_ or {})
        grupos.setdefault(nombre, set()).add(grupo)
    for hijo, sub in ((nodo or {}).get("children") or {}).items():
        recolectar(sub, hijo, hosts, grupos)


hosts, grupos = {}, {}
recolectar(INV["all"], "all", hosts, grupos)
gv = {}
for f in sorted((REPO / "inventario/group_vars/all").glob("*.yml")):
    gv.update(yaml.safe_load(f.read_text()) or {})

DUENO = {"pc1": "P1", "pc2": "P2", "pc3": "P3", "nube": "P3 (infra) / P2 (app)"}
SEDE = {"raiz-hq-xal": "HQ-XAL", "raiz-ben-coa": "BEN-COA", "raiz-ben-hua": "BEN-HUA", "raiz-ben-cor": "BEN-COR"}

out = []
p = out.append
p("# Ficha técnica as-built · RAÍZ como Código")
p("")
p(f"Generada por `scripts/as-built.py` el {datetime.date.today().isoformat()} a partir de `inventario/hosts.yml`, "
  "`inventario/group_vars/all/` y las salidas de OpenTofu. No se edita a mano: se vuelve a generar.")
p("")
p(f"Equipo: `{gv.get('equipo')}` · Dominio: `{gv.get('dominio')}` · Zona interna: `{gv.get('zona_interna')}` · "
  f"Correo: `{gv.get('dominio_correo')}`")
p("")
p("## 1. Hosts")
p("")
p("| Host | IP | Sede | PC | SO | RAM (MB) | vCPU | Alias DNS | Grupos | Responsable |")
p("|---|---|---|---|---|---|---|---|---|---|")
for n in sorted(hosts, key=lambda h: (hosts[h].get("pc", "z"), hosts[h].get("ip", ""))):
    h = hosts[n]
    if not h.get("ip"):
        continue
    pc = h.get("pc", "azure")
    sede = SEDE.get(h.get("red"), "NUBE" if pc not in SEDE else "")
    g = ", ".join(sorted(x for x in grupos.get(n, ()) if x != "all" and not x.startswith("sede_")))
    alias = ", ".join(h.get("alias_dns", []) or [])
    p(f"| {n} | {h.get('ip')} | {sede or 'NUBE'} | {pc} | {h.get('so', 'debian')} | {h.get('ram_mb', '—')} | "
      f"{h.get('cpus', '—')} | {alias} | {g} | {DUENO.get(pc, '')} |")
p("")
p("## 2. Red")
p("")
p("| Gateway | Rutas anunciadas en Tailscale |")
p("|---|---|")
for n, h in sorted(hosts.items()):
    if h.get("rutas_anunciadas"):
        p(f"| {n} | {', '.join(h['rutas_anunciadas'])} |")
p("")
p(f"VPN: Tailscale (WireGuard), etiqueta `tag:raiz`, sin SNAT. Red global del laboratorio `{gv.get('red_lab')}`; "
  "política de acceso en `docs/tailscale-acl.hujson`.")
p("")
p("## 3. Servicios")
p("")
p("| Servicio | Host | Punto de acceso |")
p("|---|---|---|")
p(f"| DNS (BIND) | hq-xal-idp01 | {gv.get('dns_servidor')}:53 |")
p(f"| Directorio (OpenLDAP) | hq-xal-idp01 | {gv.get('ldap_url')} · base `{gv.get('ldap_base')}` |")
p(f"| SSO (Keycloak) | hq-xal-idp01 | {gv.get('keycloak_url')} · realm `{gv.get('keycloak_realm')}` |")
p(f"| Correo (Postfix, Dovecot, OpenDKIM) | ben-coa-mail01 | {gv.get('smtp_relay')}:25/587/993 · DKIM `{gv.get('dkim_selector')}` |")
p("| NAS (mdadm RAID 5, Samba) | ben-coa-nas01 | "
  f"\\\\ben-coa-nas01.{gv.get('zona_interna')}\\{gv.get('nas_recurso_smb', 'evidencias')} |")
p("| Active Directory | ben-cor-dc01 | ad.litoralcafe.mx (NetBIOS LITORAL) |")
p(f"| Monitoreo (Zabbix 7.0) | ben-cor-mon01 | servidor {gv.get('zabbix_servidor')}:10051 |")
p(f"| Portal de trazabilidad | nube-app01 | {gv.get('portal_url', '').replace('{{ equipo }}', str(gv.get('equipo')))} |")
p("")
p("## 4. Nube (salidas de OpenTofu)")
p("")
if len(sys.argv) > 1 and Path(sys.argv[1]).is_file():
    salidas = json.loads(Path(sys.argv[1]).read_text() or "{}")
    p("| Salida | Valor |")
    p("|---|---|")
    for k, v in sorted(salidas.items()):
        p(f"| {k} | {'<SECRETO>' if v.get('sensitive') else v.get('value')} |")
else:
    p("Sin desplegar al generar esta ficha (no se recibió el JSON de `tofu output`).")
p("")
p(f"Región: `{gv.get('nube_region', '')}` · Tamaño de VM: `{gv.get('nube_tamano_vm', '')}` · "
  f"Etiqueta `expira`: `{gv.get('nube_expira', '')}`. Etiquetas obligatorias (Ficha 6.6): proyecto, equipo, sitio, "
  "responsable, expira.")
p("")
p("## 5. Secretos")
p("")
p("Ningún secreto está en el repositorio. Viven en `~/.raiz/secretos.yml` y `~/.raiz/ansible_ed25519`; aquí solo "
  "aparecen como `<SECRETO>`.")
print("\n".join(out))
