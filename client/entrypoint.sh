#!/bin/sh
set -e
apk add --no-cache wireguard-tools iproute2 curl iputils >/dev/null

mkdir -p /etc/wireguard /shared
if [ ! -f /etc/wireguard/private.key ]; then
  wg genkey | tee /etc/wireguard/private.key | wg pubkey > /shared/client_public.key
fi

echo "[*] Attesa chiave pubblica del gateway..."
while [ ! -f /shared/gw_public.key ]; do sleep 1; done
GW_PUB=$(cat /shared/gw_public.key)

ip link add dev wg0 type wireguard
ip address add 10.13.13.2/24 dev wg0
wg set wg0 private-key /etc/wireguard/private.key peer "$GW_PUB" endpoint 172.20.0.10:51820 allowed-ips 10.13.13.0/24,172.20.10.0/24,172.20.20.0/24 persistent-keepalive 25
ip link set up dev wg0

# Instrada il traffico aziendale dentro il tunnel VPN
ip route add 172.20.10.0/24 dev wg0
ip route add 172.20.20.0/24 dev wg0

echo "[+] Client Dipendente connesso al tunnel VPN Aziendale (10.13.13.2)!"
tail -f /dev/null
