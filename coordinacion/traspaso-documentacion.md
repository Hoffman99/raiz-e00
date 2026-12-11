# Traspaso: documentación completa del proyecto (2026-12-10)

Este archivo lo deja el Claude de P1 para que otro Claude (el de un compañero) termine la
documentación. Contiene todo lo que pasó el 2026-12-10 y lo que hay que escribir. No contiene
secretos: los valores reales viven solo en `~/.raiz/secretos.yml` de la PC1 (fuera del repo).

## 1. Reglas que no se rompen

- Todo en español, claro, sin emojis.
- **Ningún secreto en el repo** (condición de aprobación: `make escanear-secretos` debe dar
  "no leaks found"). Donde haría falta un valor, se escribe el **nombre de la clave** de
  `secretos.yml` (p. ej. `secreto_zabbix_admin`) o `<SECRETO>`.
- No inventar datos. Todo número (tiempos, costos, IPs) sale de este archivo, del código o de
  los documentos ya existentes. Si algo no se sabe, se marca como pendiente.
- Antes de hacer commit: `gitleaks protect --staged --no-banner` y revisar YAML/Markdown.
- Commits pequeños y descriptivos en una rama (`p2/docs` o similar) y luego a `main`.

## 2. Contexto en una página

RAÍZ como Código: infraestructura de 4 sedes de "Grupo Litoral Café" (Xalapa HQ, Coatepec,
Huatusco, Córdoba) + una nube en Azure, todo como código. Un solo punto de entrada: `Makefile`
(`make up` / `make down`). Vagrant + VirtualBox en 3 PCs, Ansible desde el nodo de control
`hq-xal-ctl01`, OpenTofu para Azure. Ver `README.md`, `docs/arquitectura.md`,
`docs/as-built.md`, `docs/runbook.md` y `docs/adr/`.

| PC | Dueño | VMs |
| --- | --- | --- |
| pc1 (Debian 13) | P1 | hq-xal-gw01 10.10.1.1, hq-xal-ctl01 .10, hq-xal-idp01 .20 (Keycloak, BIND, OpenLDAP) |
| pc2 (Windows 11) | P2 | ben-coa-gw01 10.10.17.1/10.10.33.1, ben-coa-mail01 .17.20, ben-coa-nas01 .17.30, ben-hua-srv01 10.10.33.10 (Debian) |
| pc3 (Windows 11) | P3 | ben-cor-gw01 10.10.49.1, ben-cor-dc01 .49.10 (Windows Server 2025, AD), ben-cor-mon01 .49.30 (Zabbix) |
| Azure | P3 | nube-app01 10.20.1.10 (portal Flask + Caddy + PostgreSQL), IP pública estática |

## 3. Qué cambió el 2026-12-10 (en orden; todos los commits están en `main`)

Motivo: la red de la universidad (RIUV) bloquea Tailscale. Se agregó un segundo modo de red,
seleccionable, sin tocar el original.

