# Runbook de recuperación

Regla del simulacro: no se configura nada a mano en los servidores. Toda recuperación es con `make`.
RTO medido = lo que imprime `make rebuild HOST=<host>` al terminar.

| Componente | Cómo se detecta la falla | Cómo se reconstruye | RTO objetivo | RTO medido |
|---|---|---|---|---|
| hq-xal-idp01 (DNS, LDAP, Keycloak) | Zabbix: host no disponible; portal no permite iniciar sesión; `dig @10.10.1.20` sin respuesta | `make rebuild HOST=hq-xal-idp01` | 15 min | 257 s (4 min 17 s), 2026-11-29. El 2026-12-10 (red RIUV, modo LAN): unos 32 min por descarga de imágenes interrumpida |
| hq-xal-gw01 / ben-coa-gw01 / ben-cor-gw01 | Zabbix: todos los hosts de esa sede caen a la vez; `tailscale status` lo muestra offline | `make rebuild HOST=<gw>` | 8 min | hq-xal-gw01: 111 s (1 min 51 s), 2026-11-29. ben-cor-gw01: unos 17 min el 2026-12-10, por descarga apt interrumpida |
| hq-xal-ctl01 | `vagrant ssh hq-xal-ctl01` falla | `make rebuild HOST=hq-xal-ctl01` (vuelve a correr `make control`) | 10 min | 187 s (3 min 7 s), 2026-11-29 |
| ben-coa-mail01 | Falla SMTP 25/587 o IMAPS 993, o la prueba DNS/DKIM en `pruebas/verificar.yml -t correo` | Desde PC1, `make rebuild HOST=ben-coa-mail01` y repetir la prueba de correo | 15 min | Pendiente de simulacro en PC1 |
| ben-coa-nas01 | `/proc/mdstat` muestra miembros faltantes, el RAID no está montado o falla el montaje SMB desde Huatusco | `make config LIMIT=almacenamiento,clientes_nas TAGS=almacenamiento`. Si se pierde la VM, confirmar respaldo antes de `make rebuild HOST=ben-coa-nas01`, restaurar los datos y verificar el montaje | 20 min | 403 s (6 min 43 s), 2026-12-10: RAID 5 y Samba recreados vacíos; la restauración de datos sigue pendiente (no hay respaldo automático, ver nota) |
| ben-hua-srv01 (cliente del NAS) | `findmnt /mnt/raiz-evidencias` vacío; falla la lectura de las plantas en `pruebas/verificar.yml` | `make rebuild HOST=ben-hua-srv01` | 10 min | 231 s (3 min 51 s), 2026-12-10 |
| ben-cor-dc01 (AD `ad.litoralcafe.mx`) | Zabbix: agente Windows sin datos; `nslookup ad.litoralcafe.mx 10.10.49.10` sin respuesta; falla `pruebas/verificar.yml -t windows` | `make rebuild HOST=ben-cor-dc01` (Vagrant en PC3 por SSH, luego el bosque, las OU, `turibe`, el reenviador y el montaje SMB por Ansible) | 30 min | No medido (promoción de AD estimada en 30 a 40 min) |
| ben-cor-mon01 (Zabbix) | La interfaz `http://10.10.49.30` no responde; dejan de llegar las alertas por correo | `make rebuild HOST=ben-cor-mon01` (Compose de Zabbix y configuración por API; los agentes vuelven a registrarse solos por metadatos `raiz`) | 15 min | 1125 s (18 min 45 s), 2026-12-10 |
| nube-app01 (portal) | `curl https://raiz-e00-trazabilidad.northcentralus.cloudapp.azure.com/salud` distinto de 200; Zabbix sin datos de nube-app01 | `make rebuild HOST=nube-app01` (`tofu apply -replace` de la VM; cloud-init la une a Tailscale y Ansible despliega el portal) | 20 min | 317 s (5 min 17 s), 2026-12-10, con VM y certificado nuevos |

## Notas por componente (P1)

hq-xal-idp01: al reconstruirse, el realm de Keycloak se reimporta desde el repositorio y los usuarios de LDAP se recrean con la misma contraseña de prueba. Los servicios que dependen de él (correo, Zabbix, portal) se reconectan solos; no hace falta reconfigurarlos.

