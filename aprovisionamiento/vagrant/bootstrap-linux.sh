#!/usr/bin/env bash
# Bootstrap mínimo de las VM Linux (lo ejecuta Vagrant al crear la VM).
# Solo deja lo necesario para que Ansible entre desde hq-xal-ctl01:
#   1) llave pública del equipo en el usuario vagrant
#   2) ruta 10.0.0.0/8 (y 100.64.0.0/10) hacia el gateway de la sede
# Todo lo demás lo hace Ansible. Idempotente.
set -euo pipefail
GW="${1:-}"
LLAVE="${2:-}"

install -d -m 700 -o vagrant -g vagrant /home/vagrant/.ssh
touch /home/vagrant/.ssh/authorized_keys
if [ -n "$LLAVE" ] && ! grep -qF "$LLAVE" /home/vagrant/.ssh/authorized_keys; then
  echo "$LLAVE" >> /home/vagrant/.ssh/authorized_keys
fi
chown vagrant:vagrant /home/vagrant/.ssh/authorized_keys
chmod 600 /home/vagrant/.ssh/authorized_keys

if [ -n "$GW" ]; then
  cat > /etc/systemd/system/raiz-rutas.service <<UNIT
[Unit]
Description=RAIZ rutas hacia otras sedes via gateway local
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/sbin/ip route replace 10.0.0.0/8 via ${GW}
ExecStart=/usr/sbin/ip route replace 100.64.0.0/10 via ${GW}

[Install]
WantedBy=multi-user.target
UNIT
  # Un ifdown/ifup (o vagrant reload) borra las rutas de la interfaz y el servicio oneshot
  # no se vuelve a ejecutar: este gancho de ifupdown las repone cada vez que sube una NIC.
  cat > /etc/network/if-up.d/raiz-rutas <<HOOK
#!/bin/sh
[ "\$IFACE" = lo ] && exit 0
ip route replace 10.0.0.0/8 via ${GW} 2>/dev/null || true
ip route replace 100.64.0.0/10 via ${GW} 2>/dev/null || true
HOOK
  chmod 755 /etc/network/if-up.d/raiz-rutas
  systemctl daemon-reload
  systemctl enable --now raiz-rutas.service
  systemctl restart raiz-rutas.service
fi
echo "bootstrap RAIZ listo en $(hostname)"
