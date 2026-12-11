# RAÍZ como Código · Grupo Litoral Café

Infraestructura completa de Grupo Litoral Café (caso ficticio, UV · FEI · Administración Avanzada de Servicios), construida desde este repositorio con un solo comando. Los nombres, IPs y el directorio siguen la Ficha Maestra del Caso RAÍZ v2.0.

```
make up     # construye todo desde vacío: VM en las 3 PCs + nube + configuración + verificación
make down   # destruye todo, incluida la nube
make help   # lista de objetivos
```

**Para levantarlo en otras PCs desde cero: [`GUIA-PROFESOR.md`](GUIA-PROFESOR.md).**

Estado final (2026-12-11): demostración aprobada en la red de la universidad en modo LAN; la nube se destruyó con `make nube-down` al terminar (`docs/costos-y-destruccion.md`).

## Arquitectura en una línea

Tres PCs físicas (16 GB c/u) hospedan las sedes como VM de VirtualBox creadas por Vagrant. Un gateway Debian por PC une las sedes con Tailscale (WireGuard) y la nube de Azure se une igual. Si la red bloquea Tailscale, el modo LAN (`make modo-red RED=lan`) une las PCs por un switch propio con WireGuard directo y lleva el tramo a Azure dentro de TLS con wstunnel (ADR-006). Ansible configura todo desde `hq-xal-ctl01`, y OpenTofu crea la nube.

| PC | Anfitrión | Sedes | VM | RAM de VM |
|---|---|---|---|---|
| PC1 | Debian 13 | HQ-XAL | hq-xal-gw01, hq-xal-ctl01, hq-xal-idp01 (DNS, LDAP, Keycloak) | ~4.6 GB |
| PC2 | Windows | BEN-COA, BEN-HUA | ben-coa-gw01, ben-coa-mail01, ben-coa-nas01, ben-hua-srv01 | ~3.8 GB |
| PC3 | Windows | BEN-COR | ben-cor-gw01, ben-cor-dc01 (Windows Server 2025), ben-cor-mon01 (Zabbix) | ~6.6 GB |
| Azure | — | NUBE | nube-app01 (portal de trazabilidad) | — |

Detalle de interfaces y responsables: `docs/contratos.md`. Decisiones: `docs/adr/`. Índice de entregables: `docs/entregables.md`. Guion de la demostración en vivo: `docs/demostracion.md`. Construcción paso a paso desde cero: `docs/guia-desde-cero.md`. Red sin Tailscale (modo LAN): `docs/adr/ADR-006-red-universidad.md`.

### Equipo

El proyecto contempla equipos de 4 integrantes con una sede por persona. Nuestro equipo empezó con 4, pero un integrante se dio de baja, así que somos 3 y las 4 sedes más la nube se reparten así: P1 lleva HQ-XAL (más la red, el directorio y la integración), P2 lleva BEN-COA y BEN-HUA, y P3 lleva BEN-COR y la nube. Cada quien puede explicar todo el código; la coordinación del día a día queda en `coordinacion/`.

## Requisitos

- PC1: Debian 13, `sudo bash scripts/bootstrap-pc1.sh` (VirtualBox, Vagrant, Tailscale, gitleaks).
- PC2 y PC3: Windows 10/11, `scripts/bootstrap-windows.ps1` como administrador (VirtualBox, Vagrant, Git, Tailscale, OpenSSH Server).
- Una red de Tailscale con la política `docs/tailscale-acl.hujson` y una auth key reutilizable, efímera, preaprobada y con la etiqueta `tag:raiz`.
- Cuenta de Azure for Students.
- Virtualización habilitada en BIOS (AMD-V) en las 3 PCs.

## Preparación (una sola vez)

