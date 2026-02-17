#!/usr/bin/env bash
set -euo pipefail

NAME="${1:-}"
VPN_IP="${2:-}"

if [[ -z "$NAME" || -z "$VPN_IP" ]]; then
  echo "Uso: $0 <nombre> <ip_vpn>   ej: $0 vpn2catpc 10.20.0.3"
  exit 1
fi

WG_IF="wg0"
WG_CONF="/etc/wireguard/${WG_IF}.conf"
WG_DIR="/etc/wireguard"

ENDPOINT_HOST="CHANGEME.duckdns.org"
ENDPOINT_PORT="51820"
LAN_CIDR="192.168.1.0/24"
VPN_CIDR="10.20.0.0/24"

if ! [[ "$VPN_IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
  echo "IP inválida: $VPN_IP"
  exit 1
fi

umask 077
install -d -m 0700 "$WG_DIR"

PRIV="${WG_DIR}/${NAME}.key"
PUB="${WG_DIR}/${NAME}.pub"

if [[ -f "$PRIV" || -f "$PUB" ]]; then
  echo "Ya existe ${NAME}.key/.pub. Elige otro nombre o bórralos a mano."
  exit 1
fi

wg genkey | tee "$PRIV" | wg pubkey > "$PUB"

PEER_PUB="$(cat "$PUB")"
SERVER_PUB="$(cat "${WG_DIR}/server.pub")"
CLIENT_PRIV="$(cat "$PRIV")"

if grep -q "PublicKey = ${PEER_PUB}" "$WG_CONF"; then
  echo "Ese peer ya está en ${WG_CONF} (raro)."
else
  cat >> "$WG_CONF" <<EOF

# ${NAME}
[Peer]
PublicKey = ${PEER_PUB}
AllowedIPs = ${VPN_IP}/32
EOF
fi

systemctl restart "wg-quick@${WG_IF}"

OUT="/root/${NAME}-${WG_IF}.conf"
cat > "$OUT" <<EOF
[Interface]
PrivateKey = ${CLIENT_PRIV}
Address = ${VPN_IP}/32
DNS = 192.168.1.1

[Peer]
PublicKey = ${SERVER_PUB}
Endpoint = ${ENDPOINT_HOST}:${ENDPOINT_PORT}
AllowedIPs = ${VPN_CIDR}, ${LAN_CIDR}
PersistentKeepalive = 25
EOF

chmod 600 "$OUT"

echo "OK. Cliente generado: $OUT"
echo "Comprueba en servidor: wg show"
