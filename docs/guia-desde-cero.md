# RAÍZ como Código

**Manual de instalación, reconstrucción e integración desde cero**

Grupo Litoral Café · Universidad Veracruzana · Facultad de Estadística e Informática

10 de diciembre de 2026 · Equipo e00 · P1 / P2 / P3

Referencia: rama `main` al 11 de diciembre de 2026 (redacción de P2 a partir del traspaso del 10 de diciembre; revisión técnica de P1 contra el código y las mediciones). Repositorio: https://github.com/Hoffman99/raiz-e00

**Alcance.** Este manual permite preparar anfitriones limpios, crear las máquinas virtuales, establecer las dependencias y aplicar la configuración que ya existe en el repositorio. No se necesita escribir nuevamente cada rol de Ansible. Las explicaciones identifican qué archivos contienen las configuraciones, cómo cambiar parámetros y cómo comprobar cada servicio. Es un procedimiento de reconstrucción de infraestructura, no una garantía de recuperación de datos. La redacción inicial se hizo por revisión del código; P1 la revisó después contra el repositorio y añadió lo que se midió en el laboratorio (secciones 3.5, 11.4 y 14). Los valores de las credenciales no se incluyen: se nombra la clave de `secretos.yml` que corresponde a cada cuenta.

**Antes de empezar:** si ya existe una instalación funcionando, no se debe destruir para practicar. Conservar el estado de OpenTofu, el directorio privado de secretos y una copia de los datos necesarios. Para un montaje independiente usar recursos propios y una suscripción autorizada. Los nombres y redes de este laboratorio no deben conectarse a redes de terceros sin permiso.

## 1. Mapa de ejecución y reparto

### 1.1 Qué se crea

RAÍZ modela cuatro sedes y una aplicación pública de trazabilidad. Vagrant describe las VM locales; VirtualBox las ejecuta; Ansible las configura desde ctl01; OpenTofu crea los recursos de Azure; Docker Compose levanta las aplicaciones y sus bases de datos. Make es el punto de entrada, no el software que instala directamente cada servicio.

| PC y responsable | VM / IP privada | RAM MiB / vCPU |
|---|---|---|
| PC1 / P1 | hq-xal-gw01 · 10.10.1.1 | 512 / 1 |
| PC1 / P1 | hq-xal-ctl01 · 10.10.1.10 | 1024 / 1 |
| PC1 / P1 | hq-xal-idp01 · 10.10.1.20 | 3072 / 2 |
| PC2 / P2 | ben-coa-gw01 · 10.10.17.1 y 10.10.33.1 | 512 / 1 |
| PC2 / P2 | ben-coa-mail01 · 10.10.17.20 | 1536 / 1 |
| PC2 / P2 | ben-coa-nas01 · 10.10.17.30 | 1024 / 1 |
| PC2 / P2 | ben-hua-srv01 · 10.10.33.10 | 768 / 1 |
| PC3 / P3 | ben-cor-gw01 · 10.10.49.1 | 512 / 1 |
| PC3 / P3 | ben-cor-dc01 · 10.10.49.10 | 3584 / 1 |
| PC3 / P3 | ben-cor-mon01 · 10.10.49.30 | 2560 / 2 |
| Azure / P3 (infra), P2 (app) | nube-app01 · 10.20.1.10 | Standard_B2als_v2 |

### 1.2 Topología lógica

```text
PC1 (Debian 13)         PC2 (Windows)         PC3 (Windows)
HQ 10.10.1.0/24         COA 10.10.17.0/24     COR 10.10.49.0/24
 ctl .10                 mail .20             AD .10
 idp .20                 NAS  .30             Zabbix .30
 gw  .1                  gw   .1              gw .1
   |                       |                    |
   |                     HUA 10.10.33.0/24      |
   |                       gw .1 / srv .10     |
   +----------- VPN entre sedes ---------------+
   |
 Azure: 10.20.1.0/24 - nube-app01 .10
 Portal Flask / PostgreSQL / Caddy
```

Cada VM local tiene una interfaz NAT de VirtualBox para internet y otra interfaz en una red interna de sede. El gateway de PC2 tiene una interfaz interna adicional para Huatusco. Los servidores mantienen una ruta a `10.0.0.0/8` por su gateway. No confundir las redes de VM con las IP de las computadoras físicas. El inventario reserva bloques /20 para las sedes, aunque sus interfaces de servidores usan /24. La nube está en el bloque 10.20.0.0/16, con subred 10.20.1.0/24.

### 1.3 Orden obligatorio en una instalación nueva

| Orden | Responsable | Resultado necesario |
|---|---|---|
| 1 | P1, P2, P3 | Anfitriones, virtualización, Git, Vagrant y VirtualBox |
| 2 | P1 | Secretos y llave pública coherentes; red física/tailnet autorizada |
| 3 | P2, P3 | Repositorio sincronizado, SSH por llave hacia anfitriones Windows |
| 4 | P1 | `make prereq`, `make lab-up`, `make control` |
| 5 | P3 con P1 | Autenticación Azure desde ctl01 y creación de nube |
| 6 | P1 | Gateways, DNS, LDAP, Keycloak y base Linux |
| 7 | P2 | Correo, RAID, Samba y cliente Huatusco |
| 8 | P3 | AD, acceso NAS, servidor Zabbix y agentes |
| 9 | P2 con P3 | Portal HTTPS con SSO |
| 10 | Todos | Verificar, comprobar idempotencia, conservar evidencias |

Se puede crear cada VM local sin tener listos los servicios remotos. Sin embargo, **configurar y validar todos los servicios requiere que estén listas sus dependencias**. No se pueden comprobar LDAP en correo, SSO del portal o alertas SMTP sin los respectivos servidores.

## 2. Preparar las computadoras físicas

### 2.1 Material y requisitos

Tres equipos con virtualización por hardware habilitada (AMD-V o VT-x), conexión de red autorizada, espacio libre para las boxes y clones, y 16 GB de RAM por anfitrión como diseño de referencia. RAM asignada: PC1 4608 MiB, PC2 3840 MiB, PC3 6656 MiB. Dejar memoria suficiente al SO anfitrión. El NAS añade cuatro VDI de 2048 MiB (8 GiB brutos). La box de Windows Server pesa varios GB; verificar espacio antes de descargar y reservar margen para clones, imágenes Docker y logs. No consta una medida exacta de espacio total ni de todas las versiones instaladas el día de la prueba.

Software: Debian 13 en PC1; Windows 10/11 en PC2/PC3; VirtualBox 7.x según bootstrap; Vagrant, Git, Python 3 y PyYAML en PC1, Make, OpenSSH, PowerShell y winget en Windows, Gitleaks en PC1. Tailscale se instala para el modo original. sshuttle se utiliza para acceso TCP desde PC1. Azure CLI, OpenTofu, Ansible y k6 se instalan en la VM de control, no necesariamente en cada PC. Las versiones de las boxes son las seleccionadas por Vagrant; anotar los resultados de los comandos de versión para reproducibilidad.

### 2.2 P1: instalar PC1 Debian 13

**Terminal de PC1 (usuario normal con sudo):**

```bash
sudo apt update
sudo apt install -y git make python3 python3-yaml openssh-client
cd "$HOME"
git clone https://github.com/Hoffman99/raiz-e00.git
cd raiz-e00
git switch main
git pull --ff-only
sudo bash scripts/bootstrap-pc1.sh
```

El bootstrap instala repositorios firmados y herramientas, crea `.raiz-pc` con `pc1` y añade el usuario a vboxusers si instala VirtualBox. Si hay VMs de otro hipervisor ejecutándose, detenerlas correctamente antes de liberar KVM; no interrumpir VMs de terceros. Cerrar sesión y volver a entrar para aplicar los grupos. Si Gitleaks no se instaló, instalarlo desde una fuente oficial antes de validar publicaciones.

```bash
cd "$HOME/raiz-e00"
cat .raiz-pc
vagrant --version
VBoxManage --version
git --version
python3 --version
gitleaks version
id
free -h
df -h .
vagrant box add bento/debian-13 --provider virtualbox
```

Resultado: `pc1`, versiones disponibles y box instalada. Si VBoxManage no funciona, revisar virtualización, módulos del kernel, encabezados y Secure Boot; no desactivar medidas de seguridad del equipo como solución automática.

### 2.3 P1: generar la identidad común del equipo

**PC1, raíz del repositorio:**

```bash
make secretos
ls -ld "$HOME/.raiz"
ls -l "$HOME/.raiz/ansible_ed25519" 
ssh-keygen -lf inventario/llave_ansible.pub
```

La generación usa `umask 077`, OpenSSL y ssh-keygen. La clave privada y `secretos.yml` permanecen en `~/.raiz/`; la pública se copia a `inventario/llave_ansible.pub`. Si ya existe `secretos.yml`, el script no cambia sus contraseñas: solamente agrega las claves de red faltantes. No regenerar de forma independiente en PC2 y PC3: se rompería la identidad compartida. No mostrar ni enviar el contenido del archivo privado en canales públicos.

**Sincronización imprescindible:** si la clave pública recién generada difiere de la del repo, los tres clones deben recibir la nueva pública antes de aprovisionar. En un equipo con permiso de escritura y una rama acordada, revisar `git diff -- inventario/llave_ansible.pub`, agregar solo ese archivo, ejecutar Gitleaks sobre staged y publicar la actualización autorizada. Alternativamente usar un repositorio propio en una reconstrucción independiente. La privada nunca se agrega a Git. En cada PC comprobar la misma huella SHA256 de la clave pública. El Makefile ejecuta remotamente `git checkout` y `git pull --ff-only` de `RAMA` (por defecto `main`); por eso copiar una clave solo de forma local no garantiza consistencia.

```bash
git status --short
git diff -- inventario/llave_ansible.pub
# Solo si corresponde publicar la pública en la rama acordada:
git add inventario/llave_ansible.pub
gitleaks protect --staged --no-banner
# En versiones nuevas de Gitleaks, usar git --staged si procede.
```

El commit/push de la clave pública debe hacerse por el responsable del repositorio después del escaneo. Guardar la huella y SHA del commit. Si se reconstruye la instalación existente, usar su clave custodiada en lugar de crear otra sin coordinación.

### 2.4 Secretos y variables externas

Editar el archivo local con un editor seguro, sin copiar valores a documentos o historial de comandos. En Tailscale introducir la auth key emitida por el administrador de la tailnet. P3 debe registrar `nube_responsable` en el YAML privado (el generador no la crea) con el valor que le corresponda. No reutilizar las credenciales divulgadas previamente; rotarlas con un plan coordinado. Los roles no garantizan rotación automática de todas las cuentas existentes.

| Clave en secretos.yml | Finalidad |
|---|---|
| `secreto_tailscale_authkey` | Inscripción de nodos en la tailnet |
| `secreto_ldap_admin` | Administración de OpenLDAP |
| `secreto_ldap_bind_keycloak` | Lectura LDAP por Keycloak |
| `secreto_ldap_bind_correo` | Búsqueda LDAP para correo |
| `secreto_ldap_bind_nas` | Cuenta técnica prevista del NAS; Samba actual usa cuentas locales |
| `secreto_ldap_bind_zabbix` | Cuenta técnica prevista para Zabbix |
| `secreto_usuarios_prueba` | Contraseña común de cuentas de laboratorio |
| `secreto_keycloak_admin`, `secreto_keycloak_db` | Consola y base de datos Keycloak |
| `secreto_oidc_portal`, `secreto_oidc_webmail` | Secretos de clientes confidenciales |
| `secreto_dkim_privada` | Firma RSA de los mensajes |
| `secreto_buzones` | Buzón local de alertas |
| `secreto_samba_admin` | Cuenta técnica de lectura de Samba |
| `secreto_portal_db`, `secreto_portal_sesion` | Contraseña PostgreSQL y firma de sesión Flask |
| `secreto_respaldo_cifrado` | Reservado para respaldo cifrado (no implementado) |
| `secreto_windows_admin`, `secreto_ad_safemode` | Admin del dominio y recuperación DSRM |
| `secreto_zabbix_db`, `secreto_zabbix_admin` | Persistencia y consola de Zabbix |
| `secreto_wg_*`, `secreto_wst_ruta` | Credenciales privadas de transporte alternativo |
| `nube_responsable` | Matrícula del responsable de Azure; introducir localmente |

`secreto_windows_vagrant` es una variable opcional de inventario con valor de fábrica por defecto para la box; no confundir con la cuenta administradora del dominio ni con el usuario del anfitrión Windows. Las credenciales de la box sirven solo al laboratorio aislado. No abrir sus puertos a Internet. La llave del equipo se utiliza para SSH al laboratorio; las contraseñas personales de Microsoft no se necesitan.

### 2.5 P2 y P3: instalar los anfitriones Windows

En cada Windows, abrir PowerShell como administrador. Instalar Git primero si no está disponible. La ejecución inicial del bootstrap debe hacerse desde un clon temporal fuera de `C:\raiz`, porque el script crea ese destino si no existe. Si `C:\raiz` ya existe, comprobar que es el repositorio correcto. Se necesita la pública Ed25519 de P1, no la privada ni su contraseña de Microsoft.

```powershell
winget install -e --id Git.Git
# Si git no aparece, abrir una nueva terminal administrativa.
Set-Location $HOME
git clone https://github.com/Hoffman99/raiz-e00.git raiz-bootstrap
Set-Location raiz-bootstrap
Set-ExecutionPolicy -Scope Process Bypass
$pub = (Get-Content .\inventario\llave_ansible.pub -Raw).Trim()
```

Solo PC2:

```powershell
.\scripts\bootstrap-windows.ps1 -Pc pc2 `
  -RepoUrl 'https://github.com/Hoffman99/raiz-e00.git' `
  -LlavePublica $pub
```

Solo PC3:

```powershell
.\scripts\bootstrap-windows.ps1 -Pc pc3 `
  -RepoUrl 'https://github.com/Hoffman99/raiz-e00.git' `
  -LlavePublica $pub
```