| Commit | Cambio | Por qué |
| --- | --- | --- |
| c629a6e | Modo `RED=lan`: WireGuard directo entre gateways (`configuracion/roles/gateway/tasks/wireguard.yml`, `templates/wg0.conf.j2`). `make modo-red RED=lan` lo recuerda en `.raiz-red`. Vagrant reenvía UDP 51820 de cada PC a su gateway. `scripts/raiz-red.sh` (copia de `/usr/local/bin/raiz-red` de la PC1) convierte a la PC1 en router del switch | RIUV bloquea el plano de control de Tailscale |
| ecfe137, 99829d7 | Ansible entra a los gateways por el switch: SSH del gateway reenviado al puerto **2522** de cada PC (`inventario/group_vars/gateways.yml`). El 2201 chocaba con los puertos SSH que Vagrant asigna (2200-2250) | El nodo de control no alcanza a los gateways remotos por un túnel que todavía no existe |
| 25cb32a | `ben-cor-dc01` con **1 vCPU** | Tras un reinicio de la PC3, con 2 vCPU el UEFI se congelaba en "DXE_AP" (VirtualBox sobre Hyper-V/NEM): pantalla negra |
| 0a48c00 | Reenviador DNS general de AD → BIND de HQ (10.10.1.20) | La promoción a DC copió como reenviador el router de la casa de P3 (192.168.1.1); fuera de esa red no resolvía internet y no se descargaba el agente de Zabbix |
| 84d22fd, 2f1282c | La nube entra al túnel por el gateway de Xalapa (hub). El WireGuard hacia Azure va **dentro de TLS con wstunnel por TCP 8080** (binario v11.1.0 verificado por SHA-256; ruta HTTP secreta `secreto_wst_ruta`). Regla del NSG de Azure solo en modo lan | Medido en RIUV: pasa el saludo de WireGuard pero sus datos UDP no llegan a Azure, en cualquier puerto (51820 y 443 probados). De TCP solo salen 80, 443 y 8080 (22, 2053, 8443, 9443 bloqueados) |
| d66f1f3 | Rutas del túnel con la IP de sede como origen (`Table = off` + `PostUp ... src <ip>`) | Con rutas automáticas, lo que salía del gateway llevaba la IP del túnel 172.31.77.x y Zabbix no podía responder: 3 agentes inactivos |
| 7e0f3a2 | `make acceso`: sshuttle por hq-xal-gw01 abre desde la PC1 las redes 10.10.1/17/33/49.0/24 y 10.20.1.0/24 (solo TCP; DNS con `dig +tcp`) | En modo lan la PC1 no tiene rutas a las sedes (antes las daba Tailscale) |
| 96b58ba | Rol `base`: si la VM perdió su ruta por defecto, renueva el DHCP de eth0 | Al mover las PCs, dhcpcd de ben-hua-srv01 borró su IP NAT; apt fallaba con un mensaje engañoso ("no longer has a Release file") |
| fe9a168 | Nube: SNAT de los contenedores a 10.20.1.10 por el túnel y ajuste de MSS; `make verificar` ahora prueba que "Ingresar" del portal redirige a Keycloak | El masquerade de Docker usaba 172.31.77.4; Keycloak no respondía y `/ingresar` daba 500 a los 30 s. Antes solo se verificaba `/salud` |

Planos de red del modo lan:
- Switch: 192.168.77.0/24 (PC1 .1 hace DHCP/NAT con `raiz-red`; PC2 .2 y PC3 .3 por reserva de MAC en `/etc/raiz-red.conf`).
- Túnel WireGuard: 172.31.77.0/24 (hq .1, coa .2, cor .3, nube .4), UDP 51820, MTU 1380, keepalive 25.
- Firewall de Windows en PC2/PC3: reglas `raiz-ssh` (TCP 22), `raiz-wireguard` (UDP 51820) y `raiz-ssh-gw` (TCP 2522), solo desde 192.168.77.0/24.

## 4. Resultados medidos el 2026-12-10 (en RIUV, modo lan)

- `make verificar`: todo OK, incluida la prueba nueva de Ingresar. "Zabbix confirmó 11 agentes activos."
- `make idempotencia`: `changed=0` en los 11 hosts.
- `make escanear-secretos`: 149 commits, "no leaks found".
- Reconstrucciones (`make rebuild HOST=...`), destruir + crear + configurar:

| Host | Tiempo | Notas |
| --- | --- | --- |
| ben-hua-srv01 | 231 s | sin fallas |
| nube-app01 | 317 s | VM nueva en Azure, portal y certificado nuevos |
| ben-coa-nas01 | 403 s | RAID 5 + Samba, sin fallas |
| ben-cor-gw01 | ~17 min | RIUV cortó una descarga de apt; se repitió `make config LIMIT=ben-cor-gw01` |
| ben-cor-mon01 | 1125 s | sin fallas |
| hq-xal-idp01 | ~32 min | la descarga de imágenes de Keycloak se trabó; `docker compose pull` aparte y `make config LIMIT=hq-xal-idp01` |
| ben-cor-dc01 | no se probó | por tiempo (promoción de AD tarda 30-40 min) |

