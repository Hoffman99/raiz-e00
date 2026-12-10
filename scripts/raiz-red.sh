#!/usr/bin/env bash
# raiz-red · Convierte el puerto Ethernet de esta PC en la red local del equipo RAÍZ.
#   - Esta PC es la puerta de enlace 192.168.77.1: reparte IPs (DHCP), da DNS
#     y comparte el internet de la interfaz que tenga la ruta por defecto (el Wi-Fi).
#   - PC2 y PC3 reciben siempre la misma IP gracias a reservas por MAC.
# No usa NetworkManager (enp1s0 está fuera de él a propósito) y todo lo que crea
# lo quita al apagar.
#
# Uso:
#   raiz-red on                          enciende la red local
#   raiz-red off                         la apaga y deja todo como estaba
#   raiz-red status                      estado, equipos conectados y pruebas
#   raiz-red fijar <nombre> <MAC> <IP>   reserva una IP fija para una MAC (ej.: pc2 aa:bb:.. 192.168.77.2)
#   raiz-red reservas                    lista las reservas
set -euo pipefail

IFACE="${RAIZ_RED_IFACE:-enp1s0}"
RED="192.168.77"
GW="$RED.1"
PREFIJO=24
RANGO_INI="$RED.100"
RANGO_FIN="$RED.150"
RESERVAS=/etc/raiz-red.conf             # líneas: nombre MAC IP
PID=/run/raiz-red-dnsmasq.pid
LEASES=/var/lib/misc/raiz-red.leases
LOG=/var/log/raiz-red-dnsmasq.log
ESTADO=/run/raiz-red.estado             # guarda la interfaz de salida usada
TAG="raiz-red"

[ "$(id -u)" -eq 0 ] || exec sudo "$0" "$@"

wan() { ip route show default | awk '/default/ {print $5; exit}'; }

reservas_dnsmasq() {
  [ -f "$RESERVAS" ] || return 0
  { grep -vE '^\s*(#|$)' "$RESERVAS" || true; } | while read -r nombre mac ip; do
    echo "--dhcp-host=$mac,$ip,$nombre"
  done
}

borrar_reglas() {
  # Borra todas las reglas marcadas con el comentario raiz-red, en filter y en nat.
  for tabla in filter nat; do
    { iptables -t "$tabla" -S 2>/dev/null | grep -- "--comment $TAG" || true; } | sed 's/^-A /-D /' | while read -r regla; do
      eval iptables -t "$tabla" "$regla" || true
    done
  done
}

iniciar_dnsmasq() {
  # shellcheck disable=SC2046
  dnsmasq --conf-file=/dev/null \
    --interface="$IFACE" --bind-interfaces --except-interface=lo \
    --listen-address="$GW" \
    --dhcp-range="$RANGO_INI,$RANGO_FIN,12h" \
    --dhcp-option=3,"$GW" --dhcp-option=6,"$GW" \
    --dhcp-authoritative \
    --dhcp-leasefile="$LEASES" \
    --pid-file="$PID" \
    --log-facility="$LOG" --log-dhcp \
    $(reservas_dnsmasq)
}

parar_dnsmasq() {
  # Detiene el dnsmasq del proyecto (por su pid o, si se perdió el archivo, por su archivo de leases)
  # y espera a que suelte los puertos 53 y 67, para que un "on" inmediato no choque.
  local p
  p="$(cat "$PID" 2>/dev/null || true) $(pgrep -f -- "--dhcp-leasefile=$LEASES" || true)"
  for x in $p; do kill "$x" 2>/dev/null || true; done
  for _ in $(seq 1 25); do
    pgrep -f -- "--dhcp-leasefile=$LEASES" >/dev/null || break
    sleep 0.2
  done
  rm -f "$PID"
}

