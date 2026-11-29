#!/usr/bin/env python3
"""Consultas rápidas al inventario (sin dependencias externas salvo PyYAML).
  inventario.py pc-de <host>      -> pc1|pc2|pc3|nube
  inventario.py hosts-de <pc>     -> lista de hosts de esa PC
"""
import sys, os
import yaml

RUTA = os.path.join(os.path.dirname(__file__), "..", "inventario", "hosts.yml")

def recolectar(nodo, acc):
    if not isinstance(nodo, dict):
        return acc
    for n, v in (nodo.get("hosts") or {}).items():
        acc.setdefault(n, {}).update(v or {})
    for h in (nodo.get("children") or {}).values():
        recolectar(h, acc)
    return acc

hosts = recolectar(yaml.safe_load(open(RUTA))["all"], {})
cmd, arg = sys.argv[1], sys.argv[2]
if cmd == "pc-de":
    print(hosts[arg]["pc"])
elif cmd == "hosts-de":
    print(" ".join(sorted(h for h, v in hosts.items() if v.get("pc") == arg)))
else:
    sys.exit("comando desconocido")