El script instala VirtualBox, Vagrant, Git y Tailscale con winget; habilita OpenSSH Server, define PowerShell como shell remoto y coloca la pública en `C:\ProgramData\ssh\administrators_authorized_keys`. En Windows localizado puede ser necesario ajustar el nombre del grupo Administrators al grupo local equivalente si icacls falla; comprobar permisos restrictivos, no dar acceso a Everyone. El usuario del anfitrión que ejecuta Vagrant debe ser el mismo que recibirá las órdenes remotas, y pertenecer al grupo administrativo previsto por el bootstrap. Ejecutar las descargas de las boxes con esa identidad.

```powershell
Set-Location C:\raiz
Get-Content .raiz-pc
Get-Service sshd
Get-Command git,vagrant
vagrant --version
$PSVersionTable.PSVersion
Get-PSDrive C
vagrant box add bento/debian-13 --provider virtualbox
```

Solo PC3, adicionalmente:

```powershell
vagrant box add gusztavvargadr/windows-server-2025-standard `
  --provider virtualbox
```

Comprobar VirtualBox desde su GUI o desde `C:\Program Files\Oracle\VirtualBox\VBoxManage.exe`. No reutilizar un perfil Vagrant de otro usuario sin revisar el registro de las VM y sus permisos. P2 y P3 deben comunicar a P1 el usuario real del anfitrión y su dirección de administración autorizada, no la contraseña.

## 3. Preparar la red y el acceso administrativo

### 3.1 Elegir modo de red

Hay dos modos implementados. El predeterminado es Tailscale, de acuerdo con ADR-002. El alternativo LAN se utiliza en un segmento de laboratorio controlado por el equipo. Se debe contar con autorización institucional para cualquier conexión externa; si la política de la red no permite un transporte, solicitar una red autorizada o realizar la práctica en otra conexión permitida. No asumir que el modo LAN concede permiso para sortear restricciones de red.

| Propiedad | tailscale | lan |
|---|---|---|
| Transporte de sedes | Tailscale, WireGuard | WireGuard en switch propio |
| Dirección de gestión de gateway | IP de sede, SSH 22 | PC física, puerto reenviado 2522 |
| Identidad de nodos | Auth key y etiquetas | Claves por par |
| Acceso PC1 a servicios | Rutas de tailnet | `make acceso` (TCP) |
| Nube | Nodo de tailnet | Par WireGuard del gateway de Xalapa, dentro de TLS (wstunnel, TCP 8080) |

### 3.2 Modo original: Tailscale

1. P1 crea o utiliza una tailnet exclusiva del laboratorio y agrega a los integrantes autorizados. En la consola aplicar la política del archivo `docs/tailscale-acl.hujson` (revisar los grupos/propietarios de etiqueta para la cuenta real). Las ACL limitan los flujos a los puertos del contrato y permiten aprobación de rutas con `autoApprovers`.
2. Crear una auth key reutilizable, efímera, preaprobada y con `tag:raiz` según el README. Guardarla en `secreto_tailscale_authkey`, fuera de Git. Comprobar caducidad.
3. En PC1 ejecutar `sudo tailscale up --accept-routes`. En Windows abrir Tailscale e iniciar sesión en la tailnet del equipo. Verificar que PC1, PC2 y PC3 estén conectadas.
4. Configurar los alias SSH como se explica en 3.4. Restringir el acceso de los anfitriones a las fuentes de administración autorizadas.
5. En PC1 seleccionar el modo: `make modo-red RED=tailscale`.

Tailscale no sustituye el DHCP/NAT local de cada VM. Los gateways anuncian rutas de sede, no todas las interfaces de las computadoras. El diseño original evita SNAT para conservar la IP de origen entre sedes.

### 3.3 Modo LAN: switch aislado del equipo

Conectar exclusivamente las interfaces Ethernet de PC1, PC2 y PC3 al switch del laboratorio; no conectar el servidor DHCP del proyecto a una red compartida de la universidad. PC1 tiene salida autorizada por una interfaz distinta. La red del switch es 192.168.77.0/24: PC1 .1, PC2 .2, PC3 .3. El script `scripts/raiz-red.sh` administra las IP, DHCP, DNS y NAT del segmento propio. Leer sus comentarios y verificar la interfaz antes de ejecutarlo: por defecto usa `enp1s0`, que no es necesariamente el nombre en una nueva PC. No ejecutar sobre un puente ni sobre la interfaz de salida a internet.

```bash
# PC1, raíz del repo
ip -br link
ip route show default
sudo apt install -y dnsmasq-base iptables sshuttle
sudo install -m 0755 scripts/raiz-red.sh /usr/local/bin/raiz-red
# Sustituir INTERFAZ por la Ethernet aislada del switch.
sudo env RAIZ_RED_IFACE=INTERFAZ raiz-red on
sudo env RAIZ_RED_IFACE=INTERFAZ raiz-red status
```

En PC2/PC3, Ethernet en DHCP, identificar la MAC de cada adaptador con `Get-NetAdapter` y su configuración con `Get-NetIPConfiguration`. En PC1 asignar las reservas con los subcomandos `raiz-red fijar` y los datos reales de cada adaptador; consultar `raiz-red reservas`. Renovar la concesión de la interfaz Ethernet en Windows o reconectar el cable. Comprobar que cada PC recibe la IP prevista. Las reservas se guardan en `/etc/raiz-red.conf`. Mantener el mismo valor de `RAIZ_RED_IFACE` en todas las llamadas.

En Windows, reglas entrantes limitadas al segmento aislado; revisar si ya existen antes de crearlas y restringir también cualquier regla SSH más amplia que haya habilitado el sistema. No habilitar puertos de la VM a internet. Ejecutar como administrador, únicamente si el switch pertenece al laboratorio:

```powershell
New-NetFirewallRule -Name raiz-ssh -DisplayName raiz-ssh `
  -Direction Inbound -Action Allow -Protocol TCP `
  -LocalPort 22 -RemoteAddress 192.168.77.0/24
New-NetFirewallRule -Name raiz-wireguard -DisplayName raiz-wireguard `
  -Direction Inbound -Action Allow -Protocol UDP `
  -LocalPort 51820 -RemoteAddress 192.168.77.0/24
New-NetFirewallRule -Name raiz-ssh-gw -DisplayName raiz-ssh-gw `
  -Direction Inbound -Action Allow -Protocol TCP `
  -LocalPort 2522 -RemoteAddress 192.168.77.0/24
```

No duplicar reglas existentes ni usar reglas abiertas a cualquier origen. La exposición de los puertos reenviados de VirtualBox debe revisarse también en PC1: el Vagrantfile escucha en 0.0.0.0, por lo que se debe limitar por firewall y aislar el laboratorio. Para el funcionamiento externo del modo alternativo se requiere una red autorizada que permita el transporte previsto en el proyecto; si no está autorizado, no habilitarlo. En PC1 seleccionar `make modo-red RED=lan`. El cambio de modo en una instalación existente puede requerir recargar los gateways para crear o retirar los reenvíos del Vagrantfile y coordinar la configuración de la nube; no basta modificar `.raiz-red`.

La red de túnel de LAN es 172.31.77.0/24: Xalapa .1, Coatepec .2, Córdoba .3 y nube .4. La configuración se genera a partir de `inventario/hosts.yml`, `general.yml`, `gateway/tasks/wireguard.yml`, `wg0.conf.j2` y `cloud-init.yaml.tftpl`. El funcionamiento completo (incluido el tramo a la nube dentro de TLS) está en 3.5.

### 3.4 Configurar SSH de PC1 hacia PC2 y PC3

La clave se utiliza para administrar los anfitriones Windows, no para sustituir WinRM dentro del DC. En PC1 editar `~/.ssh/config` y añadir estos bloques. Cambiar las direcciones por los nombres reales de Tailscale si se usa ese modo; para LAN los valores son los del switch. Reemplazar USUARIO_PC2 y USUARIO_PC3 por los usuarios locales reales.

```sshconfig
Host pc2
    HostName 192.168.77.2
    User USUARIO_PC2
    IdentityFile ~/.raiz/ansible_ed25519
    IdentitiesOnly yes
Host pc3
    HostName 192.168.77.3
    User USUARIO_PC3
    IdentityFile ~/.raiz/ansible_ed25519
    IdentitiesOnly yes
```

```bash
chmod 700 ~/.ssh
chmod 600 ~/.ssh/config
ssh pc2 'whoami'
ssh pc3 'whoami'
ssh -o BatchMode=yes pc2 'echo ok'
ssh -o BatchMode=yes pc3 'echo ok'
```

Confirmar las huellas de los anfitriones antes de aceptarlas. Se espera el usuario Windows correcto y `ok` sin petición de contraseña. Si falla, revisar servicio sshd, firewall, usuario, clave pública autorizada y permisos del archivo; no compartir contraseñas de Microsoft. El usuario anfitrión es distinto de `vagrant` dentro de una VM. `make prereq` exige autenticación no interactiva para orquestar Vagrant.

### 3.5 Cómo funciona el modo LAN por dentro

Esta sección explica cada pieza del modo LAN y por qué existe. Todas se probaron el 10 de diciembre de 2026 en la red de la universidad (RIUV), con `make verificar` completo al final.

**Por qué existe.** La red de la universidad no deja llegar al servidor de control de Tailscale (`controlplane.tailscale.com`), así que el modo original no puede ni iniciar. Las mediciones hechas desde la PC1 en RIUV fueron:

| Prueba | Resultado en RIUV |
|---|---|
| Tailscale | Sin acceso a su servidor de control |
| WireGuard UDP hacia Azure (puertos 51820 y 443) | Pasa el primer saludo; los paquetes de datos salen de la PC1 pero nunca llegan a Azure |
| TCP de salida a 80, 443 y 8080 | Permitido |
| TCP de salida a 22, 2053, 8443 y 9443 | Bloqueado |
| Tráfico entre PCs por el switch propio | No pasa por RIUV, así que no se ve afectado |

Antes de usar el túnel TLS en una red institucional, confirmar con el profesor o con el área de redes que está permitido. Una alternativa que no depende de RIUV es conectar solo la PC1 al hotspot de un celular: el resto del equipo sigue unido por el switch.

**Tramo 1: entre las tres PCs (UDP directo por el switch).**

1. `raiz-red on` en la PC1 da IP al switch (192.168.77.0/24) y comparte el internet de la Wi-Fi. PC2 y PC3 reciben siempre .2 y .3 por reserva de MAC.
2. Con `RAIZ_RED=lan`, el `Vagrantfile` agrega dos reenvíos de puerto a cada gateway, escuchando en todas las interfaces de la PC (`0.0.0.0`): UDP 51820 → 51820 (WireGuard) y TCP 2522 → 22 (SSH para Ansible). El 2522 se eligió fuera del rango 2200-2250 que Vagrant usa para sus propios SSH; con 2201 hubo choque.
3. `inventario/group_vars/gateways.yml` hace que, en modo LAN, Ansible entre a cada gateway por `IP_de_su_PC:2522`. Así puede configurar el túnel aunque el túnel todavía no exista.
4. El rol `gateway` (`tasks/wireguard.yml`) toma la llave privada de cada gateway de `secretos.yml` (`secreto_wg_<host>`) y calcula las públicas en el nodo de control con Python (`cryptography`, X25519). Así cada gateway conoce las públicas de los demás aunque se configure uno solo.
5. La plantilla `templates/wg0.conf.j2` genera `/etc/wireguard/wg0.conf`. La sección `[Interface]` lleva la dirección del túnel (172.31.77.x/24), el puerto 51820, MTU 1380 y la llave privada. Cada `[Peer]` lleva la llave pública del otro gateway, su `Endpoint` (IP del switch de su PC, puerto 51820), `AllowedIPs` (su IP de túnel y sus redes de sede) y `PersistentKeepalive = 25`. El keepalive mantiene abierta la entrada del NAT de VirtualBox.
6. **Origen de las rutas.** La plantilla usa `Table = off` y crea cada ruta con `PostUp = ip route replace <red> dev wg0 src <IP de sede>`. Sin eso, lo que sale del propio gateway (por ejemplo, su agente de Zabbix) llevaría como origen la IP del túnel (172.31.77.x). Las otras sedes no tienen ruta hacia esa red y no podrían responder; el 10 de diciembre eso dejó 3 agentes inactivos.

**Tramo 2: hacia la nube (WireGuard dentro de TLS).**

1. Solo el gateway de Xalapa (`wg_hub_nube`) tiene a la nube como par. Coatepec y Córdoba llegan a 10.20.1.0/24 pasando por Xalapa: su par de Xalapa incluye 172.31.77.4/32 y 10.20.1.0/24 en `AllowedIPs`.
2. Azure no puede iniciar una conexión hacia un gateway que está detrás del NAT de VirtualBox y del de la universidad. Por eso el gateway de Xalapa es quien inicia.
3. En el gateway de Xalapa, el servicio `raiz-wstunnel` (plantilla `raiz-wstunnel.service.j2`) escucha UDP en `127.0.0.1:51821` y manda ese tráfico dentro de una conexión TLS (WebSocket seguro) a `IP_pública_de_Azure:8080`. El par de la nube en `wg0.conf` tiene `Endpoint = 127.0.0.1:51821`, así que WireGuard le entrega sus paquetes a wstunnel sin saber que van envueltos.
4. En Azure, cloud-init instala el mismo binario (wstunnel v11.1.0, verificado con su SHA-256 `wst_sha256`) como servicio `raiz-wstunnel`. Escucha `wss://0.0.0.0:8080`, solo acepta conexiones cuya ruta HTTP empiece con el prefijo secreto `secreto_wst_ruta` y solo reenvía a `127.0.0.1:51820`, el WireGuard local de la VM.
5. El NSG de Azure abre TCP 8080 únicamente cuando `red_modo = lan` (bloque `dynamic "security_rule"` en `main.tf`). El 443 lo sigue usando el portal (Caddy).
6. Si la nube no existe (su nombre DNS no resuelve), el rol no agrega su par ni arranca wstunnel. El `Endpoint` usa la IP ya resuelta, no el nombre, para que `wg0` arranque aunque la nube se destruya después.

**Lado de la nube (cloud-init, `wg0.conf` de Azure).**

