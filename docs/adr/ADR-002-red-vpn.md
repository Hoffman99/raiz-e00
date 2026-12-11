# ADR-002: Red entre sedes y VPN sitio-a-nube

- Estado: aceptado
- Fecha: 2026-11-28
- Responsable (firma): Raúl Nava Soler · <matrícula>

## Contexto
Las sedes viven en tres PCs distintas (Debian y Windows) que pueden estar en redes diferentes, detrás de NAT y sin puertos abiertos (por ejemplo, la red de la facultad el día de la defensa). Además, el portal en Azure debe conectarse de forma segura al laboratorio (Keycloak, respaldos, monitoreo) sin exponer servicios del laboratorio a internet.

## Opciones consideradas
1. Tailscale (WireGuard con coordinación y atravesado de NAT), con un gateway Debian por sede como *subnet router*.
2. WireGuard configurado a mano entre gateways y la VM de Azure.
3. Azure VPN Gateway (IPsec) + un router VPN en el laboratorio.

## Criterios de comparación
| Criterio | Tailscale | WireGuard manual | Azure VPN Gateway |
|---|---|---|---|
| Funciona detrás de NAT sin abrir puertos | Sí | No (necesita un extremo alcanzable) | No (necesita IP pública en el laboratorio) |
| Costo | Plan gratuito (3 usuarios) | Gratis | Cobro por hora aun en el SKU más bajo |
| Cifrado | WireGuard | WireGuard | IPsec |
| Automatizable por código | Sí (auth key etiquetada + autoApprovers) | Sí (llaves por par) | Sí, pero lento de crear/destruir |
| Dependencia de un tercero | Sí (plano de control de Tailscale) | No | Sí (Azure) |

## Decisión
Tailscale. Un gateway Debian por PC (`hq-xal-gw01`, `ben-coa-gw01`, `ben-cor-gw01`) anuncia el /20 de su(s) sede(s), y `nube-app01` anuncia `10.20.1.0/24`. Las rutas se aprueban solas con `autoApprovers` (`docs/tailscale-acl.hujson`). Sin SNAT, para que cada servidor vea la IP real de origen. El direccionamiento de la Ficha (10.10.0.0/16 y 10.20.0.0/16) se conserva sin traslapes.

## Consecuencias aceptadas
- Dependencia del plano de control de Tailscale: si no está disponible, los túneles ya establecidos siguen funcionando, pero no se pueden unir nodos nuevos. Plan B documentado: WireGuard manual entre gateways (mismo direccionamiento).
- La auth key es un secreto con caducidad (máx. 90 días): vive en `secreto_tailscale_authkey` y se rota si se expone.
- MTU de 1280 en el túnel: los gateways ajustan el MSS de TCP.
- Keycloak usa HTTP dentro de la VPN (`sslRequired: none`): el tráfico va cifrado por WireGuard y Keycloak no se publica en internet. El portal público sí usa HTTPS.

## Fuentes consultadas
- Tailscale, subnet routers: https://tailscale.com/kb/1019/subnets
- Tailscale, auto approvers: https://tailscale.com/kb/1337/policy-syntax
- WireGuard: https://www.wireguard.com
- Azure VPN Gateway: https://learn.microsoft.com/azure/vpn-gateway/

## Actualización 2026-12-10

Cuando la red de salida bloquea Tailscale (caso de la red de la universidad) se usa el modo alternativo descrito en `ADR-006-red-universidad.md`, seleccionable con `make modo-red RED=lan`. Este ADR sigue vigente como modo predeterminado.
