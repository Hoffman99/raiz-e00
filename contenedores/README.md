# contenedores/

- `portal/`: imagen del portal de trazabilidad (Persona 2). Contrato en `docs/contratos.md`, sección 5.
- Keycloak + PostgreSQL (Persona 1) y Zabbix (Persona 3) usan imágenes oficiales; sus `compose.yml` se generan desde las plantillas de sus roles en `configuracion/roles/*/templates/`.
