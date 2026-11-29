# ADR-001: Capa de configuración

- Estado: aceptado
- Fecha: 2026-11-28
- Responsable (firma): Raúl Nava Soler · <matrícula>

## Contexto
Hay que configurar nodos Debian 13 y un Windows Server 2025 repartidos en tres PCs, de forma idempotente y sin secretos en el repositorio. Dos integrantes usan Windows como anfitrión, así que el nodo de control no puede depender del sistema del anfitrión.

## Opciones consideradas
1. Ansible (sin agente, SSH para Linux y WinRM para Windows).
2. Salt (maestro + minions con agente).
3. PowerShell DSC para Windows + scripts bash/cloud-init para Linux.

## Criterios de comparación
| Criterio | Ansible | Salt | DSC + bash |
|---|---|---|---|
| Linux y Windows con la misma herramienta | Sí | Sí | No (dos herramientas) |
| Requiere agente en los nodos | No | Sí | DSC sí (LCM) |
| Idempotencia | Por módulo, verificable con una 2.ª corrida (`changed=0`) | Por estado | DSC sí, bash hay que programarla |
| Manejo de secretos | Variables externas (`-e @~/.raiz/secretos.yml`), `no_log`, Ansible Vault opcional | Pillar | Variables de entorno |
| Experiencia previa del equipo (U8) | Alta | Nula | Media |

## Decisión
Ansible, ejecutado desde una VM de control Debian 13 (`hq-xal-ctl01`) en la PC1. Los secretos se cargan desde `~/.raiz/secretos.yml`, que está fuera del repositorio y se monta en la VM de control como carpeta de solo lectura.

## Consecuencias aceptadas
- El nodo de control es un punto único para *configurar* (no para *operar*): si se pierde, se reconstruye con `make rebuild HOST=hq-xal-ctl01`.
- Las carpetas compartidas de VirtualBox tienen permisos amplios, así que Ansible ignoraría `ansible.cfg`; se fija `ANSIBLE_CONFIG` en `scripts/ansible.sh`.
- La idempotencia se demuestra con `make idempotencia`.

## Fuentes consultadas
- Documentación de Ansible: https://docs.ansible.com
- Guía de Windows en Ansible (WinRM): https://docs.ansible.com/ansible/latest/os_guide/windows_winrm.html
- Ficha Maestra del Caso RAÍZ v2.0, secciones 6.6 y 6.7.
