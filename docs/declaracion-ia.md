# Declaración de uso de fuentes e IA

Cada integrante agrega una fila por cada pieza en la que usó IA. "Cómo se verificó" debe ser concreto (comando, prueba, revisión).

| Fecha | Integrante | Archivo(s) | Herramienta de IA | Qué generó | Cómo se verificó |
|---|---|---|---|---|---|
| 2026-11-28 | P1 | estructura del repo, Makefile, Vagrantfile, roles gateway/base/docker/dns/ldap/keycloak, docs/contratos.md | Claude (Anthropic) | Primer borrador del código y la documentación | `ansible-playbook --syntax-check`, render de plantillas, `ruby -c`, `bash -n`; pendiente: prueba real en el laboratorio |

## Fuentes y plantillas de terceros
| Fuente | Uso | Licencia |
|---|---|---|
| Ficha Maestra del Caso RAÍZ v2.0 | convenciones de nombres, IPs, directorio | material del curso |
