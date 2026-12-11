# Demostración en vivo

El entregable 7 del PDF (video de la construcción) se sustituye por esta demostración en vivo ante el profesor. Todo se ejecuta desde la PC1, en `raiz-e00/`, con las tres PCs encendidas y unidas por Tailscale o, en la red de la universidad, por el switch en modo LAN (`make modo-red RED=lan`, ver ADR-006). En modo LAN, para abrir Zabbix y Keycloak en el navegador de la PC1 se deja `make acceso` corriendo en otra terminal. Ningún paso se configura a mano en los servidores: todo es con `make`.

## 1. Preparación (30 minutos antes)

1. Encender las VM de las tres PCs: `make lab-up` desde la PC1 (o `vagrant up` en cada PC; en PC2 y PC3, dentro de `C:\raiz`).
2. `make prereq` → `pc2 alcanzable`, `pc3 alcanzable`, `Prerrequisitos OK`.
3. Recrear la nube (se destruyó el 2026-12-08 para no gastar crédito; ver `docs/costos-y-destruccion.md`):
   ```
   make nube-up                     # unos 4 minutos; si la sesión de Azure caducó: make azure-login
   make config LIMIT=nube-app01     # Docker, agente de Zabbix y portal en la VM nueva
   ```
4. Modo Tailscale: `tailscale status` → aparecen `hq-xal-gw01`, `ben-coa-gw01`, `ben-cor-gw01` y `nube-app01`. Modo LAN: `vagrant ssh hq-xal-gw01 -c "sudo wg show"` → saludo reciente con los otros dos gateways y con la nube (Endpoint `127.0.0.1:51821`, vía wstunnel).
5. `make verificar` → los cuatro mensajes de éxito:
   - "Red, DNS, LDAP y Keycloak OK"
   - "Envío SMTP y submission TLS/SASL, recepción IMAPS y firma DKIM verificados"
   - "Active Directory y reenviador DNS verificados en BEN-COR"
   - "Zabbix confirmó 11 agentes activos."
6. Abrir en el navegador (contraseñas en `~/.raiz/secretos.yml`, sin proyectarlas):
   - Zabbix: `http://10.10.49.30` (usuario `Admin`)
   - Portal: `https://raiz-e00-trazabilidad.northcentralus.cloudapp.azure.com`
   - Consola de Keycloak: `http://10.10.1.20:8080/admin` (usuario `admin`)

## 2. Arquitectura (5 min)

Con `docs/arquitectura.md`:

- Cuatro sedes como VM en tres PCs (Debian y dos Windows), en redes internas aisladas.
- Un gateway por PC, sin SNAT entre sedes: por Tailscale (ADR-002) o, si la red lo bloquea, por WireGuard directo en un switch propio con el tramo a Azure dentro de TLS (ADR-006).
- Un solo punto de entrada: `make up` construye todo y `make down` lo destruye.
- Todo es código: usuarios, zonas DNS, realm de SSO, firewall de la nube y presupuesto.

## 3. Estado del sistema (5 min)

| Qué se muestra | Cómo |
| --- | --- |
| Portal con SSO | Abrir el portal, Ingresar, entrar como `imendoza` en Keycloak; vuelve al portal; capturar un lote de Coatepec. Keycloak no está en internet: el portal en Azure lo alcanza por la VPN |
| Monitoreo | Zabbix, Monitoring → Hosts: los 11 en verde, ninguno dado de alta a mano (autorregistro) |
| Correo con DKIM | La salida de `make verificar`; opcional: `dig @10.10.1.20 TXT raiz2026._domainkey.lab.litoralcafe.mx +short` |
| NAS con RAID 5 | `vagrant ssh hq-xal-ctl01 -c "cd /raiz && ANSIBLE_CONFIG=configuracion/ansible.cfg ansible -i inventario/hosts.yml almacenamiento -m command -a 'cat /proc/mdstat'"` → `[4/4] [UUUU]` |
| Secretos fuera del repo | `make escanear-secretos` → `no leaks found` |

## 4. Simulacro de desastre (15 min)

El profesor elige un componente y lo destruye. Procedimiento:

1. **Detectar** en Zabbix: el host pasa a no disponible y llega un correo a `rsolis@lab.litoralcafe.mx`.
2. **Consultar** `docs/runbook.md` en voz alta: cómo se reconstruye y su RTO objetivo.
3. **Reconstruir con código**: `make rebuild HOST=<host>`.
4. **Comprobar**: `make verificar` y Zabbix en verde. El comando imprime "reconstruido en N s": es el RTO real, que se compara con el declarado.

| Si destruye... | Comando | RTO |
| --- | --- | --- |
| hq-xal-idp01 (DNS, LDAP, Keycloak) | `make rebuild HOST=hq-xal-idp01` | 257 s medidos |
| Solo el contenedor de Keycloak | `make config LIMIT=hq-xal-idp01 TAGS=keycloak` | no medido |
| hq-xal-gw01 | `make rebuild HOST=hq-xal-gw01` | 111 s medidos |
| hq-xal-ctl01 | `make rebuild HOST=hq-xal-ctl01` | 187 s medidos |
| ben-coa-mail01 | `make rebuild HOST=ben-coa-mail01` | objetivo 15 min |
| ben-coa-nas01 | `make rebuild HOST=ben-coa-nas01` (el RAID se recrea vacío) | objetivo 20 min |
| ben-cor-mon01 | `make rebuild HOST=ben-cor-mon01` (los agentes se vuelven a registrar solos) | objetivo 15 min |
| ben-cor-dc01 | `make rebuild HOST=ben-cor-dc01` (box pesada y promoción con reinicio) | objetivo 30 min |
| nube-app01 | `make rebuild HOST=nube-app01` (OpenTofu reemplaza solo la VM) | objetivo 20 min |

Si hiciera falta una intervención manual, se declara en voz alta (cuenta como deuda técnica, no invalida la defensa).

Riesgo conocido: `make rebuild` de una VM de PC2 o PC3 pasa por `scripts/remoto.ps1` y no se había ejecutado completo antes de la entrega. Ensayarlo una vez antes de la defensa: `make rebuild HOST=ben-coa-mail01`.

## 5. Preguntas individuales (10 min)

Cada integrante responde sobre código de otra sede. Material de estudio: `docs/equipo/defensa-p1.md` y la guía completa del proyecto.

## 6. Cierre

Al terminar, destruir la nube otra vez y guardar la evidencia (condición de aprobación 3):

```
make nube-down
vagrant ssh hq-xal-ctl01 -c "az resource list --tag proyecto=raiz -o table; az group list --query \"[?starts_with(name,'raiz-')].name\" -o tsv"
```

Ambas consultas deben salir vacías. No borrar `aprovisionamiento/nube/terraform.tfstate` antes: sin él, OpenTofu no sabe qué destruir.
