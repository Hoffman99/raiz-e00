# Runbook de recuperación

Regla del simulacro: no se configura nada a mano en los servidores. Toda recuperación es con `make`.
RTO medido = lo que imprime `make rebuild HOST=<host>` al terminar.

| Componente | Cómo se detecta la falla | Cómo se reconstruye | RTO objetivo | RTO medido |
|---|---|---|---|---|
| hq-xal-idp01 (DNS, LDAP, Keycloak) | Zabbix: host no disponible; portal no permite iniciar sesión; `dig @10.10.1.20` sin respuesta | `make rebuild HOST=hq-xal-idp01` | 15 min | 257 s (4 min 17 s), 2026-11-29 |
| hq-xal-gw01 / ben-coa-gw01 / ben-cor-gw01 | Zabbix: todos los hosts de esa sede caen a la vez; `tailscale status` lo muestra offline | `make rebuild HOST=<gw>` | 8 min | hq-xal-gw01: 111 s (1 min 51 s), 2026-11-29 |
| hq-xal-ctl01 | `vagrant ssh hq-xal-ctl01` falla | `make rebuild HOST=hq-xal-ctl01` (vuelve a correr `make control`) | 10 min | 187 s (3 min 7 s), 2026-11-29 |
| ben-coa-mail01 | P2 | P2 | | |
| ben-coa-nas01 | P2 | P2 | | |
| ben-cor-dc01 | P3 | P3 | | |
| ben-cor-mon01 | P3 | P3 | | |
| nube-app01 | P3/P2 | `make rebuild HOST=nube-app01` | | |

## Notas por componente (P1)

hq-xal-idp01: al reconstruirse, el realm de Keycloak se reimporta desde el repositorio y los usuarios de LDAP se recrean con la misma contraseña de prueba. Los servicios que dependen de él (correo, Zabbix, portal) se reconectan solos; no hace falta reconfigurarlos.

Gateways: la auth key de Tailscale es reutilizable y efímera, así que el gateway nuevo entra solo y sus rutas se aprueban solas por `autoApprovers`. Si la key expiró (máx. 90 días), generar otra y actualizar `secreto_tailscale_authkey`.

Mediciones de P1 (2026-11-29, PC1 con 14 GB de RAM, box `bento/debian-13` ya descargada). Después de cada reconstrucción, `make verificar` pasó las pruebas de P1 ("Red, DNS, LDAP y Keycloak OK") y las de correo de P2, sin tocar a mano ningún servidor:
- hq-xal-idp01: el correo de P2 volvió a autenticar contra el LDAP nuevo y la firma DKIM validó contra el DNS nuevo sin reconfigurar `ben-coa-mail01`.
- hq-xal-gw01: el gateway nuevo entra a Tailscale y sus rutas se aprueban solas. Durante unos minutos aparece como `hq-xal-gw01-1`, hasta que Tailscale elimina el nodo efímero anterior; no afecta el enrutamiento.
