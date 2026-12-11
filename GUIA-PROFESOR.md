# Guía para levantar RAÍZ desde cero (para el profesor)

Esta guía permite reconstruir toda la infraestructura del equipo e00 en sus propias PCs y con su propia suscripción de Azure. No necesita ninguna contraseña nuestra: el proyecto genera secretos nuevos en su PC.

Documentos de apoyo, por si quiere más detalle:

- `README.md`: resumen y comandos.
- `docs/guia-desde-cero.md`: guía extensa paso a paso.
- `docs/runbook.md`: recuperación y RTO medidos.
- `docs/adr/`: decisiones de diseño.

## 1. Qué se necesita

| Recurso | Requisito |
|---|---|
| PC1 | Debian 13, 16 GB de RAM (sus VM usan ~4.6 GB), virtualización AMD-V/VT-x activa en BIOS, ~60 GB libres |
| PC2 | Windows 10/11, 16 GB de RAM (sus VM usan ~3.8 GB), virtualización activa |
| PC3 | Windows 10/11, 16 GB de RAM (sus VM usan ~6.6 GB, incluye Windows Server 2025), virtualización activa, ~40 GB libres extra para la box de Windows |
| Nube | Una suscripción de Azure (sirve Azure for Students). Costo medido: ~1 USD al día mientras exista |
| Red entre PCs | **Opción A:** cuenta de Tailscale (fuera de la universidad). **Opción B:** un switch propio que una las tres PCs por cable (modo LAN, el que usamos en la red RIUV) |

**Límites conocidos:**

- El diseño reparte las sedes en **tres PCs**. Con una sola PC no está soportado ni probado.
- En PC1 no debe estar corriendo otro hipervisor (KVM/libvirt, máquinas de otras aplicaciones). Si lo está, VirtualBox falla con `VERR_SVM_IN_USE`.

## 2. Obtener el código en un repositorio propio

PC2 y PC3 descargan el código con `git pull` desde un repositorio remoto. Como usted generará su propia llave, ese repositorio debe ser **suyo**:

1. Copie la carpeta `raiz-e00/` del zip (incluye todo el historial de Git) o clone `https://github.com/Hoffman99/raiz-e00`.
2. Cree un repositorio propio vacío, por ejemplo en GitHub, y súbalo:

   ```bash
   git remote set-url origin <URL-de-su-repositorio>
   git push -u origin main
   ```

## 3. Preparar PC1 (Debian 13)

```bash
cd raiz-e00
sudo bash scripts/bootstrap-pc1.sh      # VirtualBox, Vagrant, Tailscale, git, make, gitleaks
sudo apt install -y sshuttle            # para abrir los servicios en el navegador (make acceso)
```

Cierre la sesión y vuelva a entrar, para quedar en el grupo de VirtualBox.

**Ajustes antes de generar secretos:**

1. En `inventario/group_vars/all/general.yml` cambie `equipo: e00` por otro valor, por ejemplo `e99`. El nombre público del portal es `raiz-<equipo>-trazabilidad.northcentralus.cloudapp.azure.com`. Con otro valor evita chocar con el nuestro y con el límite semanal de certificados de Let's Encrypt de ese nombre.
2. En `inventario/group_vars/all/nube.yml` ponga en `nube_expira` una fecha futura. Es solo una etiqueta de los recursos de Azure.

**Generar secretos:**

```bash
make secretos
```

Crea `~/.raiz/secretos.yml` y la llave SSH del equipo `~/.raiz/ansible_ed25519`. También copia la llave pública a `inventario/llave_ansible.pub`; esa sí va al repositorio. Súbala con sus cambios:

```bash
git add inventario/llave_ansible.pub inventario/group_vars/all/general.yml inventario/group_vars/all/nube.yml
git commit -m "Datos del laboratorio del profesor" && git push
```

`~/.raiz/` nunca se sube a Git. De ahí salen todas las contraseñas que necesitará después.

