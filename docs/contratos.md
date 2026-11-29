# Contratos entre integrantes

Este documento fija lo que cada integrante entrega a los demás. Si algo de aquí tiene que cambiar, se cambia por PR y lo aprueba la persona afectada. Las IAs de cada integrante deben leerlo antes de escribir código.

## 1. Quién es dueño de qué

| Persona | Sedes / PC | Carpetas y archivos que modifica |
|---|---|---|
| P1 | HQ-XAL · PC1 (Debian 13) | `Makefile`, `Vagrantfile`, `scripts/`, `aprovisionamiento/vagrant/`, `aprovisionamiento/nube/cloud-init.yaml.tftpl`, `inventario/` (estructura), roles `gateway`, `base`, `docker`, `dns`, `ldap`, `keycloak`, playbooks `00`, `10`, `20`, bloque P1 de `pruebas/verificar.yml` |
| P2 | BEN-COA + BEN-HUA · PC2 (Windows) | roles de correo, almacenamiento, portal y respaldos; playbooks `30`, `40`, `70`, `80`; `contenedores/portal/`; `pruebas/carga/`; bloque P2 de `pruebas/verificar.yml`; `inventario/group_vars/all/correo.yml` y `almacenamiento.yml` |
| P3 | BEN-COR · PC3 (Windows) + nube | roles de Windows, Zabbix y agente Zabbix; playbooks `50`, `60`; `aprovisionamiento/nube/*.tf`; bloque P3 de `pruebas/verificar.yml`; `inventario/group_vars/all/monitoreo.yml` y `nube.yml`; `portal_url` y `zabbix_url` en `aplicaciones.yml` |

Reglas:
- Nadie edita archivos de otro sin PR revisado por el dueño.
- Revisión cruzada: P1 revisa a P2, P2 revisa a P3, P3 revisa a P1. Nada entra a `main` sin revisión.
- Ramas: `p1/<tema>`, `p2/<tema>`, `p3/<tema>`. Commits pequeños, en español, con tu propia cuenta de Git.

## 2. Inventario y red

Fuente única: `inventario/hosts.yml`. Las IPs y los nombres siguen la Ficha Maestra 6.2 y 6.3.

| Host | IP | PC | Dueño |
|---|---|---|---|
| hq-xal-gw01 | 10.10.1.1 | pc1 | P1 |
| hq-xal-ctl01 | 10.10.1.10 | pc1 | P1 |
| hq-xal-idp01 (alias ldap01, dns01, sso) | 10.10.1.20 | pc1 | P1 |
| ben-coa-gw01 (también 10.10.33.1) | 10.10.17.1 | pc2 | P1 (código) / P2 (lo hospeda) |
| ben-coa-mail01 (alias mail) | 10.10.17.20 | pc2 | P2 |
| ben-coa-nas01 | 10.10.17.30 | pc2 | P2 |
| ben-hua-srv01 | 10.10.33.10 | pc2 | P2 |
| ben-cor-gw01 | 10.10.49.1 | pc3 | P1 (código) / P3 (lo hospeda) |
| ben-cor-dc01 (Windows Server 2025) | 10.10.49.10 | pc3 | P3 |
| ben-cor-mon01 (alias monitoreo) | 10.10.49.30 | pc3 | P3 |
| nube-app01 (alias trazabilidad) | 10.20.1.10 | Azure | P3 (infra) / P2 (app) |

Cómo funciona la red:
- Cada VM tiene NIC1 = NAT de VirtualBox (salida a internet) y NIC2 = red interna de su sede (`raiz-<sede>`).
- Cada VM tiene la ruta `10.0.0.0/8` y `100.64.0.0/10` hacia el gateway `.1` de su sede (la pone el bootstrap de Vagrant).
- Los gateways se unen a Tailscale (WireGuard), anuncian el /20 de su sede y aceptan las rutas de las demás. No hay SNAT: los servidores ven la IP real de origen.
- MTU del túnel: 1280. Los gateways ajustan el MSS; si algo con UDP grande falla, es por eso.
- Puertos que cruzan sedes: 53 (DNS), 389 (LDAP), 8080 (Keycloak), 25/587/993 (correo), 445/2049 (NAS), 10050/10051 (Zabbix), 5985 (WinRM), 22 (SSH), 80/443 (web).

