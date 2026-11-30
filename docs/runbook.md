# Runbook de recuperación

Regla del simulacro: no se configura nada a mano en los servidores. Toda recuperación es con `make`.
RTO medido = lo que imprime `make rebuild HOST=<host>` al terminar.

| Componente | Cómo se detecta la falla | Cómo se reconstruye | RTO objetivo | RTO medido |
|---|---|---|---|---|
| hq-xal-idp01 (DNS, LDAP, Keycloak) | Zabbix: host no disponible; portal no permite iniciar sesión; `dig @10.10.1.20` sin respuesta | `make rebuild HOST=hq-xal-idp01` | 15 min | 257 s (4 min 17 s), 2026-11-29 |
| hq-xal-gw01 / ben-coa-gw01 / ben-cor-gw01 | Zabbix: todos los hosts de esa sede caen a la vez; `tailscale status` lo muestra offline | `make rebuild HOST=<gw>` | 8 min | hq-xal-gw01: 111 s (1 min 51 s), 2026-11-29 |
| hq-xal-ctl01 | `vagrant ssh hq-xal-ctl01` falla | `make rebuild HOST=hq-xal-ctl01` (vuelve a correr `make control`) | 10 min | 187 s (3 min 7 s), 2026-11-29 |
| ben-coa-mail01 | Falla SMTP 25/587 o IMAPS 993, o la prueba DNS/DKIM en `pruebas/verificar.yml -t correo` | Desde PC1, `make rebuild HOST=ben-coa-mail01` y repetir la prueba de correo | 15 min | Pendiente de simulacro en PC1 |
| ben-coa-nas01 | `/proc/mdstat` muestra miembros faltantes, el RAID no está montado o falla el montaje SMB desde Huatusco | `make config LIMIT=almacenamiento,clientes_nas TAGS=almacenamiento`. Si se pierde la VM, confirmar respaldo antes de `make rebuild HOST=ben-coa-nas01`, restaurar los datos y verificar el montaje | 20 min | Pendiente de reconstrucción con restauración |
| ben-cor-dc01 (AD `ad.litoralcafe.mx`) | Zabbix: agente Windows sin datos; `nslookup ad.litoralcafe.mx 10.10.49.10` sin respuesta; falla `pruebas/verificar.yml -t windows` | `make rebuild HOST=ben-cor-dc01` (Vagrant en PC3 por SSH, luego el bosque, las OU, `turibe`, el reenviador y el montaje SMB por Ansible) | 30 min | por medir en el simulacro |
| ben-cor-mon01 (Zabbix) | La interfaz `http://10.10.49.30` no responde; dejan de llegar las alertas por correo | `make rebuild HOST=ben-cor-mon01` (Compose de Zabbix y configuración por API; los agentes vuelven a registrarse solos por metadatos `raiz`) | 15 min | por medir en el simulacro |
| nube-app01 (portal) | `curl https://raiz-e00-trazabilidad.northcentralus.cloudapp.azure.com/salud` distinto de 200; Zabbix sin datos de nube-app01 | `make rebuild HOST=nube-app01` (`tofu apply -replace` de la VM; cloud-init la une a Tailscale y Ansible despliega el portal) | 20 min | por medir en el simulacro |

## Notas por componente (P1)

hq-xal-idp01: al reconstruirse, el realm de Keycloak se reimporta desde el repositorio y los usuarios de LDAP se recrean con la misma contraseña de prueba. Los servicios que dependen de él (correo, Zabbix, portal) se reconectan solos; no hace falta reconfigurarlos.

Gateways: la auth key de Tailscale es reutilizable y efímera, así que el gateway nuevo entra solo y sus rutas se aprueban solas por `autoApprovers`. Si la key expiró (máx. 90 días), generar otra y actualizar `secreto_tailscale_authkey`.

Mediciones de P1 (2026-11-29, PC1 con 14 GB de RAM, box `bento/debian-13` ya descargada). Después de cada reconstrucción, `make verificar` pasó las pruebas de P1 ("Red, DNS, LDAP y Keycloak OK") y las de correo de P2, sin tocar a mano ningún servidor:
- hq-xal-idp01: el correo de P2 volvió a autenticar contra el LDAP nuevo y la firma DKIM validó contra el DNS nuevo sin reconfigurar `ben-coa-mail01`.
- hq-xal-gw01: el gateway nuevo entra a Tailscale y sus rutas se aprueban solas. Durante unos minutos aparece como `hq-xal-gw01-1`, hasta que Tailscale elimina el nodo efímero anterior; no afecta el enrutamiento.
