# Tablero de tareas

Solo COORD edita este archivo. Estados: pendiente, en curso, bloqueada, en revisión, hecha.
Última actualización: 2026-11-30 05:20 UTC (COORD). Integración completa.

## Estado de integración (2026-11-30 05:20 UTC, COORD)

Todo el código está en `main` (d8c06c9). Desde hq-xal-ctl01, sobre las 11 máquinas de las 3 PCs y la nube:
- `make prereq`: pc2 y pc3 alcanzables.
- `make config`: failed=0.
- `make idempotencia`: segunda corrida con changed=0 en los 11 hosts.
- `make verificar`: red, DNS, LDAP, Keycloak, correo con DKIM, NAS, AD de BEN-COR y "Zabbix confirmó 11 agentes activos".
- `make escanear-secretos`: 136 commits, sin hallazgos.
- Portal: https://raiz-e00-trazabilidad.northcentralus.cloudapp.azure.com/salud → 200, con SSO de imendoza verificado.

Pendiente (manual): video, `make nube-down` con evidencia, coevaluación, y que P3 confirme qué IA usó en su fila de `docs/declaracion-ia.md`.

## Plan para la entrega del 2026-11-30 (H3)

Condiciones de aprobación (sin ellas no se evalúa): (1) un solo punto de entrada (`make up`), (2) cero secretos en el historial (`make escanear-secretos`), (3) nube destruida con el propio código y su evidencia (`make nube-down`).

Prioridad 1 (hoy):
- Nube: hace falta una suscripción activa. Si P3 no la tiene, Raúl activa Azure for Students con su correo UV y hace `make azure-login` en hq-xal-ctl01; P3 sigue como dueño del código (P3-03).
- Fusionar PRs pendientes: #6, #8, #9, #10 (revisa P3), #7 (corrige P2), #3 (aprueba P2).
- P3-04 Windows y P3-05 Zabbix: el tablero con todos los hosts es la evidencia del video.
- P2-05 portal (SSO en la nube): es lo primero que se muestra en "Estado del sistema".

Prioridad 2 (entregables):
- Diagrama de arquitectura: P1 (`docs/arquitectura.md`).
- ADR (mínimo 4): 001 y 002 existen (P1); faltan 003/004 (P3) y 005 (P2).
- Runbook con RTO medido: P1 midiendo los suyos ahora; P2 y P3, los suyos con `make rebuild`.
- As-built (P3), informe de rendimiento (P2), declaración de IA (todos), evidencia de costos y destrucción (P3).
- Video sin cortes de `make up` hasta Zabbix en verde: al final, con todo integrado (P1).

Prioridad 3 (si da tiempo): respaldos a Blob (P2-06), carga (P2-07), SAML de Zabbix.

## Persona 1 (HQ-XAL, red, DNS, directorio, SSO, integración)