- `Address = 172.31.77.4/24`; un solo par: el gateway de Xalapa, con `AllowedIPs = 172.31.77.0/24, 10.10.0.0/16`.
- `Table = off` y `PostUp = ip route replace 10.10.0.0/16 dev wg0 src 10.20.1.10`, por la misma razón del origen de rutas.
- `/etc/wireguard/raiz-nube.nft`, cargado en `PostUp`, hace dos cosas:
  - **SNAT de los contenedores a 10.20.1.10.** Docker enmascara el tráfico de sus contenedores con la dirección principal de la interfaz de salida, que en `wg0` es 172.31.77.4, y Keycloak no sabría responderle. Sin esta regla, el botón Ingresar del portal tardaba 30 s y devolvía error 500, aunque `/salud` daba 200 y el ping funcionaba.
  - **Ajuste de MSS** a la MTU de la ruta (1380), para que las conexiones de los contenedores no manden segmentos que no caben en el túnel.

**Recorrido de un inicio de sesión en el portal, en modo LAN:**

1. El navegador abre `https://...cloudapp.azure.com` por internet, hacia Caddy en el puerto 443 de Azure.
2. Al pulsar Ingresar, el contenedor del portal pide a Keycloak su configuración OIDC (`http://10.10.1.20:8080/realms/litoralcafe/...`).
3. Ese paquete sale de la VM de Azure como 10.20.1.10 (SNAT), entra a `wg0`, wstunnel lo lleva por TLS al gateway de Xalapa, y WireGuard lo entrega en 10.10.1.0/24.
4. Keycloak responde a 10.20.1.10 por su gateway, y el camino inverso lo regresa al contenedor.
5. El portal redirige el navegador a Keycloak (10.10.1.20:8080). En la PC1 eso solo carga con `make acceso` abierto, porque Keycloak no está en internet.

## 4. Ajustar el repositorio antes de construir

### 4.1 Fuente de verdad y coherencia

En los tres anfitriones, trabajar sobre una versión acordada. PC1 usa `$HOME/raiz-e00`; PC2/PC3 usan `C:\raiz`. Verificar `git status --short` y `git rev-parse HEAD`. En Windows el script remoto hace fetch, checkout y pull de la rama elegida; no dejar cambios locales conflictivos. Si se utiliza una rama de ensayo publicada, PC1 debe estar en esa misma rama y pasar `RAMA=nombre` en los objetivos remotos. El objetivo `make up` no cambia automáticamente la rama local de PC1.

| Archivo | Qué revisar antes de construir |
|---|---|
| `inventario/hosts.yml` | IP, PC, RAM, CPU, discos, grupos y rutas |
| `inventario/group_vars/all/general.yml` | equipo e00, dominios, DNS, red y SSO |
| `.../all/aplicaciones.yml` | URL del portal, webmail opcional, Zabbix |
| `.../all/almacenamiento.yml` | Discos NAS, grupos, montajes y recurso |
| `.../all/correo.yml` | Parámetros del servicio de correo |
| `.../all/monitoreo.yml` | Parámetros de Zabbix y alertas |
| `.../all/nube.yml` | Región, tamaño VM, fecha de expiración |
| `.../gateways.yml` | Transporte SSH dependiente del modo |
| `.../linux.yml` | Usuario vagrant, llave, sudo, Python |
| `.../windows.yml` | WinRM 5985, NTLM, usuario inicial |
| `.../nube.yml` | Variables de conexión de nube |

La fecha `nube_expira` observada en el código es 2026-11-30, anterior a la prueba del 10 de diciembre. Antes de un nuevo despliegue, P3 debe acordar y actualizar la fecha para la nueva ventana de uso. Es una etiqueta administrativa, no un temporizador que destruye recursos por sí mismo. `nube_region` es northcentralus y SKU Standard_B2als_v2; si hay falta de capacidad, confirmar alternativas autorizadas, costo y compatibilidad. `portal_url` incorpora el equipo y región: si se cambian, alinear FQDN, OIDC y configuración de Caddy antes del despliegue.

## 5. Crear las VM y el nodo de control

### 5.1 Primera construcción, paso por paso

En PC1, en la raíz del repo. No ejecutar `make -j up`: la secuencia depende de pasos anteriores. El comando `make lab-up` sí paraleliza las tres PCs internamente.

```bash
cd "$HOME/raiz-e00"
make help
make prereq
make lab-up
make control
```

`make prereq` comprueba binarios, secretos, la llave pública, modo y acceso SSH a PC2/PC3. Esperar `pc2 alcanzable`, `pc3 alcanzable` y `Prerrequisitos OK`. `make lab-up` invoca Vagrant local y `scripts/remoto.ps1` en PC2/PC3. Vagrant descarga boxes si faltan, crea clones y configura interfaces, bootstrap y discos. Las máquinas pueden tardar mucho en el primer inicio; no interrumpir la promoción de Windows posteriormente. `make control` instala herramientas en ctl01 y copia la llave privada del equipo desde el montaje `/secretos` a `~/.ssh/raiz_ansible` con permisos adecuados.

### 5.2 Construir solamente una parte local (opcional)

Si cada integrante prepara su máquina antes de reunir el equipo, ejecutar localmente los comandos correspondientes. En Windows se requiere la pública correcta y `.raiz-pc` preparado. Estas acciones crean VM, no completan la integración.

```powershell
# PC2: crear sus cuatro VM
Set-Location C:\raiz
$env:RAIZ_PC = 'pc2'
$env:RAIZ_RED = 'tailscale' # o lan, según acuerdo
vagrant up ben-coa-gw01 ben-coa-mail01 ben-coa-nas01 ben-hua-srv01
vagrant status
```

```powershell
# PC3: crear sus tres VM
Set-Location C:\raiz
$env:RAIZ_PC = 'pc3'
$env:RAIZ_RED = 'tailscale' # o lan, según acuerdo
vagrant up ben-cor-gw01 ben-cor-dc01 ben-cor-mon01
vagrant status
```

```bash
# PC1: crear solo sus tres VM
cd "$HOME/raiz-e00"
make lab-up PCS=pc1
make control
vagrant status
```

Si las VM ya están creadas, `vagrant up` normalmente las inicia sin destruir discos. No borrar `.vagrant` para resolver problemas: contiene identificadores y discos del NAS. Mantener todos los anfitriones en el mismo modo.

### 5.3 Qué hace Vagrantfile

El Ruby lee YAML, reúne hosts repetidos en grupos y selecciona solo los de `RAIZ_PC` o `.raiz-pc`. Usa `bento/debian-13` o `gusztavvargadr/windows-server-2025-standard`, con posibilidad de sustituir boxes mediante variables de entorno. Define redes internas de VirtualBox, nombre `raiz-<host>`, RAM, CPU, linked_clone y discos adicionales según inventario. La NIC NAT inicial conserva salida a internet. Para gateways LAN configura puertos reenviados y la segunda red de Huatusco. Windows usa comunicador WinRM y bootstrap PowerShell. Linux instala la pública del equipo y rutas hacia el gateway. En control y gateways se monta el repo en `/raiz`; solo control monta el directorio de secretos en `/secretos` si existe.

Si la VM Windows se queda en pantalla negra con DXE_AP, el inventario actual ya fija 1 vCPU. No aumentar a 2 sin validar la combinación VirtualBox/Hyper-V/NEM. Si los discos del NAS no aparecen, comprobar su conexión al controlador SATA (variable `RAIZ_SATA`) y los archivos VDI; no usar wipefs destructivo para forzar la creación.

### 5.4 Comprobaciones de control

```bash
# PC1
vagrant ssh hq-xal-ctl01
```

```bash
# Dentro de ctl01
cd /raiz
ansible --version
tofu version
az version
k6 version
test -r /secretos/secretos.yml && echo 'Secretos accesibles'
test -r ~/.ssh/raiz_ansible && echo 'Llave accesible'
ls -l ~/.ssh/raiz_ansible
exit
```

No imprimir el YAML ni la clave privada. `aprovisionamiento/vagrant/preparar-control.sh` instala Ansible y colecciones de `configuracion/requirements.yml`, OpenTofu, Azure CLI y k6. `scripts/ansible.sh` fija `ANSIBLE_CONFIG`, localiza los secretos y llama al playbook con `-e @archivo` y `red_modo`. Es importante usarlo en carpetas compartidas porque Ansible puede ignorar su config automática si detecta permisos amplios.

## 6. P3: crear Azure antes de la configuración integrada

### 6.1 Autenticar y revisar plan

En una instalación nueva se necesita sesión Azure dentro de ctl01; por eso se usa la secuencia por partes y no `make up` directamente. P3 debe disponer de una suscripción autorizada (Azure for Students según diseño), cuota y permisos suficientes.

```bash
# PC1, raíz del repo
make azure-login
vagrant ssh hq-xal-ctl01
```

Completar el flujo de código de dispositivo en el navegador oficial de Azure y seleccionar la suscripción correcta. No compartir el código con terceros. Dentro de ctl01:

```bash
az account show --query '{name:name,state:state}' -o table
cd /raiz
bash scripts/tofu.sh validate
bash scripts/tofu.sh plan
exit
```

El script ejecuta `tofu init` antes del comando. Revisar el plan: en un despliegue limpio P1/P3 observaron 11 recursos. Confirmar costos, región, etiquetas, permisos y FQDN. No aplicar contra una suscripción ajena. Si el plan falla por variable `responsable`, añadir `nube_responsable` al archivo privado de P1 o suministrar el valor por el procedimiento autorizado de P3.

```bash
# PC1
make nube-up
vagrant ssh hq-xal-ctl01
```

```bash
# ctl01: solo mostrar salidas públicas concretas
cd /raiz
bash scripts/tofu.sh output portal_url
bash scripts/tofu.sh output ip_publica
exit
```

Si el FQDN resultante es distinto del configurado en `inventario/group_vars/all/aplicaciones.yml`, corregir la fuente y sincronizar antes de configurar Keycloak y portal. No publicar estado, plan sensible ni cloud-init renderizado. El estado `aprovisionamiento/nube/terraform.tfstate` contiene información sensible y se ignora en Git; custodiarlo con acceso restringido.

### 6.2 Qué crea OpenTofu y dónde modificarlo

`aprovisionamiento/nube/versions.tf` exige versión >=1.8.0 y <2.0.0 y proveedor azurerm ~>4.0. `main.tf` declara grupo de recursos, VNet, subred, NSG, asociación NSG-subred, IP pública estática, NIC, VM Linux, cuenta de almacenamiento, contenedor Blob y presupuesto del grupo. `variables.tf` define entradas, incluidas claves sensibles y selección de modo. `outputs.tf` devuelve FQDN, IP y nombres de almacenamiento. `cloud-init.yaml.tftpl` prepara la VM inicial, su identidad de red y conectividad. El NSG es el filtro de la nube: conservar cerrados los servicios internos. Caddy usa 80/443; la regla adicional de transporte prevista para LAN está condicionada al modo. La base PostgreSQL no se publica directamente. La VM se administra mediante la llave del equipo.

`scripts/tofu.sh` carga secretos como TF_VAR, calcula datos derivados, lee parámetros de nube desde YAML privado/público y toma ARM_SUBSCRIPTION_ID de la sesión de Azure CLI. `TF_DATA_DIR` apunta a `~/.cache/raiz-tofu` para ejecutar proveedores fuera del montaje de VirtualBox. El estado permanece en el repo local ignorado por Git. `make nube-up` aplica con autoapprove, así que revisar plan manualmente antes. El presupuesto y etiquetas no son garantía de corte automático del gasto.

## 7. Configurar la infraestructura con Ansible

### 7.1 Instalación completa (ruta recomendada)

**Desde PC1, después de Azure y con los 11 hosts creados:**

```bash
make config
make verificar
make idempotencia
```

La primera ejecución de `config` instala servicios, puede descargar imágenes grandes y reiniciar el DC. Esperar el PLAY RECAP, sin `failed` ni `unreachable`. La segunda convergencia debe mostrar `changed=0` si no hay desviaciones. No interpretar como éxito un proceso interrumpido ni un recap incompleto. En el traspaso se registran 11 agentes y 11 hosts sin cambios, pero hay que repetir estas pruebas en cualquier instalación nueva.

### 7.2 Configurar por partes, si se quiere aislar problemas

Desde PC1 ejecutar en orden. Se usa `LIMIT` para restringir hosts; `TAGS` puede restringir tareas, pero no instala dependencias omitidas. Es más seguro ejecutar el playbook completo para los hosts indicados que adivinar tags. Estos comandos no crean VM: deben existir y ser alcanzables. Para una primera instalación integrada, preferir la ejecución completa anterior; la secuencia fragmentada es una herramienta de diagnóstico y puede requerir una pasada final completa por los roles que comparten hosts (especialmente Zabbix y NAS).

```bash
# P1: gateways primero, luego identidad
make config LIMIT=gateways
make config LIMIT=hq-xal-idp01
# P2: correo, NAS y cliente Linux (con identidad lista)
make config LIMIT=ben-coa-mail01
make config LIMIT=ben-coa-nas01
make config LIMIT=ben-hua-srv01
# P3: AD necesita DNS y NAS
make config LIMIT=ben-cor-dc01
make config LIMIT=ben-cor-mon01
# P2/P3: portal necesita red, identidad y nube
make config LIMIT=nube-app01
# Pasada final: incluye control y agentes de todos los hosts
make config
make verificar
```

Si en la secuencia parcial un rol de agente se ejecuta antes del servidor Zabbix, el agente puede estar instalado pero todavía sin recibir comprobaciones activas. La pasada final configura el servidor y la API antes del conjunto de agentes. No excluir ctl01 en las pruebas finales.

### 7.3 Orden de site.yml

| Playbook | Función y dependencia |
|---|---|
| 00-red.yml | Base mínima de gateways y red; permite llegar a otras sedes |
| 10-identidad.yml | DNS, directorio y SSO; requerido por correo y portal |
| 20-base.yml | Configuración Linux común |
| 30-correo.yml | SMTP, submission, IMAPS, DKIM |
| 40-almacenamiento.yml | RAID, Samba, montaje de cliente Linux |
| 50-windows.yml | Bosque AD y unidad SMB de Windows |
| 60-monitoreo.yml | Servidor/API y agentes activos de todos los nodos |
| 70-portal.yml | Compose de portal en Azure |
| 80-respaldos.yml | Marcador de trabajo pendiente, no respaldo funcional |

