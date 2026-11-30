# ADR-004 · Nube del portal de trazabilidad

Propuesto por P3 el 29 de noviembre de 2026.

## Contexto

El portal requiere HTTPS público, acceso por VPN al servicio de identidad de HQ-XAL y almacenamiento privado de respaldos. La suscripción Azure for Students ofrece créditos educativos y aplica una política de regiones permitidas.

## Opciones consideradas

| Opción | Operación | Dependencia del proveedor |
|---|---|---|
| Azure for Students con OpenTofu y AzureRM | La VM, la red, Blob y el presupuesto se describen en cuatro archivos `.tf` y se administran desde el nodo de control | Los recursos y el estado usan AzureRM. Debian, contenedores y Ansible conservan una ruta de migración |
| Azure con Bicep | Integración directa con Azure Resource Manager y despliegue sin gestionar estado local de OpenTofu | Las plantillas y la operación dependen de Azure Resource Manager |
| Otro proveedor educativo | Mantiene la posibilidad de usar OpenTofu, pero exige una suscripción y validar cuotas y oferta equivalentes | Hay que sustituir el proveedor, la máquina, la red y el almacenamiento de objetos |

## Decisión

Usar Azure for Students con OpenTofu, Debian 13 y la región `northcentralus`, confirmada en la política de la suscripción. La VM recibe IP privada `10.20.1.10`. Solo HTTP y HTTPS tienen entrada pública en el NSG, y los respaldos van a un contenedor privado de Azure Blob. El plan en esa región devolvió 11 altas, cero cambios y cero eliminaciones. La latencia entre HQ-XAL y el portal queda pendiente de medir después del despliegue por Tailscale.

## Costo estimado y control del gasto

| Componente | Tarifa pública consultada | Aproximación en 24 horas |
|---|---:|---:|
| VM Linux Standard_B2s | 0,0416 USD por hora | 1,00 USD |
| IPv4 pública Standard estática | 0,005 USD por hora | 0,12 USD |
| Disco Standard HDD LRS de 32 GiB | 1,54 USD por mes | 0,05 USD |
| Blob Hot LRS | Aproximadamente 0,02 USD por GB al mes | Según volumen y operaciones |

El subtotal de VM, disco e IP es aproximadamente 1,17 USD por 24 horas o 35,56 USD por 730 horas, más Blob, tráfico y operaciones. La estimación se basa en la tarifa minorista publicada. El presupuesto del grupo es 15 USD mensuales, con avisos de gasto real al 50, 80 y 100 % y de pronóstico al 100 %. Para una demostración se usa una ventana corta y `make nube-down` elimina los recursos al terminar. P1 conserva el estado de la sesión de integración en `hq-xal-ctl01`.

## Evidencia y fuentes

- [Plan real del PR #3](https://github.com/Hoffman99/raiz-e00/pull/3#issuecomment-7265444821)
- [Tarifas minoristas de Azure](https://learn.microsoft.com/en-us/rest/api/cost-management/retail-prices/azure-retail-prices)
- [Imagen oficial de Debian en Azure](https://wiki.debian.org/Cloud/MicrosoftAzure)
- [Presupuestos de Azure Cost Management](https://learn.microsoft.com/en-us/azure/cost-management/tutorial-acm-create-budgets)