## 4. Unir las tres PCs

### Opción A: Tailscale (red de casa u oficina)

1. Cree una red (*tailnet*) en Tailscale y aplique la política `docs/tailscale-acl.hujson` en la consola.
2. Genere una *auth key* reutilizable, efímera, preaprobada y con la etiqueta `tag:raiz`. Péguela en `~/.raiz/secretos.yml`, en `secreto_tailscale_authkey`.
3. En PC1: `sudo tailscale up --accept-routes`. En PC2 y PC3: inicie sesión en la app de Tailscale.

### Opción B: switch propio (modo LAN, sin internet entre PCs)

Use esta opción si la red bloquea Tailscale. Las tres PCs van al switch por cable. PC1 necesita **otra** interfaz con salida a internet.

```bash
make modo-red RED=lan
sudo install -m 0755 scripts/raiz-red.sh /usr/local/bin/raiz-red
sudo env RAIZ_RED_IFACE=<interfaz-del-switch> raiz-red on     # PC1 queda en 192.168.77.1 con DHCP para el switch
```

Detalles en `docs/guia-desde-cero.md`, 3.3:

- reservas por MAC para que PC2 sea .2 y PC3 .3;
- reglas de firewall de Windows para UDP 51820 y TCP 2522;
- cómo funciona el túnel hacia Azure.

## 5. Preparar PC2 y PC3 (Windows)

En PowerShell como administrador, en cada una:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\bootstrap-windows.ps1 -Pc pc2 -RepoUrl <URL-de-su-repositorio> -LlavePublica "<contenido de inventario/llave_ansible.pub>"
vagrant box add bento/debian-13 --provider virtualbox
```

En PC3 use `-Pc pc3` y agregue además:

```powershell
vagrant box add gusztavvargadr/windows-server-2025-standard --provider virtualbox
```

**Mientras el laboratorio esté encendido, desactive la suspensión en las tres PCs.** Una suspensión deja gateways sin rutas o VM colgadas (`docs/runbook.md`, incidentes del 2026-12-11).

En PC1, agregue a `~/.ssh/config`:

```
Host pc2
    HostName <IP o nombre de Tailscale de PC2; en modo LAN 192.168.77.2>
    User <usuario de Windows de PC2>
    IdentityFile ~/.raiz/ansible_ed25519
    IdentitiesOnly yes
Host pc3
    HostName <...; en modo LAN 192.168.77.3>
    User <usuario de Windows de PC3>
    IdentityFile ~/.raiz/ansible_ed25519
    IdentitiesOnly yes
```

Compruebe: `ssh pc2 "echo ok"` y `ssh pc3 "echo ok"` responden sin pedir contraseña.

## 6. Construir todo

Todo se ejecuta en PC1, dentro de `raiz-e00/`:

```bash
make prereq          # herramientas, secretos, modo de red y SSH a PC2/PC3: debe terminar en "Prerrequisitos OK"
make lab-up          # crea las 10 VM en las 3 PCs en paralelo
make control         # instala Ansible, OpenTofu y Azure CLI en hq-xal-ctl01
make azure-login     # inicia sesión en Azure dentro de ctl01 (código en el navegador)
make nube-up         # crea los 11 recursos de Azure con OpenTofu (~4 min)
make config          # configura los 11 hosts con Ansible (~14 min con las VM ya creadas)
make verificar       # pruebas de aceptación (~3 min)
```

`make up` hace la misma cadena de un solo golpe, pero la primera vez falla en `nube-up` si todavía no se hizo `make azure-login`. Por eso conviene seguir los pasos.

La primera creación es lenta: hay que descargar las boxes, y la de Windows Server pesa varios GB.

**Resultado esperado de `make verificar`:**

- "Red, DNS, LDAP y Keycloak OK"
- "Envío SMTP y submission TLS/SASL, recepción IMAPS y firma DKIM verificados"
- "Active Directory y reenviador DNS verificados en BEN-COR"
- "Zabbix confirmó 11 agentes activos."

**Pruebas de calidad:**

```bash
make idempotencia        # segunda corrida con changed=0 en todos los hosts
make escanear-secretos   # gitleaks sobre todo el historial
```

## 7. Usar los servicios

Abra el acceso desde PC1 y deje esa terminal abierta:

```bash
make acceso      # pide sudo; Ctrl+C lo cierra
```

| Servicio | Dirección | Usuario | Contraseña (en `~/.raiz/secretos.yml`) |
|---|---|---|---|
| Portal de trazabilidad (público) | `https://raiz-<equipo>-trazabilidad.northcentralus.cloudapp.azure.com` | `rsolis`, `imendoza`, `turibe`... | `secreto_usuarios_prueba` |
| Keycloak (consola) | `http://10.10.1.20:8080/admin` | `admin` | `secreto_keycloak_admin` |
| Zabbix | `http://10.10.49.30` | `Admin` | `secreto_zabbix_admin` |
| Correo (IMAP/SMTP) | IMAP `10.10.17.20:993` SSL/TLS · SMTP `10.10.17.20:587` STARTTLS | correo completo, p. ej. `imendoza@lab.litoralcafe.mx` | `secreto_usuarios_prueba` |