Ansible renderiza plantillas Jinja2 usando inventario y variables privadas. Los módulos declarativos suelen comparar estado actual y deseado. Los `handlers` reinician o recargan servicios solo cuando una tarea notifica cambios. Los comandos imperativos necesitan guardas (`creates`, condiciones, comprobaciones previas, `changed_when`). `no_log` reduce exposición en salidas, pero no reemplaza permisos de archivos y protección de secretos.

## 8. P1: gateways, DNS, LDAP y Keycloak

### 8.1 Gateways y red entre sedes

**Requisitos:** tres gateways encendidos, redes internas creadas por Vagrant, PC1 con acceso SSH a PC2/PC3, modo de red acordado y nube creada si se va a integrar. Desde PC1:

```bash
make config LIMIT=gateways
vagrant ssh hq-xal-ctl01
```

Dentro de ctl01:

```bash
ip -4 addr
ip -4 route
ping -c 2 10.10.1.1
ping -c 2 10.10.17.1
ping -c 2 10.10.33.1
ping -c 2 10.10.49.1
ping -c 2 10.20.1.10
exit
```

En cada gateway usar `vagrant ssh <nombre>` desde el anfitrión que lo posee. Ejecutar `ip -br addr`, `ip -4 route`, `sysctl net.ipv4.ip_forward`, `sudo systemctl status raiz-mss`. Debe existir la IP de sede, el reenvío IPv4 debe valer 1 y las rutas deben permitir llegar a las demás sedes. En modo original `tailscale status` muestra el estado de pares y rutas; en LAN `sudo wg show` permite consultar estado de pares y último intercambio sin imprimir la clave privada. No utilizar el ping como único indicador de conectividad: las aplicaciones necesitan TCP y resolución de nombres. Las pruebas del proyecto deben ejecutarse desde ctl01.

**Archivos y explicación:** `gateway/tasks/main.yml` instala nftables, activa ip_forward de forma persistente en `/etc/sysctl.d/99-raiz.conf`, genera `/etc/raiz-mss.nft` y un servicio oneshot de systemd que adapta el MSS de las conexiones TCP reenviadas a la MTU de la ruta. Incluye las tareas del modo elegido. `gateway/tasks/tailscale.yml` mantiene el modo original con anuncios de rutas; `gateway/tasks/wireguard.yml` y sus plantillas gestionan el modo alternativo. `inventario/group_vars/gateways.yml` decide dirección y puerto administrativo: en LAN se puede configurar un gateway antes de que exista el túnel, usando el puerto 2522 del anfitrión. El túnel no modifica la IP asignada a los servidores. Si se cambia una IP o ruta, actualizar el inventario y revisar DNS, reglas y dependencias. No modificar las configuraciones generadas permanentemente a mano.

### 8.2 DNS de Xalapa (BIND)

**Requisitos:** gateway y ctl01 conectados, IP 10.10.1.20 y `secreto_dkim_privada` disponibles. Este secreto es necesario aun cuando el correo no se haya instalado, porque BIND publica la clave pública que deriva de él.

```bash
# PC1
make config LIMIT=hq-xal-idp01
vagrant ssh hq-xal-idp01
```

Dentro de idp01:

```bash
sudo systemctl status named --no-pager
sudo named-checkconf
sudo named-checkzone int.litoralcafe.mx /etc/bind/db.int.litoralcafe.mx
sudo named-checkzone lab.litoralcafe.mx /etc/bind/db.lab.litoralcafe.mx
exit
```

Desde ctl01 (entrar con `vagrant ssh hq-xal-ctl01`):

```bash
dig @10.10.1.20 ben-coa-mail01.int.litoralcafe.mx A +short
dig @10.10.1.20 ben-coa-nas01.int.litoralcafe.mx A +short
dig @10.10.1.20 lab.litoralcafe.mx MX +short
dig @10.10.1.20 lab.litoralcafe.mx TXT +short
dig @10.10.1.20 _dmarc.lab.litoralcafe.mx TXT +short
dig @10.10.1.20 raiz2026._domainkey.lab.litoralcafe.mx TXT +short
```

Esperar las IP 10.10.17.20 y 10.10.17.30, un MX del laboratorio y registros TXT SPF, DMARC y DKIM con `p=` no vacío. El registro DKIM contiene una clave pública, no la privada. Para DNS de aplicaciones, comprobar desde ctl01 que el servidor devuelve la información correcta antes de cambiar resolvedores.

`dns/tasks/main.yml` instala BIND, deriva la clave pública DKIM mediante OpenSSL y aplica plantillas. `named.conf.options.j2` establece opciones y reenviadores; `named.conf.local.j2` declara zonas; `zona-int.j2` genera registros de hosts a partir del inventario; `zona-correo.j2` publica el dominio de laboratorio. Los `validate` de Ansible llaman a named-checkconf y named-checkzone antes de reemplazar archivos. Las recargas se realizan mediante handlers. Para añadir un alias a una VM, modificar `alias_dns` en el inventario y repetir `make config LIMIT=hq-xal-idp01`. No publicar registros del dominio ficticio en el DNS de Internet sin control del dominio.

### 8.3 Directorio LDAP

El mismo comando anterior configura slapd en la máquina idp01. Su base es `dc=litoralcafe,dc=mx`; las ramas son `ou=personas`, `ou=grupos` y `ou=servicios`. Las personas se subdividen por sede. No confundir LDAP, el directorio, con Keycloak, que lo usa para emitir identidad a las aplicaciones.

En idp01:

```bash
sudo systemctl status slapd --no-pager
sudo ldapsearch -LLL -Y EXTERNAL -H ldapi:/// -b cn=config '(olcSuffix=*)' olcSuffix
```

Desde ctl01, consultar el directorio autenticándose con un usuario autorizado. `-W` pide contraseña interactivamente (consultar la clave correspondiente en el archivo privado sin pegarla en la terminal como argumento):

```bash
ldapsearch -LLL -x -H ldap://10.10.1.20:389 \
  -D 'cn=bind-correo,ou=servicios,dc=litoralcafe,dc=mx' -W \
  -b 'ou=personas,dc=litoralcafe,dc=mx' '(uid=imendoza)' dn uid mail
```

Debe aparecer el DN de imendoza, su uid y el correo del laboratorio. La contraseña para esta cuenta técnica corresponde a `secreto_ldap_bind_correo`. Si falta ldapsearch en el nodo desde el que se prueba, instalar `ldap-utils` o ejecutar la prueba automática. Una consulta anónima no debe enumerar las personas; la ACL permite el mínimo necesario para autenticación y acceso al Root DSE. LDAP se usa dentro de la red privada del proyecto; el puerto 389 no se publica en Internet.

`ldap/tasks/main.yml` preconfigura slapd mediante debconf, instala paquetes, usa LDAPI para configurar ACL de `cn=config`, crea OUs, usuarios `inetOrgPerson/posixAccount/shadowAccount`, contraseñas mediante operación LDAP, grupos `groupOfNames` y cuentas técnicas `cn=bind-<app>`. Las membresías se ajustan a un conjunto exacto. Las ACL bloquean lectura de hashes, permiten autenticación y conceden lectura a usuarios y cuentas técnicas. Los datos del caso están en `ldap/defaults/main.yml` y sus variables. Para agregar un usuario o modificar grupo, editar esa declaración, sincronizar y ejecutar configuración de idp01. Revisar las referencias a cuentas de demostración en Samba y AD: no son sincronización universal de cuentas. El usuario temporal tmp-jlopez está previsto con expiración 2027-02-28; comprobar cómo cada aplicación aplica esa restricción antes de afirmar que lo bloquea en todas.

### 8.4 Keycloak y MFA

Requisitos: Docker, LDAP accesible, resolución de nombres, URL pública del portal acordada y secretos de clientes. Keycloak 26.4 y PostgreSQL 17-alpine se declaran en `keycloak/defaults/main.yml`. El directorio del proyecto Compose es `/opt/keycloak`. Se prepara con la misma configuración de idp01.

```bash
# PC1
vagrant ssh hq-xal-idp01
```

```bash
# Dentro de idp01
cd /opt/keycloak
sudo docker compose ps
curl -fsS http://10.10.1.20:8080/realms/litoralcafe/.well-known/openid-configuration
exit
```

Esperar contenedores arriba y un JSON con issuer y endpoints. Desde un navegador con conectividad autorizada, entrar a `http://10.10.1.20:8080/admin`, usuario admin, clave `secreto_keycloak_admin`. Revisar realm `litoralcafe`, federación LDAP, clientes OIDC y SAML, roles y flujos de autenticación. Probar una cuenta de planta y una cuenta de TI (`rsolis`): la de TI debe solicitar configurar/usar OTP según el estado de inscripción. Usar una aplicación autenticadora propia de prueba. No mostrar QR, códigos de recuperación o secretos.

`keycloak/tasks/main.yml` crea directorios, renderiza `.env` (0600), Compose y JSON de realm; si cambia este último, el rol elimina los volúmenes de Keycloak para reimportarlo. Por ello un cambio de realm puede perder configuraciones manuales y datos locales de autenticación, incluido registro OTP. Antes de modificarlo, guardar la información que deba preservarse y acordar una ventana de mantenimiento. El JSON de realm contiene federación LDAP, mappers de grupos a roles, clientes y flujos. Su fuente es `templates/realm-litoralcafe.json.j2`, no los cambios que se hagan en la GUI. La consola usa HTTP dentro de la red privada del laboratorio; no se debe exponer públicamente. Keycloak es el emisor; el portal valida la identidad OIDC y las autorizaciones por roles; Zabbix usa SAML cuando se habilita.

### 8.5 Rol base y Docker

`base/tasks/main.yml` fija hostname, FQDN en `/etc/hosts`, zona horaria y DNS. Detecta dhcpcd/dhclient, recupera la ruta NAT si se perdió y evita que el cliente DHCP vuelva a eliminar la configuración DNS. En dhcpcd usa `resolv.conf.head`; no reescribe continuamente `resolv.conf` para evitar cambios falsos en cada ejecución. Después instala paquetes base. Si internet falla, revisar `ip route show default` y `cat /etc/resolv.conf` antes de diagnosticar apt.

`docker/tasks/main.yml` agrega la llave del repo oficial, el repositorio Debian, instala Docker CE, CLI, containerd y Compose v2, habilita el servicio y añade los usuarios declarados al grupo Docker. Ese grupo tiene privilegios equivalentes a administración del host; no añadir usuarios ajenos. Las aplicaciones se declaran en Compose; instalar Docker no equivale a instalar Keycloak, Zabbix o portal.

## 9. P2: correo, NAS y Huatusco

### 9.1 Configurar correo de Coatepec

Requisitos: `ben-coa-mail01` encendida en PC2, conectividad hacia 10.10.1.20, DNS y LDAP listos, claves DKIM y cuentas de servicio coherentes con HQ. Desde PC1:

```bash
make config LIMIT=ben-coa-mail01
```

En PC2, PowerShell:

```powershell
Set-Location C:\raiz
vagrant ssh ben-coa-mail01
```

Dentro de la VM de correo:

```bash
sudo systemctl status postfix dovecot opendkim --no-pager
sudo postfix check
sudo postconf -n
sudo ss -lntp | grep -E ':(25|587|993)\b'
sudo ls -ld /var/vmail
sudo stat -c '%U %G %a' /etc/dkim-raiz.pem
```

No mostrar archivos de mapas LDAP ni Dovecot que incluyan credenciales. La clave DKIM debe estar bajo control de opendkim con modo 600. Postfix SMTP escucha 25, submission 587 (TLS y autenticación), Dovecot IMAPS 993. El puerto 25 sirve también de relay interno a Zabbix conforme a las redes permitidas, no como relay público. El usuario `vmail` es una cuenta de sistema sin shell interactiva que posee los buzones de `/var/vmail`. Dovecot realiza autenticación y entrega local mediante LMTP; Postfix se ocupa de SMTP y consultas de destinatarios; OpenDKIM firma los mensajes de las redes internas. El puerto 587 exige STARTTLS y autenticación SASL delegada a Dovecot. El TLS de laboratorio puede usar certificados no confiables por defecto; validar identidad y huella del certificado en una práctica real, no deshabilitar validación globalmente.

**Prueba desde ctl01:**

```bash
# En PC1: vagrant ssh hq-xal-ctl01
cd /raiz
bash scripts/ansible.sh pruebas/verificar.yml -t correo
```

Se espera el mensaje «Envío SMTP y submission TLS/SASL, recepción IMAPS y firma DKIM verificados». La prueba automatizada crea y consulta mensajes con las cuentas de laboratorio. Para comprobar solo la negociación TLS sin autenticarse ni enviar correo:

```bash
openssl s_client -starttls smtp -connect 10.10.17.20:587 </dev/null
openssl s_client -connect 10.10.17.20:993 </dev/null
```

Los certificados y el resultado de negociación deben ser coherentes con el laboratorio. Para una prueba de cliente, configurar una cuenta de demostración con su dirección `usuario@lab.litoralcafe.mx`, IMAPS 993, SMTP 587 STARTTLS y contraseña de `secreto_usuarios_prueba`; utilizar solo identidades de prueba autorizadas. Enviar un mensaje entre dos cuentas, recibirlo y verificar la cabecera DKIM. El buzón local `alertas@lab.litoralcafe.mx` usa `secreto_buzones`. No confundir recepción IMAP con envío SMTP. El registro SPF identifica servidores remitentes; DKIM firma contenido y cabeceras; DMARC describe la política y la alineación de dominio. No afirmar que se puede intercambiar correo público con un dominio de laboratorio aislado.

**Configuraciones que se deben mantener en código:**