## 3. Secretos

- Viven en `~/.raiz/secretos.yml` y `~/.raiz/ansible_ed25519`, fuera del repo. Los genera P1 con `make secretos` y los comparte por un canal privado (no por Git ni por el chat del grupo).
- En el repo solo hay nombres de variables. En documentos se escribe `<SECRETO>`.
- Si necesitas un secreto nuevo: agrega la línea en `scripts/generar-secretos.sh` (PR) y avísale a P1 para que lo agregue al archivo real.
- Toda tarea que use un secreto lleva `no_log: true`.

Nombres actuales: `secreto_tailscale_authkey`, `secreto_ldap_admin`, `secreto_ldap_bind_{keycloak,correo,nas,zabbix}`, `secreto_usuarios_prueba`, `secreto_keycloak_admin`, `secreto_keycloak_db`, `secreto_oidc_portal`, `secreto_oidc_webmail`, `secreto_dkim_privada`, `secreto_buzones`, `secreto_samba_admin`, `secreto_portal_db`, `secreto_portal_sesion`, `secreto_respaldo_cifrado`, `secreto_windows_admin`, `secreto_ad_safemode`, `secreto_zabbix_db`, `secreto_zabbix_admin`.

## 4. Lo que entrega P1 (red, DNS, directorio, SSO)

DNS (`hq-xal-idp01`, 10.10.1.20):
- Zona `int.litoralcafe.mx`: un registro A por cada host del inventario más sus `alias_dns`. Se genera sola desde `hosts.yml`.
- Zona `lab.litoralcafe.mx` (correo): MX → `mail.lab.litoralcafe.mx` (10.10.17.20), SPF `v=spf1 mx ip4:10.10.17.20 -all`, DMARC `p=quarantine`, DKIM `raiz2026._domainkey`. La llave pública DKIM se deriva de `secreto_dkim_privada`, así que P2 firma con esa misma privada.
- Zona `ad.litoralcafe.mx`: se reenvía a 10.10.49.10 (DC de P3).
- Registros extra: variables `dns_registros_extra_int` y `dns_registros_extra_correo` (lista de `{nombre, tipo, valor}`).

LDAP (`ldap://10.10.1.20:389`, base `dc=litoralcafe,dc=mx`):
- Personas en `ou=<sede>,ou=personas` (xalapa, coatepec, huatusco, cordoba, itinerantes, temporales). Clases `inetOrgPerson`, `posixAccount`, `shadowAccount`. Atributos: `uid`, `cn`, `givenName`, `sn`, `mail` (`uid@lab.litoralcafe.mx`), `uidNumber` (10001+), `gidNumber` 10000, `homeDirectory`.
- Usuarios de prueba: `rsolis`, `imendoza`, `preyes`, `turibe`, `lgarcia` (itinerante), `tmp-jlopez` (temporal). Contraseña: `secreto_usuarios_prueba`.
- Grupos (`groupOfNames`, atributo `member` con DN): `ti`, `calidad-exportacion`, `planta-xalapa`, `planta-coatepec`, `planta-huatusco`, `planta-cordoba`, `itinerantes`.
- Cuentas de bind de solo lectura: `cn=bind-<app>,ou=servicios,dc=litoralcafe,dc=mx` para `keycloak`, `correo`, `nas`, `zabbix`. Contraseña `secreto_ldap_bind_<app>`.
- No hay lectura anónima.