on() {
  if ip link show "$IFACE" | grep -q ' master '; then
    echo "ERROR: $IFACE es parte de un puente (master). No lo toco para no romper otra configuración." >&2
    exit 1
  fi
  local salida; salida="$(wan)"
  [ -n "$salida" ] || { echo "ERROR: no hay ruta por defecto (¿Wi-Fi conectado?)" >&2; exit 1; }
  [ "$salida" != "$IFACE" ] || { echo "ERROR: la salida a internet es $IFACE; conecta el Wi-Fi" >&2; exit 1; }

  ip link set "$IFACE" up
  ip addr replace "$GW/$PREFIJO" dev "$IFACE"
  sysctl -qw net.ipv4.ip_forward=1

  borrar_reglas
  iptables -t nat -A POSTROUTING -s "$RED.0/$PREFIJO" -o "$salida" -j MASQUERADE -m comment --comment "$TAG"
  iptables -I FORWARD 1 -i "$IFACE" -o "$salida" -j ACCEPT -m comment --comment "$TAG"
  iptables -I FORWARD 1 -i "$salida" -o "$IFACE" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT -m comment --comment "$TAG"
  iptables -I FORWARD 1 -i "$IFACE" -o "$IFACE" -j ACCEPT -m comment --comment "$TAG"
  iptables -I INPUT 1 -i "$IFACE" -p udp -m multiport --dports 53,67 -j ACCEPT -m comment --comment "$TAG"
  iptables -I INPUT 1 -i "$IFACE" -p tcp --dport 53 -j ACCEPT -m comment --comment "$TAG"

  parar_dnsmasq
  touch "$LEASES"
  iniciar_dnsmasq
  echo "$salida" > "$ESTADO"

  echo "Red RAÍZ encendida en $IFACE: puerta de enlace $GW, DHCP $RANGO_INI-$RANGO_FIN, internet por $salida."
  echo "Conecta PC2 y PC3 al switch (Windows en DHCP, como viene por defecto) y luego: raiz-red status"
}

off() {
  parar_dnsmasq
  borrar_reglas
  ip addr del "$GW/$PREFIJO" dev "$IFACE" 2>/dev/null || true
  rm -f "$ESTADO"
  echo "Red RAÍZ apagada: sin IP en $IFACE, sin DHCP y sin reglas de NAT del proyecto."
}

status() {
  echo "== Interfaz $IFACE"
  ip -br addr show "$IFACE"
  echo
  echo "== Servicios"
  if [ -f "$PID" ] && kill -0 "$(cat "$PID")" 2>/dev/null; then echo "DHCP/DNS: activo (pid $(cat "$PID"))"; else echo "DHCP/DNS: apagado"; fi
  if iptables -t nat -S POSTROUTING | grep -q -- "--comment $TAG"; then
    echo "Internet compartido: sí, por $(cat "$ESTADO" 2>/dev/null || echo '?')"
  else
    echo "Internet compartido: no"
  fi
  echo
  echo "== Equipos que pidieron IP (DHCP)"
  if [ -s "$LEASES" ]; then
    awk '{printf "  %-16s %-18s %s\n", $3, $2, $4}' "$LEASES"
  else
    echo "  (ninguno todavía)"
  fi
  echo
  echo "== Reservas fijas ($RESERVAS)"
  if [ -f "$RESERVAS" ] && grep -qvE '^\s*(#|$)' "$RESERVAS"; then
    grep -vE '^\s*(#|$)' "$RESERVAS" | while read -r nombre mac ip; do
      if timeout 2 bash -c "</dev/tcp/$ip/22" 2>/dev/null; then r="SSH OK"; else r="no responde al 22"; fi
      printf "  %-6s %-18s %-15s %s\n" "$nombre" "$mac" "$ip" "$r"
    done
  else
    echo "  (ninguna: usa  raiz-red fijar pc2 <MAC> $RED.2)"
  fi
}

fijar() {
  local nombre="${1:?nombre}" mac="${2:?MAC}" ip="${3:?IP}"
  [[ "$mac" =~ ^([0-9a-fA-F]{2}[:-]){5}[0-9a-fA-F]{2}$ ]] || { echo "MAC inválida: $mac" >&2; exit 1; }
  [[ "$ip" =~ ^192\.168\.77\.([2-9]|[1-9][0-9])$ ]] || { echo "IP fuera de 192.168.77.2-99: $ip" >&2; exit 1; }
  mac="$(echo "$mac" | tr 'A-F-' 'a-f:')"
  touch "$RESERVAS"
  sed -i "/^$nombre /d; / $mac /d; / $ip\$/d" "$RESERVAS"
  echo "$nombre $mac $ip" >> "$RESERVAS"
  echo "Reservado: $nombre ($mac) -> $ip"
  if [ -f "$PID" ]; then
    parar_dnsmasq; iniciar_dnsmasq
    echo "DHCP reiniciado. En esa PC: desconectar y conectar el cable, o en PowerShell: ipconfig /release; ipconfig /renew"
  fi
}

case "${1:-status}" in
  on) on ;;
  off) off ;;
  status) status ;;
  fijar) shift; fijar "$@" ;;
  reservas) cat "$RESERVAS" 2>/dev/null || echo "(sin reservas)" ;;
  *) sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
