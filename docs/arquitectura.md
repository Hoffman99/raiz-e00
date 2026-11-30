# Arquitectura final · RAÍZ como Código

Fuente de los datos: `inventario/hosts.yml` (hosts, IPs y PCs), `docs/contratos.md` (servicios y puertos) y la Ficha Maestra v2.0 (sitios y bloques de red). GitHub dibuja los diagramas Mermaid directamente.

## 1. Red: sedes, PCs y VPN

Cada sede es una red interna de VirtualBox (`raiz-<sede>`) en la PC que la hospeda. Un gateway Debian por PC une su sede a la red Tailscale (WireGuard) como enrutador de subred, sin SNAT. La VM de Azure se une igual. Las demás VM salen a internet por la NIC1 (NAT de VirtualBox) y llegan a las otras sedes por la ruta `10.0.0.0/8` hacia su gateway.

```mermaid
flowchart LR
  subgraph PC1["PC1 · Debian 13 (P1)"]
    subgraph HQ["HQ-XAL · 10.10.0.0/20"]
      gw1["hq-xal-gw01<br/>10.10.1.1"]
      ctl["hq-xal-ctl01<br/>10.10.1.10<br/>Ansible · OpenTofu"]
      idp["hq-xal-idp01<br/>10.10.1.20<br/>DNS · LDAP · Keycloak"]
    end
  end
  subgraph PC2["PC2 · Windows (P2)"]
    subgraph COA["BEN-COA · 10.10.16.0/20"]
      gw2["ben-coa-gw01<br/>10.10.17.1 / 10.10.33.1"]
      mail["ben-coa-mail01<br/>10.10.17.20<br/>Postfix · Dovecot · OpenDKIM"]
      nas["ben-coa-nas01<br/>10.10.17.30<br/>RAID 5 · Samba"]
    end
    subgraph HUA["BEN-HUA · 10.10.32.0/20"]
      hua["ben-hua-srv01<br/>10.10.33.10<br/>cliente del NAS"]
    end
  end
  subgraph PC3["PC3 · Windows (P3)"]
    subgraph COR["BEN-COR · 10.10.48.0/20"]
      gw3["ben-cor-gw01<br/>10.10.49.1"]
      dc["ben-cor-dc01<br/>10.10.49.10<br/>AD ad.litoralcafe.mx"]
      mon["ben-cor-mon01<br/>10.10.49.30<br/>Zabbix 7.0"]
    end
  end
  subgraph AZ["Azure · NUBE · 10.20.0.0/16"]
    app["nube-app01<br/>10.20.1.10<br/>portal de trazabilidad"]
  end
  ts(("Tailscale<br/>WireGuard · tag:raiz"))
  gw1 --- ts
  gw2 --- ts
  gw3 --- ts
  app --- ts
  gw2 --- hua
  internet(("Internet")) -->|"443 / 80 (NSG)"| app
```

| Sitio | Bloque (Ficha) | Gateway | Rutas que anuncia |
|---|---|---|---|
| HQ-XAL | 10.10.0.0/20 | hq-xal-gw01 | 10.10.0.0/20, 10.10.240.0/20 |
| BEN-COA + BEN-HUA | 10.10.16.0/20, 10.10.32.0/20 | ben-coa-gw01 | 10.10.16.0/20, 10.10.32.0/20 |
| BEN-COR | 10.10.48.0/20 | ben-cor-gw01 | 10.10.48.0/20 |
| NUBE | 10.20.0.0/16 | nube-app01 (Tailscale en la VM) | 10.20.1.0/24 |

Control de acceso entre sedes (`docs/tailscale-acl.hujson`): sin SNAT, el tráfico llega con su IP de sede, así que la política permite entre `10.10.0.0/16` y `10.20.0.0/16` solo los puertos de la sección 2 de los contratos (22, 25, 53, 80, 389, 443, 445, 587, 993, 2049, 5985, 8080, 10050, 10051) e ICMP. Las rutas se aprueban solas con `autoApprovers`. MTU del túnel: 1280, con ajuste de MSS en los gateways.

## 2. Autenticación: directorio y SSO

```mermaid
flowchart LR
  u(("Usuario"))
  subgraph IDP["hq-xal-idp01"]
    ldap[("OpenLDAP<br/>dc=litoralcafe,dc=mx")]
    kc["Keycloak · realm litoralcafe<br/>MFA OTP para rol ti"]
  end
  portal["Portal (nube-app01)<br/>cliente OIDC portal-trazabilidad"]
  zbx["Zabbix (ben-cor-mon01)<br/>cliente SAML zabbix"]
  mail["Correo (ben-coa-mail01)<br/>Dovecot y submission 587"]
  ad["AD (ben-cor-dc01)<br/>ad.litoralcafe.mx"]
  kc -->|"federación, bind-keycloak"| ldap
  u -->|"1. entra"| portal
  portal -->|"2. OIDC por la VPN"| kc
  u -->|"entra"| zbx
  zbx -->|"SAML"| kc
  mail -->|"bind-correo, 389"| ldap
  ad -.->|"reenviador condicional int.litoralcafe.mx"| IDP
```

- Grupos LDAP (`ti`, `calidad-exportacion`, `planta-<sede>`) llegan como roles de realm (`realm_access.roles`).
- Keycloak no se expone a internet: el portal en Azure lo alcanza por Tailscale.
- DNS interno en 10.10.1.20: zona `int.litoralcafe.mx` generada del inventario; zona `lab.litoralcafe.mx` con MX, SPF, DMARC y DKIM `raiz2026`; `ad.litoralcafe.mx` se reenvía al DC.

## 3. Correo, monitoreo y respaldos

```mermaid
flowchart LR
  zbx["Zabbix server<br/>ben-cor-mon01:10051"]
  ag["Agente Zabbix 2 (modo activo)<br/>en todos los Linux y Windows"]
  mail["Relay SMTP<br/>ben-coa-mail01:25"]
  ti(("correo_ti"))
  db[("PostgreSQL del portal<br/>nube-app01")]
  nas[("NAS RAID 5<br/>ben-coa-nas01")]
  blob[("Azure Blob<br/>contenedor de respaldos")]
  ag -->|"registro automático (metadatos raiz)"| zbx
  zbx -->|"alertas"| mail --> ti
  db -->|"restic cifrado, por la VPN"| nas
  db -->|"restic cifrado"| blob
```

## 4. Flujo de construcción (`make up`)

```mermaid
flowchart LR
  a["make prereq"] --> b["lab-up<br/>Vagrant en PC1, PC2 y PC3 (en paralelo, por SSH)"]
  b --> c["make control<br/>hq-xal-ctl01"]
  c --> d["nube-up<br/>OpenTofu en Azure"]
  d --> e["config<br/>Ansible: red, identidad, base, correo, NAS, Windows, monitoreo, portal, respaldos"]
  e --> f["verificar<br/>pruebas/verificar.yml"]
```

`make down` destruye la nube (`nube-down`) y luego las VM de las 3 PCs. Los secretos viven fuera del repositorio, en `~/.raiz/`.
