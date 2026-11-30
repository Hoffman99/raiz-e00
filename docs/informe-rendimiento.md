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

Ejecutar `make carga` desde PC1 cuando el portal público y Zabbix estén disponibles. Cada nivel dura 20 s de forma predeterminada. El script registra la ventana UTC y guarda un JSON con el p95 y la tasa de error de cada nivel. Usar la misma ventana para extraer CPU, memoria y tráfico de `nube-app01` en Zabbix. Reportar el primer nivel que incumple el umbral o, si todos pasan, el mayor nivel probado. Si la métrica de Zabbix aún no está disponible, registrar qué dato falta y cuándo se tomó la prueba.

Pendientes los resultados de Azure y la correlación con Zabbix.
