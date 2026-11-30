# Rendimiento del portal de trazabilidad

## Validación local

Se comprobó el recorrido de k6 contra `GET /salud` del portal en Docker Compose. El endpoint ejecuta una consulta a PostgreSQL. Cada usuario virtual realizó una solicitud y esperó un segundo antes de repetir. La prueba rápida usó tres segundos por nivel, con un presupuesto de p95 inferior a 1 s y errores inferiores al 1 %.

| Usuarios virtuales | Solicitudes | p95 (ms) | Errores |
|---:|---:|---:|---:|
| 1 | 3 | 19,55 | 0 % |
| 5 | 15 | 23,62 | 0 % |
| 10 | 30 | 61,37 | 0 % |
| 20 | 60 | 80,09 | 0 % |
| 40 | 120 | 147,34 | 0 % |

```mermaid
xychart-beta
    title "Latencia p95 de /salud en la prueba local"
    x-axis "Usuarios virtuales" [1, 5, 10, 20, 40]
    y-axis "Milisegundos" 0 --> 160
    bar [19.55, 23.62, 61.37, 80.09, 147.34]
```

Las 228 solicitudes devolvieron HTTP 200. La prueba valida el script y sus umbrales; la duración y la topología local no permiten fijar una capacidad para Azure ni describen la carga de inicio de sesión o captura de lotes.

## Medición en Azure

Portal en `nube-app01` (Standard_B2als_v2, 2 vCPU y 4 GB, northcentralus), detrás de Caddy con HTTPS público. Las pruebas se lanzan con `make carga` desde hq-xal-ctl01 (PC1, Xalapa), así que el tráfico sale por el NAT de VirtualBox e internet hacia Azure. Escenarios de 20 s cada uno, con 1, 5, 10, 20 y 40 usuarios virtuales (VU) contra `/salud`. Umbrales por escenario: p95 < 1 s y errores < 1 %.

### Corrida 2 (2026-11-30 04:54:59–04:56:49 UTC), con Zabbix monitoreando nube-app01

| VU | p95 | Mediana | Errores |
|---|---|---|---|
| 1 | 905 ms | 178 ms | 7.14 % |
| 5 | 692 ms | 156 ms | 2.47 % |
| 10 | 633 ms | 139 ms | 0.00 % |
| 20 | 617 ms | 135 ms | 0.00 % |
| 40 | 594 ms | 137 ms | 0.00 % |

Total: 1301 solicitudes, 11,9 req/s, 3 fallidas (0,23 %); p95 global 618 ms, mediana 137 ms.

Corrida 1 (02:15–02:17 UTC, sin agente en nube-app01): p95 entre 803 y 934 ms de 5 a 40 VU, mediana de 167 a 182 ms, 13 fallidas de 1155 (1,12 %), sin relación con el número de VU.

### Correlación con Zabbix (nube-app01, misma ventana UTC)

| Métrica | Antes de la prueba | Durante la prueba |
|---|---|---|
| `system.cpu.util` | 2,9 % | 4,2 % (máximo) |
| `system.cpu.load[all,avg1]` | 0,1 | 0,1 |

## Línea base de capacidad

- Hasta 40 VU (~12 req/s) no se alcanzó el umbral: la mediana se mantiene en 137–182 ms, y la CPU de la VM apenas sube de 2,9 % a 4,2 %.
- La latencia observada la domina el trayecto de red de la PC1 a Azure (TLS más ida y vuelta a northcentralus), no el servidor. Los errores sueltos no crecen con la carga, lo que apunta también a la red.
- Línea base declarada: **al menos 40 usuarios concurrentes (~12 req/s) con p95 < 1 s**, usando menos del 5 % de CPU. Por la holgura de CPU, el límite real está muy por encima.
- Siguiente medición recomendada: etapas de 80, 160 y 320 VU, y un escenario autenticado que capture lotes (inicio de sesión y escritura en PostgreSQL), con la memoria de la VM en Zabbix.
