# Ficha técnica as-built · RAÍZ como Código

Generada por `scripts/as-built.py` el 2026-12-11 a partir de `inventario/hosts.yml`, `inventario/group_vars/all/` y las salidas de OpenTofu. No se edita a mano: se vuelve a generar.

Equipo: `e00` · Dominio: `litoralcafe.mx` · Zona interna: `int.litoralcafe.mx` · Correo: `lab.litoralcafe.mx`

## 1. Hosts

| Host | IP | Sede | PC | SO | RAM (MB) | vCPU | Alias DNS | Grupos | Responsable |
|---|---|---|---|---|---|---|---|---|---|
| nube-app01 | 10.20.1.10 | NUBE | nube | debian | — | — | trazabilidad | nube, portal | P3 (infra) / P2 (app) |
| hq-xal-gw01 | 10.10.1.1 | HQ-XAL | pc1 | debian | 512 | 1 |  | gateways | P1 |
| hq-xal-ctl01 | 10.10.1.10 | HQ-XAL | pc1 | debian | 1024 | 1 |  | control | P1 |
| hq-xal-idp01 | 10.10.1.20 | HQ-XAL | pc1 | debian | 3072 | 2 | hq-xal-ldap01, hq-xal-dns01, sso | identidad | P1 |
| ben-coa-gw01 | 10.10.17.1 | BEN-COA | pc2 | debian | 512 | 1 |  | gateways | P2 |
| ben-coa-mail01 | 10.10.17.20 | BEN-COA | pc2 | debian | 1536 | 1 | mail | correo | P2 |
| ben-coa-nas01 | 10.10.17.30 | BEN-COA | pc2 | debian | 1024 | 1 |  | almacenamiento | P2 |
| ben-hua-srv01 | 10.10.33.10 | BEN-HUA | pc2 | debian | 768 | 1 |  | clientes_nas, linux | P2 |
| ben-cor-gw01 | 10.10.49.1 | BEN-COR | pc3 | debian | 512 | 1 |  | gateways | P3 |
| ben-cor-dc01 | 10.10.49.10 | BEN-COR | pc3 | windows | 3584 | 1 |  | clientes_nas, windows | P3 |
| ben-cor-mon01 | 10.10.49.30 | BEN-COR | pc3 | debian | 2560 | 2 | monitoreo | monitoreo | P3 |

## 2. Red

| Gateway | Rutas anunciadas en Tailscale |
|---|---|
| ben-coa-gw01 | 10.10.16.0/20, 10.10.32.0/20 |
| ben-cor-gw01 | 10.10.48.0/20 |
| hq-xal-gw01 | 10.10.0.0/20, 10.10.240.0/20 |
| nube-app01 | 10.20.1.0/24 |

VPN: Tailscale (WireGuard), etiqueta `tag:raiz`, sin SNAT. Red global del laboratorio `10.0.0.0/8`; política de acceso en `docs/tailscale-acl.hujson`.

## 3. Servicios

| Servicio | Host | Punto de acceso |
|---|---|---|
| DNS (BIND) | hq-xal-idp01 | 10.10.1.20:53 |
| Directorio (OpenLDAP) | hq-xal-idp01 | ldap://10.10.1.20:389 · base `dc=litoralcafe,dc=mx` |
| SSO (Keycloak) | hq-xal-idp01 | http://10.10.1.20:8080 · realm `litoralcafe` |
| Correo (Postfix, Dovecot, OpenDKIM) | ben-coa-mail01 | 10.10.17.20:25/587/993 · DKIM `raiz2026` |
| NAS (mdadm RAID 5, Samba) | ben-coa-nas01 | \\ben-coa-nas01.int.litoralcafe.mx\evidencias |
| Active Directory | ben-cor-dc01 | ad.litoralcafe.mx (NetBIOS LITORAL) |
| Monitoreo (Zabbix 7.0) | ben-cor-mon01 | servidor 10.10.49.30:10051 |
| Portal de trazabilidad | nube-app01 | https://raiz-e00-trazabilidad.northcentralus.cloudapp.azure.com |

## 4. Nube (salidas de OpenTofu)

| Salida | Valor |
|---|---|
| contenedor_respaldos | raiz-e00-nube-respaldos |
| ip_publica | 64.236.163.240 |
| portal_url | https://raiz-e00-trazabilidad.northcentralus.cloudapp.azure.com |
| storage_account | raize00nube6e54cf6876f6 |

Región: `northcentralus` · Tamaño de VM: `Standard_B2als_v2` · Etiqueta `expira`: `2026-11-30`. Etiquetas obligatorias (Ficha 6.6): proyecto, equipo, sitio, responsable, expira.

## 5. Secretos

Ningún secreto está en el repositorio. Viven en `~/.raiz/secretos.yml` y `~/.raiz/ansible_ed25519`; aquí solo aparecen como `<SECRETO>`.
