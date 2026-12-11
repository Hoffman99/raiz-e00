# Entregables finales

Dónde está cada entregable de la sección 7 del PDF del proyecto y las condiciones de aprobación.

## Condiciones de aprobación

| Condición | Cómo se cumple | Evidencia |
| --- | --- | --- |
| 1. Único punto de entrada que construye todo desde vacío | `Makefile`: `make up` / `make down` | `README.md`, `docs/demostracion.md` |
| 2. Ningún secreto en el repositorio ni en su historial | Secretos en `~/.raiz/`, `no_log`, `.gitignore`; `make escanear-secretos` (gitleaks) | `make escanear-secretos` sin hallazgos en todo el historial (última corrida: 2026-12-11) |
| 3. Recursos de nube destruidos con el propio código | `make nube-down` (OpenTofu) | `docs/costos-y-destruccion.md` (destrucciones del 2026-12-08 y del 2026-12-11) |

## Entregables

| # | Entregable | Archivo |
| --- | --- | --- |
| 1 | README reproducible: requisitos, variables, creación, destrucción y tiempos | `README.md` y `GUIA-PROFESOR.md` (levantar todo en otras PCs) |
| 2 | Diagrama de arquitectura (lógico y de red) | `docs/arquitectura.md` |
| 3 | ADR por capa (mínimo cuatro) | `docs/adr/ADR-001` a `ADR-006` |
| 4 | Ficha técnica as-built generada desde el código | `docs/as-built.md` (generada por `scripts/as-built.py`) |
| 5 | Informe de rendimiento con línea base y correlación con el monitoreo | `docs/informe-rendimiento.md` |
| 6 | Runbook de recuperación con RTO medido | `docs/runbook.md` |
| 7 | Video de la construcción | Sustituido por la demostración en vivo: `docs/demostracion.md` |
| 8 | Evidencia de costos y destrucción de la nube | `docs/costos-y-destruccion.md` |
| 9 | Declaración de uso de fuentes e IA | `docs/declaracion-ia.md` |
| 10 | Coevaluación individual | Se entrega por separado, de forma individual y confidencial |

## Otros documentos

| Archivo | Contenido |
| --- | --- |
| `docs/contratos.md` | Responsables por archivo, IPs, puertos, secretos y lo que entrega cada integrante |
| `docs/tailscale-acl.hujson` | Política de acceso de la VPN |
| `docs/equipo/defensa-p1.md` | Guía de estudio para la defensa |
| `GUIA-PROFESOR.md` | Guía corta para levantar el proyecto desde cero en otras PCs y otra suscripción |
| `docs/guia-desde-cero.md` | Guía extensa: construcción, operación, etiquetas de Ansible, orden de encendido, diagnóstico |
| `docs/adr/ADR-006-red-universidad.md` | Modo LAN usado en la red de la universidad |