- Let's Encrypt: máximo 5 certificados por semana para el mismo nombre; el 2026-12-10/11 se
  usaron 2 (quedan unos 3). Solo crear una VM de nube nueva gasta uno. Un error pasajero de
  Let's Encrypt se resolvió reiniciando el contenedor de Caddy.
- Costo de la nube: ~0.92 USD/día (ver `docs/costos-y-destruccion.md`). Se recreó el 2026-12-10
  y sigue encendida para la demostración; al final: `make nube-down`.

## 5. Qué hay que escribir

### 5.1 Documentos del repo (actualizar con lo de la sección 3 y 4)

- `README.md`: modos de red (`make modo-red RED=lan|tailscale`), `raiz-red`, `make acceso`,
  tabla de tiempos de reconstrucción nueva.
- `docs/adr/ADR-006-red-universidad.md` (nuevo, con `docs/adr/plantilla.md`): contexto RIUV,
  mediciones, opciones evaluadas (hotspot, WireGuard en TLS con wstunnel, túnel SSH, OpenVPN
  TCP), decisión y consecuencias (hub en Xalapa, dependencia de TCP 8080, origen de rutas).
  Agregar en `ADR-002-red-vpn.md` una nota que apunte al ADR-006.
- `docs/arquitectura.md` y `docs/as-built.md`: el modo lan, el túnel 172.31.77.0/24, wstunnel.
  (`scripts/as-built.py` genera parte del as-built: revisar antes de editar a mano.)
