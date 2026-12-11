# Costos y destrucción de la nube

Entregable 8 y condición de aprobación 3: la nube se destruyó con el propio código (`make nube-down`) dos veces: el 2026-12-08, tras 9 días y 21 horas encendida (9,08 USD), y el 2026-12-11, al terminar la demostración final (0,59 USD preliminar). Total aproximado: 9,67 USD, dentro del presupuesto de 15 USD al mes.

## Qué existía

Creada con `make nube-up` el 2026-11-29 (OpenTofu, `aprovisionamiento/nube/`), en la suscripción Azure for Students, región `northcentralus`. Consulta del 2026-12-08 21:33 UTC, antes de destruir:

```
$ az resource list --tag proyecto=raiz -o table
Nombre                   Tipo                                     Region          Equipo    Sitio    Expira
-----------------------  ---------------------------------------  --------------  --------  -------  ----------
raiz-e00-nube-disco-app  Microsoft.Compute/disks                  northcentralus  e00       NUBE     2026-11-30
raiz-e00-nube-app01      Microsoft.Compute/virtualMachines        northcentralus  e00       NUBE     2026-11-30
raiz-e00-nube-nic-app    Microsoft.Network/networkInterfaces      northcentralus  e00       NUBE     2026-11-30
raiz-e00-nube-nsg-app    Microsoft.Network/networkSecurityGroups  northcentralus  e00       NUBE     2026-11-30
raiz-e00-nube-ip-app     Microsoft.Network/publicIPAddresses      northcentralus  e00       NUBE     2026-11-30
raiz-e00-nube-vnet       Microsoft.Network/virtualNetworks        northcentralus  e00       NUBE     2026-11-30
raize00nube6e54cf6876f6  Microsoft.Storage/storageAccounts        northcentralus  e00       NUBE     2026-11-30
```

La consulta lista los recursos con etiqueta. OpenTofu administraba 11 en total: además de estos 7, el grupo de recursos, la subred, la asociación del NSG con la subred, el contenedor de respaldos y el presupuesto. Todos llevaban las etiquetas obligatorias de la Ficha 6.6 (`proyecto`, `equipo`, `sitio`, `responsable`, `expira`).

## Costo real

Consulta a Azure Cost Management del grupo `raiz-e00-nube-rg`, costo real del 2026-11-29 al 2026-12-08:

| Servicio | Costo (USD) |
| --- | --- |
| Virtual Machines (Standard_B2als_v2 y su disco) | 7,63 |
| Virtual Network (incluye la IP pública estática) | 1,02 |
| Storage (cuenta de respaldos) | 0,42 |
| Bandwidth | 0,00 |
| **Total** | **9,08** |

- Unos 0,92 USD al día, por debajo de la estimación de 1,17 USD al día de `docs/adr/ADR-004-nube.md`, que suponía la `Standard_B2s`.
- El presupuesto `raiz-e00-nube-presupuesto` (15 USD al mes, avisos al 50, 80 y 100 % del gasto real y al 100 % del pronosticado) no llegó al 100 %.
- Azure registra el consumo con algunas horas de retraso: las últimas horas antes de la destrucción pueden sumar unos centavos más al total final.

Consulta usada (dentro de hq-xal-ctl01, con la sesión de `make azure-login`):

```
az rest --method post \
  --url "https://management.azure.com/subscriptions/<id>/resourceGroups/raiz-e00-nube-rg/providers/Microsoft.CostManagement/query?api-version=2023-03-01" \
  --body '{"type":"ActualCost","timeframe":"Custom","timePeriod":{"from":"2026-11-29T00:00:00Z","to":"2026-12-08T23:59:59Z"},
           "dataset":{"granularity":"None","aggregation":{"total":{"name":"Cost","function":"Sum"}},
                      "grouping":[{"type":"Dimension","name":"ServiceName"}]}}'
```

## Destrucción

```
$ make nube-down
inicio 21:33:55 UTC
Destroy complete! Resources: 11 destroyed.
fin 21:37:42 UTC
```

3 minutos 47 segundos. Evidencia de que no quedó nada (2026-12-08 21:37 UTC):

```
$ az resource list --tag proyecto=raiz -o table
(0 recursos)

$ az group list --query "[?starts_with(name,'raiz-')].name" -o tsv
(0 grupos)

$ curl https://raiz-e00-trazabilidad.northcentralus.cloudapp.azure.com/salud
(sin respuesta: el nombre ya no existe)
```

El estado de OpenTofu (`aprovisionamiento/nube/terraform.tfstate`, fuera de Git) quedó con 0 recursos.

## Segundo despliegue: demostración final (10 y 11 de diciembre)

Para la demostración en la universidad la nube se volvió a crear con el mismo código (`make nube-up`, modo de red `lan`, ver ADR-006) el 2026-12-10. Durante ese periodo se midió la reconstrucción de la VM (`make rebuild HOST=nube-app01`, 317 s). Tras aprobar la revisión, P1 la destruyó con `make nube-down` el 2026-12-11:

- Inicio: 11:03:50 CST (17:03:50 UTC), según el historial de la terminal de PC1.
- Fin: 11:06:57 CST, última escritura del estado de OpenTofu, que quedó con 0 recursos (la copia previa, `terraform.tfstate.backup`, tenía 12).
- Duración: unos 3 minutos.

Evidencia de que no quedó nada (2026-12-11 11:09 CST, dentro de hq-xal-ctl01):

```
$ az resource list --tag proyecto=raiz --query "[].name" -o tsv
(sin resultados)

$ az group list --query "[?starts_with(name,'raiz-')].name" -o tsv
(sin resultados)

$ curl -s -o /dev/null -w '%{http_code}' https://raiz-e00-trazabilidad.northcentralus.cloudapp.azure.com/salud
000   (el nombre ya no responde)
```

Costo real de este periodo, misma consulta de Cost Management con granularidad diaria y filtro por `raiz-e00-nube-rg` (consulta del 2026-12-11 11:12 CST):

| Día (UTC) | Costo (USD) |
| --- | --- |
| 2026-12-10 | 0,04 |
| 2026-12-11 | 0,55 |
| **Subtotal** | **0,59** |

Azure registra el consumo con horas de retraso, así que el último día puede subir unos centavos.

## Costo total del proyecto

| Periodo | Costo (USD) |
| --- | --- |
| 2026-11-29 a 2026-12-08 | 9,08 |
| 2026-12-10 a 2026-12-11 | 0,59 (preliminar) |
| **Total** | **9,67 aproximadamente**, dentro del presupuesto de 15 USD al mes |

## Volver a crearla

La nube se vuelve a crear igual con `make azure-login`, `make nube-up` (unos 4 minutos) y `make config LIMIT=hq-xal-gw01,nube-app01`. El nombre DNS del portal depende de `equipo` (`raiz-<equipo>-trazabilidad`): quien la recree en otra suscripción debe usar otro valor de `equipo` si ese nombre sigue ocupado. Cada creación pide un certificado nuevo a Let's Encrypt (ver `docs/guia-desde-cero.md`, 11.4).
