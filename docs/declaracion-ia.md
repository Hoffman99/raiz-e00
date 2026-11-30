# Declaración de uso de fuentes e IA

Cada integrante agrega una fila por cada pieza en la que usó IA. "Cómo se verificó" debe ser concreto (comando, prueba, revisión).

| Fecha | Integrante | Archivo(s) | Herramienta de IA | Qué generó | Cómo se verificó |
|---|---|---|---|---|---|
| 2026-11-28 | P1 | estructura del repo, Makefile, Vagrantfile, roles gateway/base/docker/dns/ldap/keycloak, docs/contratos.md | Claude (Anthropic) | Primer borrador del código y la documentación | `ansible-playbook --syntax-check`, render de plantillas, `ruby -c`, `bash -n`; pendiente: prueba real en el laboratorio |
| 2026-11-29 | P1 | roles gateway, keycloak, ldap, dns y base; `ansible.cfg`; `scripts/tofu.sh`; `cloud-init.yaml.tftpl`; `bootstrap-linux.sh`; `docs/tailscale-acl.hujson`; carpeta `coordinacion/` | Claude (Anthropic), como asistente de coordinación e integración | Diagnóstico y corrección de 10 errores encontrados al desplegar HQ-XAL (PR #2, #4, #6, #8 y #9) y el tablero y los buzones del equipo | Corridas reales en la PC1: `make config` con failed=0 y segunda corrida con changed=0, `make verificar` ("Red, DNS, LDAP y Keycloak OK"), errores reproducidos antes de corregir (`ifdown/ifup`, `nft -c`, `az` simulado) y pruebas de la ACL con un flujo permitido y otro bloqueado; revisión cruzada de P3 en cada PR |

## Fuentes y plantillas de terceros
| Fuente | Uso | Licencia |
|---|---|---|
| Ficha Maestra del Caso RAÍZ v2.0 | convenciones de nombres, IPs, directorio | material del curso |