- `docs/runbook.md`: procedimientos nuevos (encender `raiz-red`, cambiar de modo, `make acceso`,
  qué hacer si una descarga se corta, si dc01 no arranca, si una VM pierde internet al moverse,
  si el portal da 500 en Ingresar, Let's Encrypt).
- `docs/demostracion.md`: hoy dice "Un gateway por PC en Tailscale": explicar ambos modos y que
  para abrir Zabbix/Keycloak desde la PC1 hace falta `make acceso`.
- `docs/declaracion-ia.md`: registrar el trabajo de IA del 2026-12-10 (P1) y el de este traspaso.

### 5.2 Guía "Construir RAÍZ desde cero" (`docs/guia-desde-cero.md`, nueva)

Petición literal de P1: tan explícita que el equipo pueda tirar todo y rehacer el proyecto desde
cero solo con ella, y entender cada pieza a fondo (el profesor revisa a mucha profundidad).
Debe incluir, como mínimo:

1. Qué se construye y por qué (caso Litoral Café, sedes, servicios, diagrama de red en texto).
2. Requisitos por PC (Debian y Windows): versiones de VirtualBox, Vagrant, Git, Python, OpenSSH
   server en Windows, PowerShell, Azure CLI, gitleaks, sshuttle; cómo instalarlos; RAM/disco.
3. Preparar la red: modo tailscale (cuenta, ACL `docs/tailscale-acl.hujson`, auth key) y modo
   lan (`raiz-red on`, reservas, reglas de firewall de Windows con los comandos exactos).
4. Clonar el repo en cada PC, `.raiz-pc`, `make secretos` (qué genera cada clave de
   `secretos.yml`, sección 6), `make azure-login`, `make modo-red`.
5. Recorrido archivo por archivo: `Makefile` (cada objetivo), `Vagrantfile`, `inventario/`
   (hosts.yml y cada group_vars), `configuracion/site.yml` y **cada rol** (qué hace cada tarea
   importante y por qué), `aprovisionamiento/nube/*.tf` y cloud-init, `scripts/*`, `pruebas/`,
   `contenedores/portal`.
6. Construcción paso a paso con `make up` y también por partes (`lab-up`, `control`,
   `nube-up`, `config`, `verificar`), con la salida esperada de cada paso y cuánto tarda.
7. Cómo comprobar cada servicio a mano (comandos y resultado esperado): DNS, LDAP, Keycloak
   con OTP para el grupo `ti`, correo (SMTP/IMAPS/DKIM), RAID 5 y Samba, AD, Zabbix
   (autorregistro), portal con SSO, VPN y rutas.
8. Operación: `make rebuild`, `make idempotencia`, `make estado`, `make acceso`, `make down`,
   `make nube-down`, costos.
9. Solución de problemas: todos los errores reales de la sección 3 y de la tabla "Problemas
   reales" del documento guía existente (síntoma, causa, arreglo).
10. Glosario (SNAT, MSS/MTU, OIDC/SAML, DKIM, RAID 5, NEM/Hyper-V, idempotencia, etc.).

### 5.3 Usuarios y contraseñas (dónde va cada una)

En el repo, tabla con **servicio, URL/IP, usuario y nombre de la clave** de `secretos.yml`,
nunca el valor. Mapa verificado el 2026-12-10:

| Servicio | Dónde | Usuario | Clave en secretos.yml |
| --- | --- | --- | --- |
| Portal (SSO) | `https://raiz-e00-trazabilidad.northcentralus.cloudapp.azure.com` | usuarios de prueba (abajo) | `secreto_usuarios_prueba` |
| Zabbix | `http://10.10.49.30` | `Admin` | `secreto_zabbix_admin` |
| Consola de Keycloak | `http://10.10.1.20:8080/admin` | `admin` | `secreto_keycloak_admin` |
| Usuarios de prueba (LDAP → Keycloak, correo, AD) | rsolis (grupo ti, pide OTP), imendoza, preyes, turibe (también en AD), lgarcia, tmp-jlopez (expira 2027-02-28) | — | `secreto_usuarios_prueba` |
| Buzón de alertas | `alertas@lab.litoralcafe.mx`, IMAPS 993 / SMTP 587 en 10.10.17.20 | — | `secreto_buzones` |
| Samba (cuenta técnica) | `smb://10.10.17.30` (coatepec, huatusco, cordoba) | `raiz_nas` | `secreto_samba_admin` |
| LDAP admin | `ldap://10.10.1.20` | `cn=admin,dc=litoralcafe,dc=mx` | `secreto_ldap_admin` |
| AD (administrador del dominio) | `10.10.49.10` (RDP) | `LITORAL\Administrator` | `secreto_windows_admin` |
| AD (modo de recuperación DSRM) | solo emergencias | — | `secreto_ad_safemode` |
| Windows (cuenta de la box) | `10.10.49.10` | `LITORAL\vagrant` | `vagrant` (valor de fábrica de la box) |
| VMs Linux del laboratorio | consola o `ssh` | `vagrant` | `vagrant` (fábrica); `sudo` sin clave; root bloqueado |
| nube-app01 | desde ctl01: `ssh -i ~/.ssh/raiz_ansible raiz@10.20.1.10` | `raiz` | sin contraseña, solo llave del equipo |
| Cuentas técnicas de solo lectura (bind) | Keycloak, correo, NAS, Zabbix → LDAP | `cn=<app>,...` | `secreto_ldap_bind_<app>` |
| Otros internos | BD de Keycloak, Zabbix y portal; OIDC del portal y webmail; DKIM; cifrado de respaldos; llaves WireGuard; ruta de wstunnel | — | `secreto_keycloak_db`, `secreto_zabbix_db`, `secreto_portal_db`, `secreto_oidc_*`, `secreto_dkim_privada`, `secreto_respaldo_cifrado`, `secreto_wg_*`, `secreto_wst_ruta` |

Los valores reales los pasa P1 por un canal privado; si el equipo quiere un documento con los
valores, debe quedar **fuera del repo** (p. ej. un documento privado de Claude o una nota local).
Rehacer el proyecto con `make secretos` genera valores nuevos al azar.

## 6. Cómo comprobar lo que escribas

- Cada comando que pongas en la guía debe existir en el `Makefile`/scripts o ser estándar.
- `make escanear-secretos` y `gitleaks protect --staged` limpios antes de cada push.
- Los números deben coincidir con la sección 4 o con los documentos existentes.