Gateways: la auth key de Tailscale es reutilizable y efímera, así que el gateway nuevo entra solo y sus rutas se aprueban solas por `autoApprovers`. Si la key expiró (máx. 90 días), generar otra y actualizar `secreto_tailscale_authkey`.

Mediciones de P1 (2026-11-29, PC1 con 14 GB de RAM, box `bento/debian-13` ya descargada). Después de cada reconstrucción, `make verificar` pasó las pruebas de P1 ("Red, DNS, LDAP y Keycloak OK") y las de correo de P2, sin tocar a mano ningún servidor:
- hq-xal-idp01: el correo de P2 volvió a autenticar contra el LDAP nuevo y la firma DKIM validó contra el DNS nuevo sin reconfigurar `ben-coa-mail01`.
- hq-xal-gw01: el gateway nuevo entra a Tailscale y sus rutas se aprueban solas. Durante unos minutos aparece como `hq-xal-gw01-1`, hasta que Tailscale elimina el nodo efímero anterior; no afecta el enrutamiento.

## Incidentes reales del 2026-12-11 y su solución

Al encender el laboratorio para la revisión final aparecieron tres fallas. Las tres vinieron de que una PC anfitriona se suspendió o de un montaje incompleto, no del código. Quedan como procedimiento.

| Síntoma | Causa | Diagnóstico | Solución |
|---|---|---|---|
| Desde Xalapa no responde nada de Coatepec (10.10.17.x), pero `wg show` muestra handshake reciente y el ping a 172.31.77.2 sí responde | PC2 se suspendió. Al reanudar, la VM ben-coa-gw01 tuvo un salto de reloj y dhcpcd reconfiguró sus interfaces. Al quitar y volver a poner la IP 10.10.17.1, el kernel borró las rutas de `wg0` que la usaban como origen (`src`) | En ben-coa-gw01: `ip route | grep wg0` solo muestra 172.31.77.0/24; `journalctl -b` muestra `time-jumped` | `sudo systemctl restart wg-quick@wg0`, que vuelve a ejecutar los `PostUp` |
| ben-coa-mail01 "running" en VirtualBox, pero sin ARP en su red ni SSH por el puerto NAT | La VM quedó colgada tras la suspensión de PC2 | `ip neigh` en el gateway: `10.10.17.20 FAILED`; `vagrant ssh` no responde | `remoto.ps1 -Accion reload -Maquina ben-coa-mail01` (reinicio sin destruir) |
| `make verificar` falla: "No encuentro secretos.yml en /secretos" | La carpeta compartida `/secretos` de ctl01 no se montó (la VM se encendió por fuera del flujo de Vagrant) | `findmnt -t vboxsf` en ctl01 solo muestra `/raiz` | `vagrant reload hq-xal-ctl01` |
| ben-hua-srv01 sin `/mnt/raiz-evidencias` montado | Arrancó o reanudó antes de que el NAS respondiera | `findmnt /mnt/raiz-evidencias` vacío | `sudo mount /mnt/raiz-evidencias` o `make config LIMIT=ben-hua-srv01 TAGS=almacenamiento` |

Lección para la operación:

- **Ansible no corrige estados que no ve.** `make config TAGS=red` no habría reparado el gateway de Coatepec: `wg0.conf` no había cambiado y el servicio seguía activo. Primero se diagnostica y después se decide si basta Ansible.
- **Suspensión de los anfitriones:** mientras el laboratorio esté encendido, se desactiva la suspensión en las tres PCs.
- **Mejora pendiente en el código:** que el rol `gateway` reponga las rutas cuando cambie la dirección de la interfaz, por ejemplo con un hook de dhcpcd o un servicio que verifique las rutas.

## Datos y respaldos

La configuración no requiere respaldo: se reconstruye desde Git y `~/.raiz/`. Los datos sí lo requieren (BD del portal, buzones, archivos del NAS, historial de Zabbix), y el respaldo automático **no está implementado**: el playbook `80-respaldos.yml` solo muestra un aviso. El destino (contenedor Blob `raiz-e00-nube-respaldos`) y la llave de cifrado (`secreto_respaldo_cifrado`) existían. Es deuda técnica declarada (`docs/guia-desde-cero.md`, 9.5). El RAID 5 del NAS da tolerancia a la falla de un disco, pero no es un respaldo.