| Archivo del rol correo | Resultado y propósito |
|---|---|
| `tasks/main.yml` | Paquetes, usuario vmail, clave, plantillas, servicio submission y arranque |
| `templates/main.cf.j2` | `/etc/postfix/main.cf`: dominios, transporte, relay, TLS, milter y mapas |
| `templates/raiz-ldap.cf.j2` | `/etc/postfix/raiz-ldap.cf`: consulta de destinatarios LDAP, privado |
| `templates/raiz-local.j2` | Mapa de destinatarios locales |
| `templates/dovecot.conf.j2` | `/etc/dovecot/dovecot.conf`: IMAP, LMTP, autenticación y buzones |
| `templates/alertas.j2` | Credencial del buzón local de alertas |
| `templates/opendkim.conf.j2` | `/etc/opendkim.conf`: parámetros de firma |
| `templates/redes-dkim.j2` | Redes de confianza para firma |
| `handlers/main.yml` | Reinicio de servicios que cambiaron |

Para cambiar el dominio de correo o selector DKIM revisar `general.yml`, variables de correo, DNS, cuentas LDAP y plantillas. Rotar DKIM requiere publicar la nueva clave pública en HQ y aplicar la privada correspondiente en correo de forma coordinada. Para modificar submission se cambia el bloque administrado en el rol, no `master.cf` solo a mano. Reaplicar configuración de correo y ejecutar las pruebas. No habilitar un open relay.

### 9.2 Crear RAID 5 en el NAS

Requisitos: VM `ben-coa-nas01` con sus cuatro discos virtuales extra de 2048 MiB, apartados para el RAID. El disco del sistema NO es miembro. En PC2, antes de configurar:

```powershell
Set-Location C:\raiz
vagrant ssh ben-coa-nas01
```

```bash
# NAS, verificar antes de permitir la creación
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
sudo cat /proc/mdstat
exit
```

Esperar cuatro discos adicionales (`/dev/sdb` a `/dev/sde` según inventario). No usar estos nombres ciegamente en otro equipo: comprobar que corresponden a discos de datos nuevos. El rol detiene la instalación si encuentra particiones, tamaño inesperado o firmas. La creación se realiza por código, no ejecutando un mdadm manual sobre discos desconocidos.

```bash
# PC1
make config LIMIT=ben-coa-nas01
```

En NAS, después de configurar:

```bash
cat /proc/mdstat
sudo mdadm --detail /dev/md/raiz
findmnt /srv/raiz-nas
lsblk -f
df -h /srv/raiz-nas
```

Esperar RAID 5 con cuatro miembros, estado `[4/4] [UUUU]`, sistema ext4 montado en `/srv/raiz-nas`; si aparece sincronización inicial, esperar y comprobar su avance. Capacidad teórica útil: (4-1) x 2 GiB = 6 GiB antes de metadatos y filesystem. RAID 5 distribuye datos y paridad; tolera la pérdida de un miembro, no dos. Todos los VDI están en un anfitrión físico, por lo que no protegen contra la pérdida de PC2. RAID no reemplaza un respaldo.

`nas_raid/tasks/main.yml` instala mdadm, detecta si ya existe `/dev/md/raiz`, valida geometría con lsblk y firmas con wipefs en modo de consulta, crea arreglo únicamente si falta, comprueba nivel y miembros, registra UUID en `/etc/mdadm/mdadm.conf`, notifica regeneración de initramfs, crea ext4 sin `force` y monta mediante Ansible (`defaults,nofail`). `inventario/group_vars/all/almacenamiento.yml` contiene dispositivos, volumen y ruta. Para aumentar el tamaño de almacenamiento existente se requiere un procedimiento de migración; cambiar la cantidad en YAML no convierte automáticamente un arreglo ya creado.

### 9.3 Samba y permisos

El mismo `make config LIMIT=ben-coa-nas01` instala Samba y ACL después de RAID. El NAS ofrece el recurso `evidencias`; contiene carpetas `coatepec`, `huatusco`, `cordoba` en `/srv/raiz-nas/evidencias`. Las cuentas Samba de este repositorio se crean localmente en el NAS, con nombres y grupos equivalentes a los del caso; **no están unidas automáticamente al LDAP central ni al AD**. No confundir `secreto_ldap_bind_nas` reservado con una federación implementada.

| Cuenta de demostración | Grupos declarados |
|---|---|
| imendoza | planta-coatepec |
| preyes | planta-huatusco, calidad-exportacion |
| turibe | planta-cordoba, calidad-exportacion |
| raiz_nas | calidad-exportacion (lectura técnica) |

En NAS:

```bash
sudo systemctl status smbd --no-pager
sudo testparm -s
sudo pdbedit -L
ls -ld /srv/raiz-nas/evidencias/*
getfacl /srv/raiz-nas/evidencias/coatepec
```

Se espera carpeta por planta con grupo correspondiente, permiso 2770 (setgid para herencia de grupo) y ACL de lectura/ejecución para calidad-exportacion, incluida ACL por defecto. `nas_samba/tasks/main.yml` crea grupos y cuentas sin login de shell, usa pdbedit para detectar registros existentes, aplica smbpasswd solo para altas nuevas, crea carpetas, aplica ACL, renderiza smb.conf y valida con testparm antes de recargar smbd. Esta estrategia significa que cambiar `secreto_usuarios_prueba` o `secreto_samba_admin` en YAML no necesariamente cambia las cuentas Samba ya creadas; una rotación requiere procedimiento coordinado, no mera reaplicación.

Para comprobar desde un cliente Linux con smbclient instalado (o desde ctl01 si tiene el paquete):

```bash
smbclient -L //10.10.17.30 -U raiz_nas
smbclient //10.10.17.30/evidencias -U raiz_nas -c 'ls'
```

Ingresar la clave interactivamente, nunca en línea de comandos. Se debe poder listar las tres plantas. Para validar escritura y denegaciones, usar una cuenta de planta y crear únicamente un archivo temporal de prueba en su propia carpeta; no modificar evidencias de otros usuarios. La cuenta técnica solo debe leer. Si se instala un cliente nuevo, el recurso recomendado es SMB 3.1.1; no habilitar SMB1.

### 9.4 Huatusco como cliente del NAS

Requisitos: gateway con red Huatusco 10.10.33.0/24, DNS resolviendo el FQDN del NAS, Samba funcionando. Desde PC1:

```bash
make config LIMIT=ben-hua-srv01
```

En PC2:

```powershell
Set-Location C:\raiz
vagrant ssh ben-hua-srv01
```

```bash
# Dentro de Huatusco
findmnt /mnt/raiz-evidencias
findmnt -t cifs
ls -l /mnt/raiz-evidencias
sudo stat -c '%U %G %a' /etc/samba/raiz-evidencias.cred
```

El montaje debe estar presente, con opciones de solo lectura y versión SMB 3.1.1. La credencial en `/etc/samba/raiz-evidencias.cred` pertenece a root con modo 0600. No imprimirla. `nas_cliente/tasks/main.yml` instala cifs-utils, escribe el archivo de credenciales y persiste el montaje con `ansible.posix.mount` y opciones `ro,nosuid,nodev,_netdev`. La ruta de montaje es `/mnt/raiz-evidencias`, el servidor `ben-coa-nas01.int.litoralcafe.mx` y recurso `evidencias`. Windows se configura por otro rol. Desde ctl01 ejecutar:

```bash
cd /raiz
bash scripts/ansible.sh pruebas/verificar.yml -t almacenamiento
```

La prueba comprueba estado del RAID, filesystem, montaje CIFS y lectura de las tres carpetas de planta. Si se cambia el nombre del recurso o ruta, editar `almacenamiento.yml` y revisar Samba, cliente Linux y cliente Windows; reaplicar en el orden servidor antes de clientes. No crear un segundo almacenamiento manual que quede fuera de Ansible.

### 9.5 Cuotas, NFS y respaldos: límites de la implementación

El playbook 40 menciona SMB/NFS y cuotas en su nombre, pero los roles revisados implementan RAID, ext4, ACL, Samba y montaje CIFS. No se identificó en esas tareas una implementación efectiva de NFS o cuotas. El playbook 80 solo contiene un debug explícito de pendiente de implementar. El contenedor Blob existe como recurso de nube, pero no prueba que se esté usando para respaldos cifrados. Documentar estos puntos como deuda técnica y no presentar pruebas ficticias. Para una reconstrucción de infraestructura se recrea el estado declarado; conservar o recuperar datos requiere otro mecanismo verificado de copia y restauración.

## 10. P3: Windows Server 2025, AD y Zabbix

### 10.1 Preparar el controlador de dominio

Requisitos: box Windows descargada, ben-cor-dc01 encendida en PC3, 1 vCPU, gateway Córdoba configurado, DNS HQ funcionando, cuenta inicial de la box y secretos Windows disponibles. P2 debe haber preparado Samba antes del montaje de Windows. Desde PC1:

```bash
make config LIMIT=ben-cor-dc01
```

El rol intenta primero autenticar al administrador del dominio. Si el dominio ya existe, no lo recrea. Si es un servidor independiente, cambia nombre a `ben-cor-dc01`, prepara la contraseña del administrador integrado, crea el bosque `ad.litoralcafe.mx` y NetBIOS `LITORAL`, instala DNS y reinicia. Después espera WinRM y usa las credenciales de dominio. No interrumpir el reinicio. La promoción completa tarda 30-40 min según el traspaso; no se midió reconstrucción completa de esta VM el 10 de diciembre.

El acceso de Ansible a Windows es WinRM TCP 5985 con NTLM y la cuenta prevista por inventario. La administración del anfitrión sigue siendo SSH; no confundir ambos niveles. La configuración de WinRM y las contraseñas de fábrica se limitan a un laboratorio aislado. Para validar, abrir la consola de la VM en PC3 y entrar con el administrador de dominio autorizado; ejecutar PowerShell administrativo dentro de Windows Server:

```powershell
Get-ADDomain | Select-Object DNSRoot,NetBIOSName
Get-ADForest | Select-Object Name,RootDomain
Get-ADUser turibe | Select-Object SamAccountName,Enabled
Get-ADOrganizationalUnit -Filter * | Select-Object Name
Get-DnsServerForwarder
Get-DnsServerZone | Where-Object ZoneType -eq Forwarder
Resolve-DnsName ad.litoralcafe.mx -Server 127.0.0.1
Resolve-DnsName ben-coa-nas01.int.litoralcafe.mx -Server 127.0.0.1
Get-Service WinRM
```

Esperar dominio correcto, cuenta turibe habilitada, OUs del caso y resolución del NAS. Los adaptadores del DC deben usar 127.0.0.1 y ::1 como DNS; el reenviador condicional de la zona interna y reenviador general apuntan a 10.10.1.20. BIND reenvía la zona de AD al DC; evitar configurar ambos para reenviar la misma zona incorrectamente y crear un bucle. El AD de este proyecto es un bosque separado del LDAP central; turibe se crea también en AD, no implica una sincronización LDAP-AD automática.

`windows_ad/tasks/main.yml` decide si crear bosque o configurar uno existente. `bosque.yml` protege un dominio existente ante credenciales incorrectas, cambia hostname, crea bosque con `microsoft.ad.domain` y espera cierre de WinRM tras reinicio. `dominio.yml` espera reconexión, ajusta DNS por adaptador, crea reenviadores mediante PowerShell idempotente, crea OU y usuario. `defaults/main.yml` define dominio, NetBIOS y unidades. No cambiar el nombre del dominio de un bosque existente solo editando una variable: planificar migración o reconstrucción con pérdida de estado explícitamente aceptada. Si la máquina ya pertenece a un dominio y no funciona la credencial configurada, diagnosticar acceso; no forzar una nueva promoción.

### 10.2 Montar NAS en Windows

`windows_smb/tasks/main.yml` almacena una credencial local en el perfil del administrador de dominio, utilizando `runas`, y mapea la unidad R: al recurso `\\ben-coa-nas01.int.litoralcafe.mx\evidencias`. Usa la cuenta técnica raiz_nas y `secreto_samba_admin`. La unidad se encuentra en ese perfil, no necesariamente en la sesión de cualquier usuario del dominio. En la sesión del administrador dentro del DC:

```powershell
Get-PSDrive -Name R
Get-ChildItem R:\
Test-NetConnection ben-coa-nas01.int.litoralcafe.mx -Port 445
```

Se deben listar las carpetas y tener acceso SMB. Si R no aparece, comprobar el perfil que inició sesión, DNS y credencial; el rol no mapea una unidad universal. Volver a aplicar el host solo después de confirmar dependencias. Desde ctl01:

```bash
cd /raiz
bash scripts/ansible.sh pruebas/verificar.yml -t windows
```

### 10.3 Zabbix servidor y base de datos

Requisitos: `ben-cor-mon01` encendida, gateway Córdoba y DNS operativos, Docker disponible, Keycloak si se usa SAML, relay SMTP de Coatepec accesible. Desde PC1:

```bash
make config LIMIT=ben-cor-mon01
```

El rol `docker` instala motor y Compose. `zabbix_servidor/tasks/main.yml` prepara un directorio Compose definido por `zabbix_directorio`, crea `.env` privado de PostgreSQL, renderiza Compose, levanta servidor, frontend y BD, espera la API 7.0 y cambia la contraseña inicial de Admin si corresponde. `certificado.yml` y `saml.yml` instalan el certificado de firma de Keycloak y configuran SAML cuando está habilitado. Para encontrar la ruta real, consultar `inventario/group_vars/all/monitoreo.yml` sin leer el .env secreto.

Desde ctl01 (o PC1 con acceso al laboratorio):

```bash
curl -fsS -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","method":"apiinfo.version","params":[],"id":1}' \
  http://10.10.49.30/api_jsonrpc.php
```

Se espera una versión que comience por 7.0. Iniciar sesión en `http://10.10.49.30` con Admin y el valor privado `secreto_zabbix_admin`. No utilizar la contraseña de fábrica después de configurar. Para consultar contenedores entrar al host y usar `sudo docker ps` (no mostrar `docker inspect` completo, que podría incluir secretos).

### 10.4 Autorregistro, agentes y alertas

La API de Zabbix es una interfaz JSON-RPC para crear y consultar configuración. `zabbix_api/tasks/main.yml` crea grupo de hosts, medio SMTP, asignación de correo a TI, acciones de autorregistro por metadato `raiz` más tipo `linux` o `windows`, plantillas activas por tipo y acción de alertas para severidad warning o superior. También crea cuentas/grupo de solo lectura para SAML si está habilitado. Los hosts no se registran manualmente en la interfaz. El ajuste `esc_period` se conserva por compatibilidad del módulo aunque la acción no sea de trigger.