| ID | Tarea | Responsable | Estado | Depende de | Notas |
|---|---|---|---|---|---|
| P1-01 | Red de Tailscale: ACL `docs/tailscale-acl.hujson`, invitar a P2 y P3, auth key (reutilizable, efímera, preaprobada, `tag:raiz`) | P1 | hecha | — | ACL con `tag:raiz` y auth key etiquetada; hq-xal-gw01 unido |
| P1-02 | Repo privado en GitHub, colaboradores P2 y P3, proteger `main` | P1 | hecha | — | Repo público. Sin protección de main por decisión de Raúl (regla por acuerdo, COORD vigila). Colaboradores: western1258 (P3) y kevinmaar (P2) |
| P1-03 | `sudo bash scripts/bootstrap-pc1.sh`, reentrar, `sudo tailscale up --accept-routes` | P1 | hecha | — | Bootstrap hecho. accept-routes activo y KVM descargado |
| P1-04 | `make secretos` (pegar auth key), commit de `inventario/llave_ansible.pub` | P1 | hecha | P1-01, P1-03 | PR #1 fusionado (aprobó P3). Auth key ya en secretos.yml |
| P1-05 | Pasar `~/.raiz/` a P2 y P3 por canal privado | P1 | hecha | P1-04 | P2 y P3 confirman .raiz en Windows |
| P1-06 | `vagrant up` (PC1) y `make control` | P1 | hecha | P1-03, P1-09 | |
| P1-07 | `make config LIMIT=hq-xal-gw01,hq-xal-idp01` y `make verificar` (DNS, LDAP, Keycloak) | P1 | hecha | P1-06 | PR #2 (5 correcciones). `make verificar`: Red, DNS, LDAP y Keycloak OK; 2a corrida changed=0. PR #2 fusionado (aprobó P3) |
| P1-08 | `~/.ssh/config` con alias pc2/pc3 y `make prereq` | P1 | en curso | P2-01, P3-01 | pc2 OK (`make prereq PCS="pc1 pc2"`). Falta el usuario Windows de P3 y cuál nodo es (western o western-1) |
| P1-09 | Validar boxes `bento/debian-13` y `gusztavvargadr/windows-server-2025-standard` | P1 | hecha | P1-03 | bento/debian-13 v202510.26.0 OK. La de Windows la valida P3 al descargarla |
| P1-10 | Nombre del controlador SATA de la box Debian (`RAIZ_SATA`) | P1 | hecha | P1-09 | "SATA Controller" (AHCI, 14 puertos): el valor por defecto sirve |
| P1-11 | Import del realm de Keycloak 26 con OTP condicional | P1 | hecha | P1-07 | Realm importa con `keycloak_mfa_admins: true`; token de prueba OK. Falta probar OTP con un usuario `ti` a mano. Tras rebuild de idp01, todo se reconecta solo |
| P1-12 | Idempotencia de `ldap_attrs` con `olcAccess` | P1 | hecha | P1-07 | 2a corrida changed=0 |
| P1-13 | Rutas Tailscale sin SNAT de ida y vuelta (ping desde ctl01 a 10.10.17.20 y 10.10.49.30) | P1 | hecha | P1-07, P2-02, P3-02 | PR #6 (ACL limitada a puertos del contrato, aplicada y probada: permitido y bloqueado OK), #8 (rutas tras ifup). HQ↔mail01 OK; falta nas01 y hua-srv01 |
| P1-14 | Definir número real de equipo `eNN` en `general.yml` | P1 | bloqueada | — | Se mantiene `e00` hasta que asignen número (2026-11-30) |
| P1-15 | Revisar PR de P2 (revisión cruzada) | P1 / COORD | en curso | — | #5 aprobado; #7 con cambios pedidos |
| P1-16 | Integración: `make up`, `make idempotencia`, `make escanear-secretos` | P1 | hecha | todas | Al final del día |
| P1-17 | Filas de P1 en `docs/runbook.md` y `docs/declaracion-ia.md` | P1 | hecha | P1-07 | PR #10 (declaración de IA y equipo de 3). RTO medidos: idp01 257 s, ctl01 187 s, gw01 111 s |

## Persona 2 (BEN-COA + BEN-HUA, correo, NAS, portal, respaldos, carga)

