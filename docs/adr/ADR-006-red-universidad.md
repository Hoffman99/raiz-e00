# ADR-006: Red entre sedes cuando la red de salida bloquea Tailscale

- Estado: aceptado (complementa a ADR-002, no lo reemplaza)
- Fecha: 2026-12-10
- Responsable (firma): P1

## Contexto

La demostración se hace en la red de la universidad (RIUV). Mediciones del 2026-12-10 desde la PC1:

| Prueba | Resultado |
| --- | --- |
| Tailscale | Sin acceso a `controlplane.tailscale.com`: el modo de ADR-002 no arranca |
| WireGuard UDP hacia Azure, puertos 51820 y 443 | Pasa el primer saludo; los datos salen de la PC1 y no llegan a Azure (captura en ambos extremos) |
| TCP de salida | 80, 443 y 8080 permitidos; 22, 2053, 8443 y 9443 bloqueados |

Las tres PCs pueden unirse con un switch propio, cuyo tráfico no pasa por RIUV. El problema es solo el tramo hacia Azure.

## Opciones consideradas (mínimo dos)

1. Hotspot del celular solo para la PC1. Sin cambios de código; depende de datos móviles el día de la demostración.
2. WireGuard directo entre gateways por el switch, y hacia Azure WireGuard dentro de TLS con wstunnel (TCP 8080).
3. Túnel SSH por el 443 que reenvía puertos sueltos (Keycloak, Zabbix). Deja de ser una red sitio a sitio y rompe "mismas IPs, sin SNAT".
4. OpenVPN sobre TCP 443. Reemplaza la VPN de la nube y es fácil de reconocer por un filtro.

## Criterios de comparación

Funcionar en RIUV, conservar el diseño de ADR-002 (mismas IPs y rutas, sin SNAT entre sedes), no depender de servicios de terceros, poder elegirse sin tocar el código del modo original, y verificarse con `make verificar`.

## Decisión

Opción 2, seleccionable con `make modo-red RED=lan` (el modo `tailscale` sigue como predeterminado):

- Switch 192.168.77.0/24 administrado por `scripts/raiz-red.sh` en la PC1.
- Túnel WireGuard 172.31.77.0/24 entre gateways (UDP 51820 reenviado por VirtualBox); Ansible entra a los gateways por TCP 2522 de cada PC.
- La nube es par solo del gateway de Xalapa, que inicia la conexión; Coatepec y Córdoba llegan a la nube por Xalapa.
- Tramo a Azure dentro de TLS con wstunnel v11.1.0 (binario verificado por SHA-256, prefijo de ruta secreto, servidor restringido a `127.0.0.1:51820`). Regla TCP 8080 en el NSG solo en este modo.
- Rutas del túnel con la IP de sede como origen y, en la nube, SNAT de los contenedores a 10.20.1.10.

La opción 1 queda como respaldo documentado.

## Consecuencias aceptadas

- El acceso de la nube depende de que la red permita TCP 8080 de salida y del gateway de Xalapa (punto único para el tramo a la nube).
- Un componente más (wstunnel) en el gateway hub y en la VM de Azure.
- La PC1 no recibe rutas a las sedes: el acceso desde su navegador se hace con `make acceso` (sshuttle, solo TCP).
- El uso de un túnel TLS en una red institucional debe estar autorizado por el profesor o el área de redes.
- Medido el 2026-12-10 en RIUV: `make verificar` completo, `make idempotencia` con `changed=0` en 11 hosts y reconstrucciones de 6 hosts (detalle en `docs/guia-desde-cero.md`, 14.2).

## Fuentes consultadas

- WireGuard: https://www.wireguard.com
- wstunnel: https://github.com/erebe/wstunnel
- wg-quick(8), opciones `Table` y `PostUp`: https://man7.org/linux/man-pages/man8/wg-quick.8.html
- sshuttle: https://sshuttle.readthedocs.io