Aplicar la configuración completa para incluir los 11 nodos:

```bash
# PC1
make config
make verificar
```

El rol `zabbix_agente` elige tareas Linux o Windows. Linux instala zabbix-agent2 y escribe `/etc/zabbix/zabbix_agent2.conf` con `ServerActive=10.10.49.30:10051`, `Hostname` igual al nombre del inventario y `HostMetadata=raiz linux`. Windows instala el MSI con las propiedades que exige el instalador, escribe la configuración de agente activo con `HostMetadata=raiz windows` y deja el servicio automático. La diferencia entre comprobaciones activas y pasivas es que el agente activo consulta al servidor y le envía datos, evitando que el servidor tenga que iniciar una conexión entrante a cada cliente para esas comprobaciones.

Desde una VM Linux:

```bash
systemctl status zabbix-agent2 --no-pager
journalctl -u zabbix-agent2 -n 30 --no-pager
```

Dentro del DC:

```powershell
Get-Service 'Zabbix Agent 2'
Test-NetConnection 10.10.49.30 -Port 10051
```

En la interfaz de Zabbix, Monitoring / Hosts, comprobar los 11 agentes activos y que los nombres coincidan con `inventario/hosts.yml`. Esperar a que transcurran los intervalos de autorregistro y recolección. Si hay nodos sin datos, verificar que el servidor pueda responder al origen, las rutas, hostname y metadatos. El relay de correo está en 10.10.17.20:25; las alertas se destinan a la cuenta TI del laboratorio. Comprobar correo y reglas de notificación antes de afirmar que funcionan. No generar una caída deliberada de servicios críticos durante operación de producción.

## 11. P2 y P3: desplegar portal de trazabilidad

### 11.1 Dependencias y puesta en marcha

P3 proporciona `nube-app01`, IP 10.20.1.10 y FQDN público; P1 proporciona Keycloak y conectividad privada; P2 proporciona Flask, PostgreSQL y Caddy. La URL esperada en la configuración e00 es `https://raiz-e00-trazabilidad.northcentralus.cloudapp.azure.com`. Confirmar salida de OpenTofu; no asumir que una IP pública anterior sigue vigente tras recrear recursos.

```bash
# PC1
make config LIMIT=nube-app01
make verificar
```

El playbook 70 ejecuta el rol portal. Este valida que portal_url sea HTTPS real, copia los archivos a `/opt/raiz/portal`, calcula un identificador de versión a partir de checksums, inspecciona si existe la imagen `raiz-portal:<versión>` y solo construye si falta. Renderiza `.env` en modo 0600 y usa `docker_compose_v2` con `compose.yml` y `compose.nube.yml`, esperando el estado de salud. Es importante que la base de datos y la aplicación estén en red interna de Compose; Caddy se encarga del HTTPS público. Cualquier cambio en el código de la aplicación debe llegar al repositorio y pasar por el rol, no copiarse únicamente al contenedor en ejecución.

Desde ctl01, entrar a la VM nube mediante la llave del equipo y la cuenta `raiz` (solo en la infraestructura autorizada):

```bash
ssh -i ~/.ssh/raiz_ansible raiz@10.20.1.10
cd /opt/raiz/portal
sudo docker compose -f compose.yml -f compose.nube.yml ps
sudo docker compose -f compose.yml -f compose.nube.yml logs --tail=30
exit
```

Antes de guardar logs, revisar que no contengan datos privados. Comprobar HTTPS desde PC1 o ctl01:

```bash
URL=https://raiz-e00-trazabilidad.northcentralus.cloudapp.azure.com
curl -fsS "$URL/salud"
curl -sS -o /dev/null -w '%{http_code}\n' "$URL/ingresar"
```

Esperar HTTP 200 para salud y una redirección a autenticación en Keycloak para Ingresar. No desactivar verificación TLS. La prueba de `/salud` comprueba acceso a la tabla de lotes, pero no garantiza que SSO funcione. La prueba automática incorporada el 10 de diciembre comprueba además la redirección de Ingresar. Si falla, revisar conectividad del contenedor hacia el emisor, URL, redirect URI y retorno de tráfico; el traspaso registra una corrección de SNAT/MSS que resolvió el error 500.

### 11.2 Probar SSO y permisos de planta

Desde PC1 con acceso privado a Keycloak (en modo LAN: dejar `make acceso` corriendo en otra terminal), abrir el portal público, pulsar Ingresar e iniciar sesión como imendoza (clave de usuario de prueba). La aplicación debe regresar al portal después de la autenticación. Capturar un lote ficticio de Coatepec y comprobar que aparece. Cerrar sesión y validar el alcance de una cuenta de calidad y una de TI. En la lógica del portal una cuenta de planta puede capturar en su propia planta; calidad consulta las tres y TI puede operar en todas. No usar datos de personas reales ni afirmar pruebas que no se hayan realizado. Si el navegador no alcanza el emisor privado, el HTTPS público del portal por sí solo no basta para iniciar sesión.

Flujo OIDC: el navegador inicia en Flask; la aplicación lo redirige a Keycloak; Keycloak consulta LDAP y autentica; el navegador regresa al callback con un código; el servidor del portal intercambia el código por tokens usando su identidad confidencial; valida la identidad y usa los roles para autorizar acciones. La cookie de sesión de Flask es distinta de la clave de cliente OIDC y de la contraseña PostgreSQL. El secreto de cliente no debe llegar al navegador.

### 11.3 Archivos de la aplicación y prueba local

| Archivo en `contenedores/portal` | Función |
|---|---|
| `app.py` | Aplicación Flask: salud, autenticación, sesión, consulta/captura de lotes |
| `requirements.txt` | Dependencias Python |
| `Dockerfile`, `.dockerignore` | Construcción reproducible de imagen |
| `compose.yml` | Servicios base y red interna de Compose |
| `compose.local.yml` | Exposición local de prueba |
| `compose.nube.yml` | Configuración para Azure y proxy |
| `Caddyfile` | Proxy HTTPS hacia la aplicación |
| `init.sql` | Esquema inicial de PostgreSQL |
| `templates/portal.html`, `static/portal.css` | Vista y estilo |

`portal/templates/portal.env.j2` define las variables privadas del despliegue. `OIDC_ISSUER` corresponde al realm, `OIDC_CLIENT_ID` a portal-trazabilidad, `OIDC_CLIENT_SECRET` a `secreto_oidc_portal`, `DATABASE_URL` a conexión con PostgreSQL, `SECRET_KEY` a firma de sesión y `POSTGRES_PASSWORD` a contraseña de base. La contraseña de DATABASE_URL y PostgreSQL debe ser la misma, codificada correctamente en URL si incluye caracteres especiales.

Para ensayar la aplicación sin crear Azure se necesita Docker Compose y acceso autorizado al emisor de prueba. En una computadora de desarrollo del equipo, crear un archivo de entorno privado fuera del repositorio con las variables indicadas; para el Compose local el host DB es `postgres:5432`, usuario `portal` y base `trazabilidad`. El README del portal indica callback permitido `http://localhost:8000/oidc/callback`. No reutilizar secretos de producción en pruebas separadas. Dentro de `contenedores/portal`:

```bash
docker compose --env-file /RUTA/PRIVADA/portal.env \
  -f compose.yml -f compose.local.yml up --build -d --wait
curl --fail http://localhost:8000/salud
docker compose --env-file /RUTA/PRIVADA/portal.env \
  -f compose.yml -f compose.local.yml down
```

Esto prueba la aplicación local con sus dependencias, no la conectividad Azure. `down` sin `-v` conserva volúmenes nombrados según Compose; no añadir `-v` salvo que se pretenda eliminar datos. Cuando se cambia el FQDN o callback de despliegue, alinear Keycloak, `aplicaciones.yml`, Caddy y el portal. Los cambios de estructura SQL en una base existente necesitan migraciones; `init.sql` no implica que una base persistente vaya a recrearse sin pérdida.

### 11.4 Certificado HTTPS del portal (Let's Encrypt)

Caddy obtiene el certificado solo, la primera vez que arranca, con Let's Encrypt (desafío `tls-alpn-01` por el puerto 443). Hechos que hay que conocer:

- **Límite:** 5 certificados por semana para exactamente el mismo nombre. Se recupera de a poco (aproximadamente uno cada 34 horas). Cada VM de nube nueva (`make nube-up` tras `make nube-down`, o `make rebuild HOST=nube-app01`) gasta uno, porque los certificados viven en un volumen Docker de esa VM. Reiniciar la VM o volver a correr `make config` no gasta.
- **Errores pasajeros:** el 10 de diciembre Let's Encrypt respondió "No such authorization". Caddy reintenta solo, pero con esperas cada vez más largas. Para reintentar de inmediato, desde ctl01:

```bash
ssh -i ~/.ssh/raiz_ansible raiz@10.20.1.10 'sudo docker restart $(sudo docker ps -qf name=caddy)'
```

- **Síntoma de que aún no hay certificado:** `curl` al portal falla con `TLSV1_ALERT_INTERNAL_ERROR`. Revisar `sudo docker logs <contenedor caddy>` y buscar `certificate obtained successfully`.
- Si se agota el límite de Let's Encrypt, Caddy intenta también con ZeroSSL; no se observó en este proyecto.

## 12. Verificación integrada y acceso de operación

### 12.1 Pruebas automáticas de aceptación

Desde PC1:

```bash
make verificar
make idempotencia
make estado
make escanear-secretos
```

| Comprobación | Evidencia esperada |
|---|---|
| Red, DNS, LDAP, SSO | `Red, DNS, LDAP y Keycloak OK` |
| Correo | `Envío SMTP y submission TLS/SASL, recepción IMAPS y firma DKIM verificados` |
| NAS | RAID de cuatro miembros, ext4 montado, lectura de las tres carpetas |
| Windows | `Active Directory y reenviador DNS verificados en BEN-COR`, unidad R y lectura |
| Portal | Salud HTTP 200 y redirección de Ingresar a Keycloak |
| Monitoreo | `Zabbix confirmó 11 agentes activos.` |
| Idempotencia | Segundo recap de los 11 hosts con changed=0 y sin fallos/inaccesibles |
| Secretos | Gitleaks sin hallazgos, revisión de los cambios staged antes de publicar |

`pruebas/verificar.yml` contiene los bloques etiquetados p1, p2, p3, correo, portal, windows, windows_smb, almacenamiento y monitoreo. Para repetir una prueba concreta, entrar a ctl01, `cd /raiz`, ejecutar `bash scripts/ansible.sh pruebas/verificar.yml -t ETIQUETA`. Sustituir ETIQUETA por una etiqueta real. Las pruebas no reemplazan la revisión de logs, el acceso humano a SSO y la verificación de persistencia.

### 12.2 Acceso desde PC1

En el modo Tailscale, PC1 acepta rutas del laboratorio según su política. En LAN, PC1 no obtiene automáticamente las rutas por tailnet. Para acceder por TCP a los servicios desde una PC1 autorizada, abrir otra terminal en la raíz del repo:

```bash
make acceso
```

Mantener el proceso abierto mientras se utiliza el navegador y cerrar con Ctrl+C. El objetivo usa sshuttle a través del gateway de Xalapa con la configuración de `vagrant ssh-config`. Solo TCP: para consultar DNS usar `dig +tcp @10.10.1.20 ...`. No usar este mecanismo como prueba de ICMP desde PC1. Las pruebas integradas siguen ejecutándose en ctl01.

### 12.3 Accesos del laboratorio (sin secretos)

| Servicio | Dirección / acceso | Cuenta y variable |
|---|---|---|
| Portal | FQDN HTTPS de Azure | usuarios de prueba / secreto_usuarios_prueba |
| Keycloak | 10.10.1.20:8080/admin | admin / secreto_keycloak_admin |
| LDAP | ldap://10.10.1.20:389 | cn=admin,dc=litoralcafe,dc=mx / secreto_ldap_admin |
| Bind LDAP | ou=servicios,dc=litoralcafe,dc=mx | cn=bind-APP / secreto_ldap_bind_APP |
| Correo | 10.10.17.20:587 y 993 | usuarios de prueba / secreto_usuarios_prueba |
| Buzón alertas | alertas@lab.litoralcafe.mx | secreto_buzones |
| Samba | //10.10.17.30/evidencias | raiz_nas / secreto_samba_admin |
| AD | consola VM o RDP autorizado 10.10.49.10 | LITORAL\Administrator / secreto_windows_admin |
| Zabbix | http://10.10.49.30 | Admin / secreto_zabbix_admin |
| Linux local | vagrant ssh NOMBRE desde su anfitrión | identidad Vagrant, sudo de laboratorio |
| Azure | SSH desde ctl01 a 10.20.1.10 | raiz, llave del equipo; sin contraseña |

Usuarios de demostración del traspaso: rsolis (TI, OTP), imendoza, preyes, turibe, lgarcia, tmp-jlopez. El acceso a Windows de la box es diferente del administrador de dominio. Los datos reales de autenticación se consultan únicamente en la custodia privada del equipo. No exponer estos servicios a una red pública.

## 13. Operación diaria, cambios y reconstrucción

### 13.1 Todos los objetivos de Makefile

| Objetivo | Acción |
|---|---|
| `help` | Lista objetivos documentados |
| `prereq` | Comprueba dependencias y SSH de anfitriones |
| `secretos` | Genera archivos privados si faltan y pública del equipo |
| `modo-red` | Escribe .raiz-red con el modo elegido |
| `up` | prereq, lab-up, control, nube-up, config, verificar |
| `lab-up` / `lab-down` | Crea o destruye VM de PCS seleccionadas |
| `pc1-up` / `pc1-down` | Vagrant local |
| `pc2-up` / `pc2-down` | Vagrant remoto de PC2 mediante PowerShell |
| `pc3-up` / `pc3-down` | Vagrant remoto de PC3 mediante PowerShell |
| `control` | Instala herramientas en ctl01 |
| `azure-login` | Autentica Azure en ctl01 |
| `nube-up` / `nube-down` | Aplica o destruye nube vía OpenTofu |
| `config` | Aplica site.yml (LIMIT y TAGS opcionales) |
| `verificar` | Ejecuta pruebas de aceptación |
| `idempotencia` | Dos aplicaciones de site.yml, comprueba cambios en segunda |
| `rebuild` | Reconstrucción de un host según inventario y tiempo |
| `estado` | Estado de VM y Tailscale; no valida todos los túneles |
| `acceso` | Abre acceso TCP desde PC1 vía gateway |
| `escanear-secretos` | Escanea historial con Gitleaks |
| `carga` | Ejecuta prueba k6 del portal desde ctl01 |
| `down` | Destruye nube y laboratorio |

