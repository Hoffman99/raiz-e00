# Runbook de recuperación

Regla del simulacro: no se configura nada a mano en los servidores. Toda recuperación es con `make`.
RTO medido = lo que imprime `make rebuild HOST=<host>` al terminar.

| Componente | Cómo se detecta la falla | Cómo se reconstruye | RTO objetivo | RTO medido |
|---|---|---|---|---|
| hq-xal-idp01 (DNS, LDAP, Keycloak) | Zabbix: host no disponible; portal no permite iniciar sesión; `dig @10.10.1.20` sin respuesta | `make rebuild HOST=hq-xal-idp01` | 15 min | pendiente |
| hq-xal-gw01 / ben-coa-gw01 / ben-cor-gw01 | Zabbix: todos los hosts de esa sede caen a la vez; `tailscale status` lo muestra offline | `make rebuild HOST=<gw>` | 8 min | pendiente |
| hq-xal-ctl01 | `vagrant ssh hq-xal-ctl01` falla | `make rebuild HOST=hq-xal-ctl01` (vuelve a correr `make control`) | 10 min | pendiente |
| ben-coa-mail01 | P2 | P2 | | |
| ben-coa-nas01 | P2 | P2 | | |
| ben-cor-dc01 | P3 | P3 | | |
| ben-cor-mon01 | P3 | P3 | | |
| nube-app01 | P3/P2 | `make rebuild HOST=nube-app01` | | |

## Notas por componente (P1)

hq-xal-idp01: al reconstruirse, el realm de Keycloak se reimporta desde el repositorio y los usuarios de LDAP se recrean con la misma contraseña de prueba. Los servicios que dependen de él (correo, Zabbix, portal) se reconectan solos; no hace falta reconfigurarlos.

Gateways: la auth key de Tailscale es reutilizable y efímera, así que el gateway nuevo entra solo y sus rutas se aprueban solas por `autoApprovers`. Si la key expiró (máx. 90 días), generar otra y actualizar `secreto_tailscale_authkey`.
