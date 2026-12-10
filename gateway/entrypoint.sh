#!/bin/sh
set -e
apk add --no-cache wireguard-tools iproute2 iptables >/dev/null

mkdir -p /etc/wireguard /shared
if [ ! -f /etc/wireguard/private.key ]; then
  wg genkey | tee /etc/wireguard/private.key | wg pubkey > /shared/gw_public.key
fi

echo "[*] Attesa chiave pubblica del client..."
while [ ! -f /shared/client_public.key ]; do sleep 1; done
CLIENT_PUB=$(cat /shared/client_public.key)

ip link add dev wg0 type wireguard
ip address add 10.13.13.1/24 dev wg0
wg set wg0 listen-port 51820 private-key /etc/wireguard/private.key peer "$CLIENT_PUB" allowed-ips 10.13.13.2/32
ip link set up dev wg0

# Abilita routing e micro-segmentazione firewall aziendale
iptables -t nat -A POSTROUTING -s 10.13.13.0/24 -j MASQUERADE
iptables -A FORWARD -i wg0 -d 172.20.10.0/24 -j ACCEPT
iptables -A FORWARD -i wg0 -d 172.20.20.0/24 -j DROP
iptables -A FORWARD -m state --state ESTABLISHED,RELATED -j ACCEPT

echo "[+] Gateway VPN Aziendale attivo su wg0 (10.13.13.1) con segmentazione attiva!"
tail -f /dev/null