| ID | Tarea | Responsable | Estado | Depende de | Notas |
|---|---|---|---|---|---|
| P2-01 | `scripts/bootstrap-windows.ps1 -Pc pc2 ...` y entrar a Tailscale | P2 | hecha | P1-01, P1-02 | Tailscale: `asus-tuf-gaming` |
| P2-02 | `vagrant box add bento/debian-13`, `vagrant up` y `preparar-control.sh minimo` en `ben-coa-gw01` | P2 | hecha | P2-01, P1-05 | |
| P2-03 | Correo (`30-correo.yml`): Postfix, Dovecot con LDAP (`bind-correo`), OpenDKIM `raiz2026`, relay 10/8 y 100.64/10, buzón `alertas@`, bloque P2 de `verificar.yml` | P2 | hecha | P2-02, P1-07 | PR #5 (borrador): revisado por COORD; fusionado; verificado desde ctl01 (changed=0, verificar -t p2 OK) |
| P2-04 | NAS (`40-almacenamiento.yml`): mdadm sobre sdb–sde, Samba por área, `calidad-exportacion` solo lectura, montaje desde `ben-hua-srv01`, `almacenamiento.yml` | P2 | hecha | P2-02, P1-10 | PR #7 (borrador): PR #7 fusionado (write list, initramfs+nofail, FQDN, probado con reload). Montaje Windows lo hace P3-04. Desbloquea P3-04 (montaje Windows) |
| P2-05 | Portal (`contenedores/portal/`, `70-portal.yml`): Flask/FastAPI + PostgreSQL, OIDC, `/salud`, Caddy 443 | P2 | hecha | P1-07, P3-03 | PR #12 fusionado. HTTPS público y SSO de imendoza verificados |
| P2-06 | Respaldos (`80-respaldos.yml`): restic al NAS y a Azure Blob, timer, restauración probada | P2 | pendiente | P2-04, P2-05, P3-03 | Rama `p2/respaldos` |
| P2-07 | Carga (`pruebas/carga/`): k6 `portal.js`, `ejecutar.sh`, `docs/informe-rendimiento.md` | P2 | hecha | P2-05, P3-05 | |
| P2-08 | `docs/adr/ADR-005-contenedores.md`, filas en `runbook.md` y `declaracion-ia.md` | P2 | hecha | P2-03 | PR #13 fusionado; falta RTO medido de mail01 y nas01 |
| P2-09 | Revisar PR de P3 (revisión cruzada) | P2 | en curso | — | PR #3 revisado (validate OK); aprueba cuando salga de borrador |

## Persona 3 (BEN-COR + nube, Windows, Zabbix)

| ID | Tarea | Responsable | Estado | Depende de | Notas |
|---|---|---|---|---|---|
| P3-01 | `scripts/bootstrap-windows.ps1 -Pc pc3 ...`, Tailscale, descargar boxes Debian 13 y Windows Server 2025 | P3 | hecha | P1-01, P1-02 | Tailscale: `western-1`. La box de Windows pesa varios GB: empezar ya |
| P3-02 | `vagrant up` y `preparar-control.sh` (completo) en `ben-cor-gw01` | P3 | en curso | P3-01, P1-05 | |
| P3-03 | Nube OpenTofu (`aprovisionamiento/nube/*.tf`): VNet, VM `app` 10.20.1.10, NSG 80/443, storage + contenedor, etiquetas, salidas; `portal_url` en `aplicaciones.yml` | P3 | hecha | P3-02 | PR #3 (borrador): versions.tf y variables.tf OK. main.tf y outputs.tf OK según contrato. PR #4 fusionado; Azure activa (northcentralus), plan 11 to add. Nube creada con make nube-up (B2als_v2 por falta de B2s). nube-app01 en Tailscale. PR #22 con valores. Presupuesto 15 USD/mes; expira=2026-11-30. Aprueba P2. Se puede escribir antes de P3-02. Desbloquea P2-05 y P2-06 |
| P3-04 | Windows (`50-windows.yml`): bosque `ad.litoralcafe.mx`, NetBIOS `LITORAL`, OU por sede, `turibe`, reenviador condicional, montaje SMB | P3 | hecha | P3-02, P2-04 (solo el montaje) | Rama `p3/windows` |
| P3-05 | Zabbix (`60-monitoreo.yml`): 7.0 LTS en Docker, API (autorregistro, medio de correo, acción), rol `zabbix_agente`, SAML con Keycloak | P3 | hecha | P3-02, P1-07, P2-03 (relay) | Rama `p3/zabbix` |
| P3-06 | `ADR-003-aprovisionamiento.md`, `ADR-004-nube.md`, `docs/as-built.md`, evidencia de costos y destrucción, filas en `runbook.md` y `declaracion-ia.md` | P3 | hecha | P3-03 | |
| P3-07 | Revisar PR de P1 (revisión cruzada) | P3 | en curso | — | #1 y #2 aprobados. Pendiente #4 |