En la PC1:
1. `sudo bash scripts/bootstrap-pc1.sh`, cerrar sesión y volver a entrar.
2. `sudo tailscale up --accept-routes`.
3. `make secretos`: crea `~/.raiz/secretos.yml` y la llave del equipo, y copia la pública a `inventario/llave_ansible.pub` (esa sí se sube a Git). Pegar la auth key de Tailscale en `secreto_tailscale_authkey`.
4. Pasar `~/.raiz/` a la Persona 2 y a la Persona 3 por un canal privado (solo la necesitan para desarrollar).
5. Agregar en `~/.ssh/config`:
   ```
   Host pc2
     HostName <nombre-de-la-PC2-en-tailscale>
     User <usuario-de-windows-pc2>
     IdentityFile ~/.raiz/ansible_ed25519
   Host pc3
     HostName <nombre-de-la-PC3-en-tailscale>
     User <usuario-de-windows-pc3>
     IdentityFile ~/.raiz/ansible_ed25519
   ```

En la PC2 y la PC3 (PowerShell como administrador):
```
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\bootstrap-windows.ps1 -Pc pc2 -RepoUrl <url-del-repo> -LlavePublica "<contenido de inventario/llave_ansible.pub>"
```
Iniciar sesión en Tailscale y descargar las boxes (lo indica el script).

## Uso

| Comando | Qué hace |
|---|---|
| `make prereq` | Verifica herramientas, secretos y SSH hacia PC2/PC3 |
| `make up` | Todo desde vacío |
| `make up PCS="pc1 pc2"` | Solo algunas PCs (hito H2) |
| `make azure-login` | `az login` dentro de ctl01 (antes de `nube-up`) |
| `make config LIMIT=correo TAGS=correo` | Reconfigura una parte |
| `make verificar` | Evidencias automáticas de la sección 3 |
| `make idempotencia` | Dos corridas seguidas, exige `changed=0` |
| `make rebuild HOST=ben-coa-mail01` | Simulacro: destruye, reconstruye y mide el tiempo |
| `make acceso` | Abre desde la PC1 las redes de las sedes y la nube (sshuttle) para usar el navegador |
| `make modo-red RED=lan` | Cambia a la red por switch propio (ADR-006) |
| `make escanear-secretos` | gitleaks sobre todo el historial |
| `make down` | Destruye todo (incluida la nube) |

## Variables a definir

- `inventario/group_vars/all/general.yml`: `equipo` (número real, `eNN`).
- `inventario/group_vars/all/aplicaciones.yml`: `portal_url` (lo pone la Persona 3 cuando exista la IP pública).
- Variables de entorno opcionales: `RAIZ_BOX_DEBIAN`, `RAIZ_BOX_WINDOWS`, `RAIZ_SATA`.

## Tiempos esperados

Medidos el 2026-11-29/30 con las VM ya creadas y las boxes descargadas (detalle en `docs/runbook.md`):

| Paso | Tiempo |
|---|---|
| `make config` completo (11 hosts, 3 PCs y nube) | unos 14 min |
| `make idempotencia` (dos corridas) | unos 28 min |
| `make nube-up` (11 recursos en Azure) | unos 4 min |
| `make verificar` | unos 3 min |
| `make rebuild HOST=hq-xal-gw01` | 111 s |
| `make rebuild HOST=hq-xal-ctl01` | 187 s |
| `make rebuild HOST=hq-xal-idp01` | 257 s |
| `make rebuild HOST=ben-hua-srv01` (2026-12-10, modo LAN) | 231 s |
| `make rebuild HOST=nube-app01` (2026-12-10) | 317 s |
| `make rebuild HOST=ben-coa-nas01` (2026-12-10) | 403 s |
| `make rebuild HOST=ben-cor-mon01` (2026-12-10) | 1125 s |

Desde vacío hay que sumar la creación de las VM con Vagrant en las 3 PCs, en paralelo. La primera vez es mucho más lenta: la box de Windows Server 2025 pesa varios GB.

## Secretos

Ningún secreto vive en el repositorio ni en su historial. Todo sale de `~/.raiz/` (ver `docs/contratos.md`, sección 3). El estado de OpenTofu se ignora en Git porque contiene secretos.
