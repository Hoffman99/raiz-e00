# Guía de defensa · Persona 1 (HQ-XAL, red, identidad, integración)

Para estudiar antes del simulacro del auditor. Cada sección: qué hace el código, dónde está y qué puede preguntar el profesor.

## 1. Punto de entrada: `make up`

- `Makefile`: `prereq` → `lab-up` (Vagrant en las 3 PCs, en paralelo; a PC2 y PC3 entra por SSH con `scripts/remoto.ps1`) → `control` (prepara hq-xal-ctl01) → `nube-up` (OpenTofu) → `config` (Ansible, `configuracion/site.yml`) → `verificar`.
- `Vagrantfile`: lee `inventario/hosts.yml` y crea solo las VM cuyo campo `pc` coincide con `.raiz-pc`. Cada VM tiene NIC1 NAT (internet) y NIC2 en la red interna de su sede.
- **P:** ¿por qué un solo Vagrantfile para 3 PCs? **R:** una sola fuente de verdad (el inventario); cada PC filtra sus VM, así que nadie duplica IPs ni nombres.
- **P:** ¿qué pasa si una PC no responde? **R:** `make prereq` falla antes de crear nada; `make up PCS="pc1 pc2"` construye solo una parte (hito H2).

## 2. Red entre sedes (rol `gateway`, ADR-002)

- Cada gateway Debian instala Tailscale, anuncia el /20 de su sede (`rutas_anunciadas`) y acepta las demás. Sin SNAT (`--snat-subnet-routes=false`): los servidores ven la IP real de origen, lo que ayuda a Zabbix y a los logs.
- Las demás VM llegan a otras sedes por la ruta `10.0.0.0/8` hacia su `.1`. La pone `bootstrap-linux.sh`, y un gancho en `/etc/network/if-up.d` la repone si la interfaz se reinicia.
- MTU 1280 en el túnel: los gateways ajustan el MSS con nftables (`raiz-mss.service`).
- **P:** ¿por qué la ACL tiene IPs y no solo `tag:raiz`? **R:** sin SNAT el paquete llega con la IP de la sede, no con la identidad de Tailscale. Por eso la política permite las subredes, pero solo con los puertos del contrato (22, 25, 53, 80, 389, 443, 445, 587, 993, 2049, 5985, 8080, 10050, 10051) e ICMP. Lo probamos: el 25 pasa y un puerto 9999 abierto queda bloqueado.
- **P:** ¿cómo entra un gateway reconstruido sin clics? **R:** la auth key es reutilizable, efímera y preaprobada con `tag:raiz`, y `autoApprovers` aprueba sus rutas.

## 3. DNS (rol `dns`, BIND en hq-xal-idp01)

- La zona `int.litoralcafe.mx` se genera del inventario (un A por host y un CNAME por alias). El serial sale del hash del contenido, así que solo cambia si cambian los registros: es idempotente.
- La zona `lab.litoralcafe.mx` publica MX, SPF, DMARC y DKIM `raiz2026`. La llave pública DKIM se deriva de `secreto_dkim_privada` con `openssl pkey -pubout`, la misma que usa P2 para firmar.
- `ad.litoralcafe.mx` se reenvía al DC de P3.
- **P:** ¿cómo comprueban la firma del correo? **R:** `pruebas/verificar.yml` envía un mensaje, lo lee por IMAPS y valida la firma DKIM contra el TXT publicado en nuestro DNS.

## 4. Directorio (rol `ldap`, OpenLDAP)

- Base `dc=litoralcafe,dc=mx`, personas por sede en `ou=<sede>,ou=personas`, grupos `groupOfNames` y cuentas de bind de solo lectura por aplicación (`bind-keycloak`, `bind-correo`, `bind-nas`, `bind-zabbix`). Sin lectura anónima.
- **P:** ¿por qué una cuenta de bind por aplicación? **R:** mínimo privilegio y revocación por servicio: si se filtra la del correo, no compromete a Keycloak.

## 5. SSO (rol `keycloak`)

- Keycloak 26 y PostgreSQL en contenedores. El realm `litoralcafe` se importa de una plantilla: si la plantilla cambia, se recrea el contenedor y se reimporta (el realm es "inmutable", el repo es la fuente de verdad).
- Federación con LDAP; los grupos llegan como roles en `realm_access.roles`. MFA OTP obligatorio para el rol `ti`.
- Clientes: `portal-trazabilidad` (OIDC), `webmail` (OIDC), `zabbix` (SAML, con un mapper que envía el atributo `username`), `verificacion` (público, para las pruebas).
- **P:** ¿qué pasa si destruyo el proveedor de identidad? **R:** `make rebuild HOST=hq-xal-idp01` lo recrea en unos 4 min (257 s medidos). El realm y los usuarios salen del código, y el correo de P2 volvió a autenticar sin tocarlo.

## 6. Secretos (condición de aprobación 2)

- Viven en `~/.raiz/secretos.yml` y `~/.raiz/ansible_ed25519`, fuera del repo; `scripts/ansible.sh` los pasa con `-e @secretos.yml`. Las tareas que los usan llevan `no_log: true`. `make escanear-secretos` corre gitleaks sobre todo el historial.
- **P:** ¿y si un secreto se filtra? **R:** se rota en `secretos.yml` y se vuelve a correr `make config`; el compromiso ético de la sección 11 lo exige.

## 7. Idempotencia y recuperación

- `make idempotencia` corre la configuración dos veces y exige `changed=0`. Errores que encontramos y corregimos, buenos para explicar:
  - apt no leía el repo de Tailscale por `cache_valid_time`;
  - `fwd` es palabra reservada de nftables;
  - una variable registrada (`keycloak_realm`) pisaba la del realm;
  - BIND sin zonas porque el handler se descartaba al fallar un play (`force_handlers`);
  - dhcpcd reescribía el DNS tras reiniciar (`resolv.conf.head`).
- RTO medidos: hq-xal-gw01 111 s, hq-xal-ctl01 187 s, hq-xal-idp01 257 s (ver `docs/runbook.md`).

## 8. Preguntas sobre otras sedes (para las tuyas de 10 min)

- **Correo (P2):** Postfix recibe en 25 (relay sin autenticación solo desde 10/8 y 100.64/10) y en 587 (STARTTLS y SASL de Dovecot contra LDAP). OpenDKIM firma con `raiz2026`. Dovecot entrega por LMTP en Maildir.
- **NAS (P2):** RAID 5 con mdadm sobre 4 discos (soporta la falla de uno) y Samba con un recurso por planta. `calidad-exportacion` solo lee; `write list` da escritura al grupo de cada planta.
- **Nube (P3):** OpenTofu crea VNet 10.20.0.0/16, la VM `app` en 10.20.1.10, un NSG solo con 80/443, almacenamiento para respaldos y un presupuesto de 15 USD/mes. SSH no se abre a internet: la VM entra a la VPN con Tailscale desde cloud-init. `make nube-down` la destruye.
- **Monitoreo (P3):** Zabbix 7.0 en Docker; los agentes se registran solos por metadatos con `raiz`; las alertas salen por el relay de P2; SSO por SAML con Keycloak.