El correo usa un certificado autofirmado. Thunderbird lo rechaza en su prueba automática; Claws Mail o NeoMutt lo aceptan con una confirmación. No hay correo web.

Para entrar por SSH a cualquier VM (con `make acceso` abierto):

```bash
ssh -i ~/.raiz/ansible_ed25519 vagrant@<IP>     # nube: usuario raiz, IP 10.20.1.10
```

Mapa de IPs y servicios: `docs/arquitectura.md` y `docs/as-built.md`.

## 8. Operación y simulacros

| Quiere... | Comando |
|---|---|
| Ver el estado de las VM de las 3 PCs | `make estado` |
| Reconfigurar una parte | `make config LIMIT=<host> TAGS=<etiqueta>` (etiquetas en `docs/guia-desde-cero.md`, 13.5) |
| Destruir y reconstruir una máquina midiendo el tiempo | `make rebuild HOST=ben-coa-mail01` |
| Encender o apagar en orden | `docs/guia-desde-cero.md`, 13.6 |
| Diagnosticar una falla | `docs/guia-desde-cero.md`, 14, y `docs/runbook.md` |

**Importante:** `make lab-down`, `make pcN-down` y `make down` **destruyen** VM. Para apagar sin perder nada use `vagrant halt` en PC1 o `scripts\remoto.ps1 -Accion halt` en PC2/PC3.

## 9. Destruir al terminar

```bash
make nube-down        # destruye todo lo de Azure con OpenTofu (~4 min). Hágalo primero: es lo que cuesta
vagrant ssh hq-xal-ctl01 -c "az resource list --tag proyecto=raiz -o table"   # debe salir vacío
make lab-down         # destruye las VM de las 3 PCs
sudo env RAIZ_RED_IFACE=<interfaz-del-switch> raiz-red off                    # solo en modo LAN
```

No borre `aprovisionamiento/nube/terraform.tfstate` antes de `make nube-down`. Sin ese archivo, OpenTofu ya no sabe qué recursos destruir y Azure sigue cobrando.

## 10. Lo que no está implementado

Lo declaramos como deuda técnica, no como funcionalidad:

- **Respaldos de datos:** el playbook `80-respaldos.yml` solo muestra un aviso. El destino en Azure Blob y la llave de cifrado se crean, pero no hay copia automática.
- **NFS y cuotas en el NAS:** no se implementaron. El NAS ofrece RAID 5 con Samba.
- **Correo web:** no existe; se usa un cliente IMAP.
- **Mejora pendiente:** que el gateway reponga sus rutas de `wg0` si una interfaz se reconfigura (`docs/runbook.md`).