Variables: `PCS` controla anfitriones; `RAMA` rama remota; `PC2_SSH` y `PC3_SSH` alias; `RED` modo; `LIMIT` grupo/host; `TAGS` selección de tareas; `HOST` destino de rebuild. Los objetivos de destrucción son irreversibles para los datos no respaldados. No ejecutar solo para observar su salida.

### 13.2 Cambiar una configuración de manera reproducible

1. Identificar el archivo fuente de la configuración (inventario, variable, plantilla, rol, Compose, app o OpenTofu). Registrar qué se cambia y sus dependencias.
2. Crear rama propia y editar únicamente la fuente, no guardar una modificación solo en la VM. Comprobar que no incluye secretos o estado privado. Revisar `git diff`.
3. En ctl01, ejecutar comprobación de sintaxis con `cd /raiz` y `bash scripts/ansible.sh configuracion/site.yml --syntax-check`. En PC1 `ruby -c Vagrantfile` si Ruby está instalado y `bash -n` para scripts modificados. En nube ejecutar el wrapper de `validate` y revisar `plan`. Para roles con efectos destructivos no asumir que check mode es universalmente seguro.
4. Aplicar en un entorno controlado, con `make config LIMIT=<host>` para un host concreto, o ejecución completa si el cambio afecta dependencias. No usar `LIMIT` para ocultar dependencias faltantes.
5. Ejecutar prueba individual y `make verificar`; confirmar persistencia tras reinicio únicamente cuando sea seguro. Ejecutar `make idempotencia` y revisar el recap completo, no solamente el código de salida.
6. Escanear staged e historial con Gitleaks, revisar cambios, commit pequeño y sincronizar los clones mediante la rama acordada. No sobrescribir trabajo ajeno.

Ejemplos: alterar un alias DNS se hace en `inventario/hosts.yml`; ajustar permisos Samba en `almacenamiento.yml` y plantilla smb.conf; modificar interfaz del portal en `contenedores/portal`; modificar roles de aplicación en realm y código del portal; cambiar RAM/vCPU en inventario y recargar la VM de forma controlada. No reiniciar todas las VM si solo cambió una plantilla de servicio.

### 13.3 Reconstruir una máquina local

Verificar que se pretende eliminar datos del host o que estos se hayan preservado. El comando `make rebuild` obtiene PC propietaria con `scripts/inventario.py`, ejecuta destroy/up local o remoto, aplica configuración del host y muestra tiempo transcurrido. Para ctl01 ejecuta además `make control`. Si se reconstruye un gateway, preparar acceso al mismo antes de aplicar roles. Si se destruye NAS, el arreglo recreado puede estar vacío. Si se reconstruye idp01, usuarios y realm declarados se recrean, pero no necesariamente cambios manuales ni OTP previamente inscrito. Si se reconstruye ctl01, autenticar de nuevo Azure cuando sea necesario.

```bash
# Ejemplo SOLO tras aprobar la destrucción de esta VM de laboratorio
make rebuild HOST=ben-hua-srv01
make verificar
```

No usar el comando para probar en un host con datos valiosos. `scripts/remoto.ps1` consulta la rama, selecciona el modo, ejecuta Vagrant y devuelve el código de salida de la última orden. Confirmar explícitamente que tanto destroy como up se completaron; una ejecución parcial podría enmascarar un fallo anterior.

### 13.4 Reconstruir nube y eliminar recursos

`make rebuild HOST=nube-app01` ejecuta `scripts/tofu.sh apply -replace=azurerm_linux_virtual_machine.app`: reemplaza solo la VM (conserva IP pública, red, NSG y almacenamiento) y después configura el portal. Esta revisión detectó que el wrapper descartaba el `-replace`. Se corrigió el 11 de diciembre (commit `babe00a`): ahora `apply` y `destroy` reenvían los argumentos extra. La medición de 317 s del 10 de diciembre sí fue un reemplazo real, porque el cloud-init había cambiado minutos antes y en Azure eso obliga a recrear la VM; sin ese cambio, el simulacro no habría reemplazado nada. Cada VM nueva pide un certificado HTTPS nuevo (ver 11.4). No borrar el estado ni crear recursos duplicados.

Para terminar el laboratorio, cuando ya se guardaron las evidencias y copias necesarias, P3 autoriza la destrucción de nube. Desde PC1:

```bash
make nube-down
vagrant ssh hq-xal-ctl01
```

Dentro de ctl01:

```bash
az resource list --tag proyecto=raiz -o table
az group list --query "[?starts_with(name,'raiz-')].name" -o tsv
exit
```

Según el procedimiento del repo, ambas consultas deben quedar vacías en la suscripción exclusiva del proyecto. Si existen otros equipos RAÍZ en la misma suscripción, filtrar por equipo antes de interpretar; no borrar sus recursos. Solo después de verificar nube vacía, y si se quiere eliminar también las VM locales, ejecutar `make lab-down`. `make down` realiza ambas destrucciones consecutivamente; la secuencia separada permite comprobar el estado antes de perder ctl01. No eliminar el archivo de estado para intentar detener la facturación. En modo LAN se apaga finalmente el DHCP/NAT del switch propio con `raiz-red off` usando la misma interfaz autorizada de 3.3. El apagado de una VM no garantiza que desaparezcan todos los costos asociados a discos, almacenamiento o IP.

### 13.5 Etiquetas (TAGS) para configurar o reconstruir por partes

`make config` acepta `TAGS=` (una etiqueta o varias separadas por comas, por ejemplo `TAGS=dns,ldap`) y `LIMIT=` (un host o grupo). Las etiquetas salen de `configuracion/playbooks/*.yml`. Ningún rol define etiquetas propias en sus tareas: con una etiqueta se ejecuta el rol completo.

| Etiqueta | Playbook | Hosts donde actúa | Qué aplica |
|---|---|---|---|
| `red` | 00-red.yml | gateways (hq-xal-gw01, ben-coa-gw01, ben-cor-gw01) | Rol `base` (sin resolvedor) + rol `gateway`: WireGuard o Tailscale, reenvío, rutas, wstunnel en el hub |
| `identidad` | 10-identidad.yml | hq-xal-idp01 | `base` + `dns` + `ldap` + `docker` + `keycloak` (todo idp01) |
| `dns` | 10-identidad.yml | hq-xal-idp01 | Solo BIND y las zonas |
| `ldap` | 10-identidad.yml | hq-xal-idp01 | Solo OpenLDAP (árbol, ACL, usuarios y grupos) |
| `docker` | 10-identidad.yml | hq-xal-idp01 | Solo Docker en idp01 (en mon01 Docker va con `monitoreo`) |
| `keycloak` | 10-identidad.yml | hq-xal-idp01 | Solo Keycloak: Compose, realm, federación LDAP y OTP |
| `base` | 20-base.yml | linux sin gateways, idp01 ni nube: ctl01, mail01, nas01, srv01, mon01 | Paquetes comunes, DNS del sistema, ruta a 10.0.0.0/8, SSH |
| `correo` | 30-correo.yml | ben-coa-mail01 | Postfix, Dovecot, OpenDKIM, alias de alertas |
| `almacenamiento` | 40-almacenamiento.yml | ben-coa-nas01 y ben-hua-srv01 | En nas01: RAID 5 y Samba. En srv01: montaje del NAS |
| `windows` | 50-windows.yml | ben-cor-dc01 | Bosque AD, DNS reenviador, OU, usuarios y unidad R: |
| `windows_smb` | 50-windows.yml | ben-cor-dc01 | Solo la unidad R: hacia el NAS |
| `monitoreo` | 60-monitoreo.yml | mon01 y **todos** los Linux y Windows | En mon01: Docker, Zabbix, PostgreSQL y API (autorregistro, alertas). En los demás: agente Zabbix |
| `portal` | 70-portal.yml | nube-app01 | Portal Flask, PostgreSQL, Caddy y certificado |
| `respaldos` | 80-respaldos.yml | nas01 y nube-app01 | Pendiente de implementar: solo muestra un aviso |

Ver la lista directamente del código, dentro de ctl01:

```bash
cd /raiz && bash scripts/ansible.sh configuracion/site.yml --list-tags
```

Ejemplos frecuentes desde PC1:

```bash
make config LIMIT=ben-cor-mon01 TAGS=monitoreo     # reconstruir Zabbix completo
make config LIMIT=ben-coa-mail01 TAGS=monitoreo    # solo el agente de mail01
make config LIMIT=hq-xal-idp01 TAGS=keycloak       # solo Keycloak
make config LIMIT=hq-xal-idp01 TAGS=dns,ldap       # BIND y LDAP
make config LIMIT=ben-coa-mail01 TAGS=correo       # correo
make config LIMIT=ben-coa-nas01 TAGS=almacenamiento
make config LIMIT=nube-app01 TAGS=portal
make config TAGS=red                               # los tres gateways
```

Cuidados:

- `TAGS=base` **no** toca gateways, idp01 ni la nube. Ahí el rol `base` corre con `red`, `identidad` o no aplica.
- `TAGS=monitoreo` sin `LIMIT` pasa por los 11 hosts (agentes). Con `LIMIT=ben-cor-mon01` reconstruye el servidor y el agente de mon01.
- Si un servicio se detuvo a mano (`docker compose down`, `systemctl stop`), basta su etiqueta: Ansible vuelve a dejarlo `started`. Si se borraron datos (`docker compose down -v`), el rol recrea la base y la configuración declarada. Lo que se hizo a mano y no está en el código se pierde.
- Después de cualquier reconstrucción parcial: `make verificar`.

### 13.6 Encender y apagar las VM en orden

El Makefile **no** tiene un objetivo para encender o apagar en orden. `make lab-up` enciende (o crea si no existen) todas las VM de las PCs de `PCS` en paralelo y sin orden. `make lab-down`, `make pcN-down` y `make down` **destruyen** las VM: no sirven para apagar.

**Por qué importa el orden.**

- Sin gateways no hay túnel entre sedes.
- Sin idp01 no hay DNS interno, LDAP ni Keycloak: el correo no valida usuarios y el portal no inicia sesión.
- El DC tarda varios minutos en arrancar AD.
- srv01 monta el NAS al arrancar, así que si arranca antes queda sin montaje.

**Comandos para una sola VM.**

- En PC1, desde la raíz del repo (`.raiz-pc` ya dice `pc1`):

  ```bash
  vagrant up <host>      # encender
  vagrant halt <host>    # apagar
  ```

- En PC2/PC3, en PowerShell:

  ```powershell
  powershell -File C:\raiz\scripts\remoto.ps1 -Accion up   -Maquina <host> -Red lan
  powershell -File C:\raiz\scripts\remoto.ps1 -Accion halt -Maquina <host> -Red lan
  ```

  Con Tailscale usa `-Red tailscale`. Ojo: el script hace `git pull` de la rama `main` antes de ejecutar.

- Desde PC1 hacia PC2/PC3 por SSH, sin ir a la otra PC (con los alias de 3.4):

  ```bash
  ssh pc2 'powershell -NoProfile -ExecutionPolicy Bypass -File C:\raiz\scripts\remoto.ps1 -Accion up -Maquina ben-coa-gw01 -Red lan'
  ```

**Encender (de arriba hacia abajo):**

| Paso | PC1 | PC2 | PC3 | Comprobar antes de seguir |
|---|---|---|---|---|
| 0 | Modo LAN: `sudo env RAIZ_RED_IFACE=INTERFAZ raiz-red on` | Cable al switch, IP .2 | Cable al switch, IP .3 | `raiz-red status`; ping 192.168.77.2 y .3 |
| 1 | hq-xal-gw01 | ben-coa-gw01 | ben-cor-gw01 | En hq-xal-gw01: `sudo wg show` con *handshake* reciente de cada par (Tailscale: `tailscale status`) |
| 2 | hq-xal-idp01 | | ben-cor-dc01 | `dig @10.10.1.20 sso.int.litoralcafe.mx +short`; Keycloak responde en 1 o 2 minutos |
| 3 | hq-xal-ctl01 | ben-coa-mail01, ben-coa-nas01 | ben-cor-mon01 | `cat /proc/mdstat` en nas01 con `[UUUU]` |
| 4 | | ben-hua-srv01 | | `findmnt` muestra el NAS montado |
| 5 | `make estado` y `make verificar` | | | Todas las pruebas en verde |

La nube no se enciende: sigue encendida mientras exista (y cobra). Si se destruyó, se recrea con `make nube-up` y `make config LIMIT=nube-app01`.

**Apagar (orden inverso):**

1. ben-hua-srv01 (PC2).
2. ben-coa-mail01, ben-coa-nas01 (PC2), ben-cor-mon01 (PC3), hq-xal-ctl01 (PC1).
3. hq-xal-idp01 (PC1), ben-cor-dc01 (PC3).
4. Gateways: hq-xal-gw01, ben-coa-gw01, ben-cor-gw01.
5. Modo LAN, en PC1: `sudo env RAIZ_RED_IFACE=INTERFAZ raiz-red off`.

**Atajos sin orden** (solo si no hay demostración en curso):

- Encender todo lo de una PC: `make lab-up PCS=pc2`.
- Apagar todo lo de una PC: `vagrant halt` en PC1, o `remoto.ps1 -Accion halt` en PC2/PC3.

**Si algo arrancó fuera de orden:**

- srv01 sin NAS: `sudo mount -a`.
- Los agentes de Zabbix y Postfix se recuperan solos cuando su dependencia vuelve.
- Si un servicio no se recupera: `make config LIMIT=<host> TAGS=<etiqueta>` (13.5).

## 14. Diagnóstico y resultados históricos

### 14.1 Árbol de diagnóstico

