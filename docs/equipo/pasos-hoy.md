# Pasos para hoy (orden sugerido)

## Persona 1 (PC1, Debian 13)
1. Crear la red de Tailscale, pegar `docs/tailscale-acl.hujson` en Access controls, invitar a P2 y P3, y generar la auth key (reutilizable, efímera, preaprobada, `tag:raiz`).
2. Crear el repo en GitHub (privado) y subir este código. Agregar a P2 y P3 como colaboradores, y proteger `main` (PR con 1 revisión).
3. `sudo bash scripts/bootstrap-pc1.sh`, cerrar sesión y entrar, `sudo tailscale up --accept-routes`.
4. `make secretos` (pegar la auth key), commit de `inventario/llave_ansible.pub`, push.
5. Pasar `~/.raiz/` a P2 y P3 por privado.
6. `vagrant up` (solo PC1), `make control`, `make config LIMIT=hq-xal-gw01,hq-xal-idp01`, y luego `make verificar`. Con eso, DNS, LDAP y Keycloak quedan listos para que P2 y P3 integren.
7. Configurar `~/.ssh/config` con los alias pc2/pc3 y correr `make prereq`.

## Persona 2 (PC2, Windows)
1. `scripts/bootstrap-windows.ps1 -Pc pc2 ...` y entrar a Tailscale.
2. `vagrant box add bento/debian-13 --provider virtualbox`.
3. En `C:\raiz`: `vagrant up`, y después preparar `ben-coa-gw01` como nodo de control de desarrollo (ver su prompt).
4. Pegar `docs/equipo/prompt-pc2.md` en su IA y avanzar en el orden: correo, NAS, portal, respaldos, carga.

## Persona 3 (PC3, Windows)
1. `scripts/bootstrap-windows.ps1 -Pc pc3 ...` y entrar a Tailscale.
2. Descargar las dos boxes (Debian 13 y Windows Server 2025): la de Windows pesa varios GB.
3. `vagrant up`, y después preparar `ben-cor-gw01` como nodo de control (completo).
4. Pegar `docs/equipo/prompt-pc3.md` en su IA y avanzar en el orden: nube, Windows, Zabbix, documentación.

## Al final del día
- Cada quien abre su PR; revisión cruzada (P1→P2, P2→P3, P3→P1).
- P1 corre `make up` completo desde la PC1, y luego `make idempotencia` y `make escanear-secretos`.