Keycloak (`http://10.10.1.20:8080`, realm `litoralcafe`):
- Issuer OIDC: `http://10.10.1.20:8080/realms/litoralcafe`.
- Cliente `portal-trazabilidad` (confidencial, secreto `secreto_oidc_portal`), redirección `{{ portal_url }}/*`.
- Cliente `webmail` (confidencial, secreto `secreto_oidc_webmail`), redirección `{{ webmail_url }}/*`.
- Cliente SAML `zabbix` (entity ID `zabbix`). Metadatos del IdP: `http://10.10.1.20:8080/realms/litoralcafe/protocol/saml/descriptor`. NameID = username.
- Los grupos LDAP llegan como roles de realm en el token (claim `realm_access.roles`): `ti`, `calidad-exportacion`, `planta-<sede>`.
- MFA (OTP) obligatorio para quien tenga el rol `ti` (cuentas administrativas).
- Cliente `verificacion` (público, solo para `make verificar`).
- Keycloak no se expone a internet: el portal en Azure lo alcanza por la VPN.

## 5. Lo que entrega P2 (correo, NAS, portal, respaldos)

- Relay SMTP para alertas: `10.10.17.20:25`, acepta sin autenticación desde `10.0.0.0/8` y `100.64.0.0/10`. Buzones al menos para `alertas@`, `rsolis@`, `imendoza@` en `lab.litoralcafe.mx`.
- Firma DKIM con selector `raiz2026` y la llave `secreto_dkim_privada`.
- NAS `ben-coa-nas01`: RAID por software con los 4 discos extra (`/dev/sdb`–`/dev/sde`). Recurso SMB `\\ben-coa-nas01.int.litoralcafe.mx\evidencias` (y los que defina) con permisos por área; `calidad-exportacion` solo lectura. Usuario SMB para el cliente Windows: documentarlo en `inventario/group_vars/all/almacenamiento.yml` (sin la contraseña).
- Portal: imagen en `contenedores/portal/`. Variables de entorno: `OIDC_ISSUER`, `OIDC_CLIENT_ID`, `OIDC_CLIENT_SECRET`, `DATABASE_URL`, `SECRET_KEY`. Escucha en 8000 detrás de un proxy HTTPS en 443. Endpoint de salud `/salud` (200 sin login).
- Respaldo de la BD del portal hacia el NAS y hacia el contenedor de Azure Blob `contenedor_respaldos` (salida de OpenTofu), con restauración probada.

## 6. Lo que entrega P3 (Windows, monitoreo, nube)

- Windows `ben-cor-dc01`: bosque `ad.litoralcafe.mx`, NetBIOS `LITORAL`, reenviador condicional `int.litoralcafe.mx` → 10.10.1.20, monta el recurso SMB del NAS.
- Zabbix en `ben-cor-mon01` (10.10.49.30): servidor en 10051, interfaz web en `zabbix_url`. Registro automático por metadatos de host que contengan `raiz`. Rol `zabbix_agente` aplicado a `linux:windows` en `60-monitoreo.yml`. Alertas por el relay de P2 hacia `correo_ti`.
- Nube (OpenTofu, `aprovisionamiento/nube/`):
  - Variables de entrada: `tailscale_authkey`, `portal_db_password`, `llave_publica_ssh`, `equipo` (las pasa `scripts/tofu.sh`).
  - VNet `10.20.0.0/16`, subred app `10.20.1.0/24`; VM `azurerm_linux_virtual_machine.app` con IP privada fija `10.20.1.10` y `custom_data` = `cloud-init.yaml.tftpl` (de P1).
  - NSG: entrada solo 80 y 443. Nada de SSH desde internet.
  - Cuenta de almacenamiento con contenedor para respaldos.
  - Nombres `raiz-<equipo>-nube-<recurso>`; etiquetas `proyecto`, `equipo`, `sitio=NUBE`, `responsable`, `expira`.
  - Salidas: `portal_url` (HTTPS con la etiqueta DNS de la IP pública), `ip_publica`, `storage_account`, `contenedor_respaldos`.

## 7. Definición de "terminado" para cada componente

1. Se levanta con `make up` sin pasos manuales (o el paso manual está en el README y en el runbook).
2. Una segunda corrida de `make config` da `changed=0` en el componente.
3. Tiene verificación automática en `pruebas/verificar.yml`.
4. Tiene su sección en `docs/runbook.md` (detectar, reconstruir, RTO medido).
5. `make escanear-secretos` sin hallazgos.
6. La parte generada con IA está anotada en `docs/declaracion-ia.md`.