Antes de repetir una instalación comprobar: anfitrión encendido y espacio libre; estado Vagrant; IP y ruta por defecto de la VM; gateway; alcance entre sedes; DNS; puerto de servicio; proceso/contendor; autenticación y permisos; logs. No reinstalar toda la infraestructura por un único error. Aislar la falla con el menor cambio posible, luego volver a ejecutar el rol que la administra.

| Síntoma | Comprobación y corrección |
|---|---|
| `prereq` no alcanza PC2/PC3 | Verificar IP/alias, sshd, perfil de usuario, clave pública y firewall de anfitrión. `ssh -o BatchMode=yes pc2 'echo ok'`. |
| Gateway no accesible al iniciar LAN | Revisar IP del switch, modo y reenvío 2522 en Vagrant; comprobar que no se confunde con los puertos SSH automáticos 2200-2250. |
| apt informa `no longer has a Release file` | Revisar `ip -4 route show default`; la VM puede haber perdido DHCP NAT. Reaplicar rol base del host cuando esté accesible. |
| DNS desaparece al reiniciar | Revisar `resolv.conf.head` y `resolv.conf`; base conserva DNS frente a dhcpcd. No instalar servicios antes de tener resolución funcional. |
| Descargas apt interrumpidas | Restablecer una conexión permitida, repetir `make config LIMIT=HOST`. No desactivar verificación de firma de paquetes. |
| Imágenes Keycloak no descargan | En idp01, revisar conectividad, espacio y `sudo docker compose pull` desde `/opt/keycloak`, luego `make config LIMIT=hq-xal-idp01`. |
| DC en negro, DXE_AP | Confirmar 1 vCPU y compatibilidad VirtualBox/Hyper-V. Revisar consola y logs; no eliminar dominio como primera medida. |
| AD no resuelve internet fuera de la red de casa | Revisar `Get-DnsServerForwarder`; debe apuntar a BIND HQ y no al router anterior. Reaplicar dominio. |
| WinRM falla tras promoción | Esperar reinicio; comprobar rutas, credenciales de dominio y servicio. No crear un segundo bosque sobre el existente. |
| MSI de agente devuelve 1603 | Revisar log MSI y el rol; la propiedad SERVER es exigida incluso en instalación para comprobaciones activas. |
| Agentes activos sin datos | Verificar hostname, metadatos, puerto 10051 y retorno de rutas; P1 corrigió el origen de rutas del túnel. |
| Portal salud 200, Ingresar 500 | No basta verificar BD; revisar alcance de Keycloak desde nube y navegador, configuración OIDC y logs. P1 corrigió tráfico de retorno de contenedores. |
| Caddy no obtiene certificado | Verificar DNS público, NSG, 80/443, hora y logs. P1 resolvió un incidente transitorio reiniciando Caddy; no recrear repetidamente la VM. |
| RAID no se crea | Comprobar geometría y firmas con herramientas de lectura; el rol protege discos existentes. No borrar firmas o datos como atajo. |
| NAS deniega acceso | Revisar grupos, ACL, cuenta Samba, DNS y tipo de montaje; la cuenta técnica es solo lectura. |
| Nube no aplica | Revisar sesión `az account show`, región, cuota, variables, etiquetas y plan; no borrar estado. |
| Idempotencia falla | Localizar tareas con changed mayor que 0; distinguir cambio legítimo de tareas que no comparan estado. Repetir después de corregir. |
| `VERR_SVM_IN_USE` / `VERR_VMX_IN_USE` al encender una VM en PC1 | Hay una VM de KVM/QEMU encendida y ocupa la virtualización del procesador. El 11 de diciembre era `claude-cowork-vm` (modo Cowork de Claude Desktop): cerrar Claude Desktop lo resolvió. Buscar la causa con `ps -eo args \| grep [q]emu-system` y `sudo virsh list`, y apagar esas VM. Con `kvm.enable_virt_at_load=N` (ya configurado en PC1) el módulo KVM cargado no estorba; solo estorban las VM encendidas. |
| Ping a la nube funciona, pero el portal no llega a Keycloak | Es el origen de los contenedores (3.5): comprobar en Azure `sudo nft list table ip raiz_nube`. Desde un contenedor: `sudo docker exec <portal> python3 -c "import urllib.request; print(urllib.request.urlopen('http://10.10.1.20:8080', timeout=10).status)"`. |
| Túnel a Azure con saludo pero sin datos | La red tira el UDP de WireGuard hacia internet (3.5). En modo LAN debe usarse wstunnel: `systemctl status raiz-wstunnel` en hq-xal-gw01 y `sudo wg show wg0` (el par de la nube debe tener Endpoint 127.0.0.1:51821). |
| `make acceso`: el navegador no abre 10.10.x | Debe quedar corriendo en otra terminal (pide la clave de sudo). Solo lleva TCP: el ping no pasa y el DNS se consulta con `dig +tcp`. |
| Thunderbird advierte del certificado del correo | Es el certificado del laboratorio; aceptar la excepción solo para 10.10.17.20. |

### 14.2 Medidas registradas por P1 (10 de diciembre de 2026, red RIUV, modo LAN)

| VM reconstruida | Tiempo y condición (10 dic 2026) |
|---|---|
| ben-hua-srv01 | 231 s, sin fallas |
| nube-app01 | 317 s, nueva VM y certificado |
| ben-coa-nas01 | 403 s, RAID 5 y Samba; no demuestra restauración de archivos |
| ben-cor-gw01 | ~17 min, descarga apt interrumpida |
| ben-cor-mon01 | 1125 s, sin fallas |
| hq-xal-idp01 | ~32 min, descarga de imágenes interrumpida |
| ben-cor-dc01 | No probado, promoción AD estimada 30-40 min |

El mismo día: `make verificar` completo (incluida la prueba nueva de Ingresar) con "Zabbix confirmó 11 agentes activos."; `make idempotencia` con `changed=0` en los 11 hosts; `make escanear-secretos` sin hallazgos en 149 commits.

Mediciones anteriores (29-30 nov): config completa con VM ya creadas ~14 min, idempotencia dos corridas ~28 min, nube-up ~4 min, verificar ~3 min, reconstrucción hq-xal-gw01 111 s, hq-xal-ctl01 187 s, hq-xal-idp01 257 s. Las condiciones de red y cachés hacen que los tiempos no sean garantía. No existe medición total desde boxes sin descargar. El traspaso del 10 de diciembre reporta 11 agentes, changed=0 en 11 hosts y Gitleaks sin hallazgos en 149 commits. Costo informado: ~0.92 USD/día, no cotización actual. P1 reportó dos certificados consumidos para el mismo nombre el 10-11 de diciembre; revisar el límite vigente y logs de emisión antes de repetir solicitudes. No estimar certificados restantes como garantía.

## 15. Referencia rápida de todos los componentes de código

| Ruta | Uso |
|---|---|
| `README.md` | Entrada y requisitos originales; contrastar con este manual |
| `docs/contratos.md` | Interfaz entre responsables, datos, grupos y servicios |
| `docs/arquitectura.md`, `docs/as-built.md` | Diseño y ficha técnica; la ficha anterior puede contener datos históricos |
| `docs/runbook.md`, `docs/demostracion.md` | Operación, reconstrucción y demostración |
| `docs/adr/` | Decisiones de configuración, VPN, provisión, nube y contenedores |
| `coordinacion/traspaso-documentacion.md` | Cambios y mediciones del 10 dic |
| `scripts/bootstrap-pc1.sh` | Prepara Debian anfitrión |
| `scripts/bootstrap-windows.ps1` | Prepara Windows anfitrión y OpenSSH |
| `scripts/remoto.ps1` | Orquestación Vagrant remota |
| `scripts/raiz-red.sh` | Administra switch aislado propio |
| `scripts/generar-secretos.sh` | Secretos y llave pública |
| `scripts/ansible.sh` | Configuración, secretos y ejecución Ansible |
| `scripts/tofu.sh` | Variables, sesión y ejecución OpenTofu |
| `scripts/inventario.py` | Identifica PC que hospeda un host para rebuild |
| `scripts/as-built.py` | Genera ficha a partir del inventario y salidas de nube |
| `aprovisionamiento/vagrant/` | Bootstrap de Linux/Windows y herramientas de control |
| `aprovisionamiento/nube/` | Recursos Azure, variables, salidas y cloud-init |
| `configuracion/ansible.cfg` | Configuración del controlador Ansible |
| `configuracion/requirements.yml` | Colecciones requeridas |
| `configuracion/site.yml` | Orden de playbooks |
| `configuracion/playbooks/` | Separación de etapas |
| `configuracion/roles/` | Tareas, defaults, vars, handlers y plantillas de servicios |
| `contenedores/portal/` | Código y composición del portal |
| `pruebas/verificar.yml` | Pruebas de aceptación integradas |
| `pruebas/carga/` | Script y escenario k6 para portal propio |

Para regenerar as-built, el generador documenta ejecutar desde ctl01, después de nube-up, `tofu output -json` con el TF_DATA_DIR correspondiente y pasar el JSON a `scripts/as-built.py`. El JSON puede contener valores sensibles: guardarlo en un archivo temporal privado, revisar el Markdown resultante antes de publicarlo y eliminar la copia temporal. La ficha consultada todavía describía solo Tailscale y mostraba 2 vCPU del DC; el inventario actual prevalece. No publicar una ficha que presente esos valores antiguos como actuales.

## 16. Lista de aceptación de instalación limpia

Marcar únicamente después de ejecutar y comprobar en el laboratorio. Conservar registros redactados, versiones, commit y fecha.

- [ ] PC1 Debian preparada; VirtualBox, Vagrant, Git y Gitleaks funcionan.
- [ ] PC2 y PC3 preparadas; OpenSSH por llave funciona sin contraseña personal.
- [ ] Las tres PCs usan la misma pública, rama acordada y modo de red.
- [ ] Secretos privados presentes y custodiados; ninguna credencial real en Git.
- [ ] Se crean 10 VM locales según inventario; DC tiene una vCPU.
- [ ] Control contiene Ansible, colecciones, OpenTofu, Azure CLI y llave.
- [ ] Azure se crea desde plan revisado; FQDN coincide con el inventario.
- [ ] Gateways, rutas y resolución de HQ funcionando.
- [ ] LDAP autenticado y Keycloak/OIDC/OTP funcionan en cuentas de prueba.
- [ ] Correo entrega y recibe con firma DKIM y submission autenticado.
- [ ] NAS muestra cuatro miembros RAID y montaje ext4; ACL y SMB comprobados.
- [ ] Huatusco monta solo lectura; Windows tiene acceso de lectura a R:.
- [ ] AD, DNS y reenviadores funcionan.
- [ ] Zabbix registra 11 agentes activos; relay de alertas verificado.
- [ ] Portal HTTPS responde, Ingresar redirige, SSO y captura ficticia funcionan.
- [ ] `make verificar` completo sin fallos; idempotencia con recap limpio.
- [ ] Gitleaks limpio antes de publicar documentación y código.
- [ ] Se distingue recrear infraestructura de restaurar datos; respaldos pendientes documentados.
- [ ] Estado de nube y datos necesarios conservados; destrucción final verificada cuando proceda.

## 17. Glosario de operación

**IaC:** infraestructura como código. **Vagrant:** gestor de ciclo de vida de VM. **VirtualBox:** hipervisor. **Box:** imagen base. **Ansible:** automatización de estado. **Inventario:** hosts y grupos. **Playbook:** secuencia de tareas. **Rol:** módulo reutilizable de configuración. **Jinja2:** plantillas con variables. **Handler:** acción notificada por cambios. **Idempotencia:** repetir sin cambiar estado ya conforme. **OpenTofu:** gestión declarativa de infraestructura. **Estado:** asociación entre recursos de código y recursos reales. **NSG:** reglas de seguridad de red en Azure. **NAT/SNAT:** traducción de direcciones/origen. **MTU:** tamaño máximo de paquete; **MSS:** tamaño de datos de segmento TCP. **VPN:** red privada virtual. **LDAP:** protocolo de directorio. **DN:** identificador distinguido de entrada LDAP. **Bind:** autenticación en LDAP. **OIDC:** capa de identidad sobre OAuth 2.0. **SAML:** intercambio de aserciones de identidad. **MFA/OTP:** múltiples factores y código de un solo uso. **SMTP:** envío de correo; **IMAPS:** acceso a buzones con TLS; **LMTP:** entrega local. **SPF/DKIM/DMARC:** mecanismos de validación de remitente, firma y política de dominio. **RAID 5:** paridad distribuida, tolera un disco. **ACL:** permisos adicionales. **CIFS/SMB:** protocolo de archivos compartidos. **AD:** directorio de dominio Windows. **WinRM:** administración remota Windows. **Compose:** declaración de varios contenedores. **RTO:** objetivo de tiempo de recuperación. **RPO:** pérdida de datos tolerable. **NEM:** motor de ejecución de VirtualBox sobre virtualización de Windows. **Gitleaks:** escaneo de exposición de secretos.

## 18. Alcance de la revisión y fuentes

Fuentes principales: traspaso de P1, README, arquitectura, as-built, runbook, demostración, declaración de IA, inventario, Makefile, Vagrantfile, scripts y archivos de roles/planes consultados en GitHub. Se identificaron los commits c629a6e, ecfe137, 99829d7, 25cb32a, 0a48c00, 84d22fd, 2f1282c, d66f1f3, 7e0f3a2, 96b58ba y fe9a168 del cambio del 10 dic. Los comandos de comprobación manual son procedimientos para ejecutar, no salidas observadas por el autor.

**Limitaciones:** el manual se basa en revisión estática y no ha sido probado desde tres anfitriones vacíos por quien lo redacta. Algunas plantillas secundarias y detalles internos de roles no se revisaron íntegramente; se referencian sus archivos para consulta. Las versiones de todas las herramientas y el espacio total real no están registrados. El respaldo automatizado sigue pendiente, y se identificó una posible discrepancia del wrapper de rebuild de nube que debe corregirse/probarse antes del simulacro. No se realizó publicación en GitHub ni se ejecutó Gitleaks en el historial desde este entorno. Este manual documenta el montaje con el repositorio, no una reimplementación independiente de todo el código.
