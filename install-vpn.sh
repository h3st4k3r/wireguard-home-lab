#!/usr/bin/env bash
set -euo pipefail

clear
echo "=========================================="
echo "  INSTALADOR VPN + HARDENING PROFESIONAL"
echo "=========================================="
echo

if [[ $EUID -ne 0 ]]; then
  echo "Ejecuta como root"
  exit 1
fi

# --------------------------
# DATOS INTERACTIVOS
# --------------------------

read -rp "Dominio DuckDNS (sin .duckdns.org): " DUCKDNS_DOMAIN
read -rp "Token DuckDNS: " DUCKDNS_TOKEN

echo
read -rp "Puerto WireGuard (enter = 51820): " WG_PORT
WG_PORT=${WG_PORT:-51820}

read -rp "Red LAN (enter = auto detect): " LAN_CIDR

WAN_IF=$(ip route | awk '/default/ {print $5; exit}')
AUTO_LAN=$(ip -4 route | awk -v ifc="$WAN_IF" '$1 ~ /^[0-9]+\./ && $0 ~ ("dev " ifc) {print $1; exit}')
LAN_CIDR=${LAN_CIDR:-$AUTO_LAN}

echo
echo "Resumen configuración:"
echo "Dominio: ${DUCKDNS_DOMAIN}.duckdns.org"
echo "Puerto WG: $WG_PORT"
echo "LAN: $LAN_CIDR"
echo
read -rp "¿Continuar? (s/n): " CONFIRM
[[ "$CONFIRM" != "s" ]] && exit 0

# --------------------------
# INSTALACIÓN BASE
# --------------------------

apt update -y
apt full-upgrade -y
apt install -y wireguard nftables fail2ban unattended-upgrades auditd curl

# --------------------------
# SYSCTL
# --------------------------

cat >/etc/sysctl.d/99-vpn.conf <<EOF
net.ipv4.ip_forward=1
kernel.kptr_restrict=2
kernel.dmesg_restrict=1
EOF

sysctl --system

# --------------------------
# SSH (password sí, root no)
# --------------------------

sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication yes/' /etc/ssh/sshd_config
systemctl restart ssh

# --------------------------
# WIREGUARD
# --------------------------

mkdir -p /etc/wireguard
chmod 700 /etc/wireguard

wg genkey | tee /etc/wireguard/server.key | wg pubkey > /etc/wireguard/server.pub
wg genkey | tee /etc/wireguard/client.key | wg pubkey > /etc/wireguard/client.pub

SERVER_PRIV=$(cat /etc/wireguard/server.key)
SERVER_PUB=$(cat /etc/wireguard/server.pub)
CLIENT_PRIV=$(cat /etc/wireguard/client.key)
CLIENT_PUB=$(cat /etc/wireguard/client.pub)

cat >/etc/wireguard/wg0.conf <<EOF
[Interface]
Address = 10.20.0.1/24
ListenPort = ${WG_PORT}
PrivateKey = ${SERVER_PRIV}

[Peer]
PublicKey = ${CLIENT_PUB}
AllowedIPs = 10.20.0.2/32
EOF

chmod 600 /etc/wireguard/wg0.conf

systemctl enable wg-quick@wg0
systemctl start wg-quick@wg0

# --------------------------
# FIREWALL
# --------------------------

cat >/etc/nftables.conf <<EOF
flush ruleset

table inet filter {
  chain input {
    type filter hook input priority 0;
    policy drop;

    ct state established,related accept
    iif lo accept

    udp dport ${WG_PORT} accept
    ip saddr ${LAN_CIDR} tcp dport 22 accept
    iif "wg0" tcp dport 22 accept

    ip protocol icmp accept
  }

  chain forward {
    type filter hook forward priority 0;
    policy drop;

    ct state established,related accept
    iif "wg0" accept
  }

  chain output {
    type filter hook output priority 0;
    policy accept;
  }
}

table ip nat {
  chain postrouting {
    type nat hook postrouting priority 100;
    oif ${WAN_IF} ip saddr 10.20.0.0/24 masquerade
  }
}
EOF

systemctl enable nftables
systemctl restart nftables

# --------------------------
# DUCKDNS
# --------------------------

mkdir -p /opt/duckdns

cat >/opt/duckdns/update.sh <<EOF
#!/bin/bash
curl -s "https://www.duckdns.org/update?domains=${DUCKDNS_DOMAIN}&token=${DUCKDNS_TOKEN}&ip="
EOF

chmod 700 /opt/duckdns/update.sh

cat >/etc/systemd/system/duckdns.service <<EOF
[Unit]
Description=DuckDNS Update

[Service]
Type=oneshot
ExecStart=/opt/duckdns/update.sh
EOF

cat >/etc/systemd/system/duckdns.timer <<EOF
[Unit]
Description=DuckDNS Timer

[Timer]
OnBootSec=1min
OnUnitActiveSec=5min
Unit=duckdns.service

[Install]
WantedBy=timers.target
EOF

systemctl daemon-reload
systemctl enable --now duckdns.timer

# --------------------------
# CLIENTE
# --------------------------

cat >/root/client.conf <<EOF
[Interface]
PrivateKey = ${CLIENT_PRIV}
Address = 10.20.0.2/32

[Peer]
PublicKey = ${SERVER_PUB}
Endpoint = ${DUCKDNS_DOMAIN}.duckdns.org:${WG_PORT}
AllowedIPs = 10.20.0.0/24, ${LAN_CIDR}
PersistentKeepalive = 25
EOF

echo
echo "=========================================="
echo "INSTALACIÓN COMPLETA"
echo "=========================================="
echo
echo "1) Configura en el router redirección UDP ${WG_PORT} -> IP Debian"
echo "2) Usa /root/client.conf en el móvil"
echo
echo "Comprobación:"
echo "wg show"
echo "nft list ruleset"
