# ADR-005 · Contenedores

- Estado: propuesto
- Fecha: 2026-11-29
- Responsable: Kevin (P2) · S24013057

## Contexto

El portal de trazabilidad necesita PostgreSQL, inicio de sesión con Keycloak y HTTPS en una sola VM de Azure. Correo, NAS, DNS y LDAP tienen roles Ansible que administran paquetes, servicios del sistema y, en el caso del NAS, discos de la VM.

## Opciones consideradas

| Opción | Reproducibilidad y operación | Integración |
|---|---|---|
| Docker Compose para portal, PostgreSQL y Caddy | Imagen construida desde Git, servicios declarados juntos y datos en un volumen | Caddy publica HTTPS, Flask y PostgreSQL quedan detrás del proxy |
| Paquetes y unidades systemd para todo el portal | Ansible gestiona cada dependencia y unidad en la VM | TLS, servidor WSGI y PostgreSQL requieren configuración y ciclos de actualización separados |

## Criterios de comparación

Tiempo de reconstrucción, consumo en una VM pequeña, separación de dependencias, exposición de puertos y restauración de los datos.

## Decisión

Usar Docker Compose para el portal Flask, PostgreSQL y Caddy. Keycloak y Zabbix también se diseñaron como servicios en contenedores. Postfix, Dovecot, OpenDKIM, Samba, BIND y OpenLDAP se administran como servicios del sistema con Ansible. El RAID se crea en Debian con mdadm porque depende de los discos y del arranque de la VM.

## Consecuencias aceptadas

Compose permite probar el portal con la misma imagen en local y en Azure. Caddy administra el certificado para el FQDN de Azure y el volumen de PostgreSQL persiste al sustituir contenedores. La pérdida de la VM requiere restaurar la base desde un respaldo. El inicio de sesión exige que tanto el navegador como el portal alcancen el Keycloak interno por la red del laboratorio.

Samba, que corre como servicio del sistema, usa cuentas locales y no el directorio LDAP. Un Samba en modo `standalone server` solo puede validar contra LDAP si el directorio tiene el esquema de Samba (hashes NT de cada usuario), y el OpenLDAP del proyecto no lo incluye. Las cuentas y los grupos de demostración se declaran en `inventario/group_vars/all/almacenamiento.yml` y Ansible las crea en el NAS. El costo aceptado es que esas contraseñas viven fuera del directorio y se administran aparte.

## Fuentes consultadas

- [Docker Compose](https://docs.docker.com/compose/)
- [HTTPS automático de Caddy](https://caddyserver.com/docs/automatic-https)
- [Integración OpenID Connect de Authlib con Flask](https://docs.authlib.org/en/latest/oauth2/client/web/flask.html)
