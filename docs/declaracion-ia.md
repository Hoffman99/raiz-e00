# Declaración de uso de fuentes e IA

Cada integrante agrega una fila por cada pieza en la que usó IA. "Cómo se verificó" debe ser concreto (comando, prueba, revisión).

| Fecha | Integrante | Archivo(s) | Herramienta de IA | Qué generó | Cómo se verificó |
|---|---|---|---|---|---|
| 2026-11-28 | P1 | estructura del repo, Makefile, Vagrantfile, roles gateway/base/docker/dns/ldap/keycloak, docs/contratos.md | Claude (Anthropic) | Primer borrador del código y la documentación | `ansible-playbook --syntax-check`, render de plantillas, `ruby -c`, `bash -n`; pendiente: prueba real en el laboratorio |
| 2026-11-29 | P1 | Red del equipo: tailnet, ACL (`docs/tailscale-acl.hujson`), auth key con `tag:raiz` | Claude (Anthropic) explicó los pasos y redactó la ACL | P1 creó la red de Tailscale, invitó a P2 y P3, generó la auth key y aplicó la política en la consola. La IA propuso el texto de la ACL y, tras la revisión de P3, la versión limitada a los puertos del contrato | P1 aplicó la ACL; P1 y la IA probaron un flujo permitido (25, 587, 993, 389, 53 e ICMP) y uno bloqueado (puerto 9999) entre HQ-XAL y BEN-COA |
| 2026-11-29 | P1 | Despliegue de HQ-XAL (gw01, ctl01, idp01) | Claude (Anthropic) como asistente de integración | P1 preparó la PC1 (bootstrap con sudo, KVM, `tailscale up`), custodió los secretos y los entregó a P2 y P3 por canal privado, y decidió la operación del equipo: repo público, `main` sin protección y reglas por acuerdo. La IA corrió `make config` y `make verificar` y diagnosticó las fallas | `make config` con failed=0, segunda corrida con changed=0, `make verificar` ("Red, DNS, LDAP y Keycloak OK") |
| 2026-11-29 | P1 | Correcciones a roles gateway, keycloak, ldap, dns y base; `ansible.cfg`; `scripts/tofu.sh`; `cloud-init.yaml.tftpl`; `bootstrap-linux.sh`; `bootstrap-windows.ps1`; mapper SAML de Keycloak | Claude (Anthropic) | La IA escribió las correcciones (PR #2, #4, #8, #9, #14, #17 y #19). Varias fallas las detectaron los integrantes: P2 el DKIM sin `p=` y dhcpcd reescribiendo el DNS; P3 el ID de suscripción vacío, el `eval` inseguro, la idempotencia de dhcpcd, las rutas de Windows y el atributo SAML de Zabbix | Cada falla se reprodujo antes de corregirla (`ifdown/ifup`, `nft -c`, `az` simulado, `vagrant reload`); revisión cruzada de P3 en cada PR |
| 2026-11-29 | P1 | `docs/arquitectura.md`, filas de P1 en `docs/runbook.md`, `coordinacion/` | Claude (Anthropic) | La IA redactó el diagrama a partir del inventario y los contratos, llevó el tablero y los buzones, y midió los RTO con `make rebuild`. P1 fijó la fecha de entrega, la etiqueta `expira` y el formato de la matrícula, y delegó en la IA la propuesta de presupuesto (15 USD/mes), que P3 validó con la calculadora de Azure | RTO medidos: idp01 257 s, ctl01 187 s, gw01 111 s, con `make verificar` correcto tras cada reconstrucción; P3 revisó y aprobó el diagrama (PR #11) |

| 2026-11-29 | P2 | Rol de correo, playbook 30 y bloque de correo de verificar.yml | Codex (OpenAI) | Configuración Postfix, Dovecot, OpenDKIM y verificación funcional | Dos corridas en ben-coa-mail01 con changed=0. La prueba SMTP/IMAPS verificó DKIM en ambos mensajes |
| 2026-11-29 | P2 | Roles del NAS y cliente, playbook 40 y bloque de almacenamiento de verificar.yml | Codex (OpenAI) | RAID 5, Samba, montaje CIFS y verificación | Dos corridas en PC2. RAID [4/4] y lectura de las tres plantas desde ben-hua-srv01 |
| 2026-11-29 | P2 | contenedores/portal y playbook 70 | Codex (OpenAI) | Portal Flask, datos en PostgreSQL, integración OIDC y Compose | Docker Compose local: /salud 200, login real con Keycloak de HQ-XAL y captura en PostgreSQL. Caddy sirvió HTTPS con CA de prueba. Integración en Azure pendiente |
| 2026-11-29 | P2 | ADR-005 y filas de P2 en runbook.md | Codex (OpenAI) | Borrador de decisiones, recuperación y registro de pruebas | Contrastado con contratos.md, Makefile y los resultados de correo y NAS. RTO aún pendiente de medición |

## Fuentes y plantillas de terceros
| Fuente | Uso | Licencia |
|---|---|---|
| Ficha Maestra del Caso RAÍZ v2.0 | convenciones de nombres, IPs, directorio | material del curso |
