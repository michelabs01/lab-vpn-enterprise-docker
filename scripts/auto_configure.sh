#!/bin/bash
set -e
echo "[*] 1. Generazione chiavi crittografiche..."
GW_PRIV=$(docker exec wireguard-gw wg genkey)
GW_PUB=$(echo "$GW_PRIV" | docker exec -i wireguard-gw wg pubkey)
CL_PRIV=$(docker exec remote-employee wg genkey)
CL_PUB=$(echo "$CL_PRIV" | docker exec -i remote-employee wg pubkey)

echo "[*] 2. Configurazione interfaccia wg0 sul Gateway..."
docker exec wireguard-gw sh -c "ip link add dev wg0 type wireguard && ip address add 10.13.13.1/24 dev wg0 && echo '$GW_PRIV' > /tmp/priv && wg set wg0 listen-port 51820 private-key /tmp/priv peer '$CL_PUB' allowed-ips 10.13.13.2/32 && ip link set up dev wg0"

echo "[*] 3. Configurazione firewall e segmentazione (iptables)..."
docker exec wireguard-gw sh -c "iptables -t nat -A POSTROUTING -s 10.13.13.0/24 -j MASQUERADE && iptables -A FORWARD -i wg0 -d 172.20.10.0/24 -j ACCEPT && iptables -A FORWARD -i wg0 -d 172.20.20.0/24 -j DROP && iptables -A FORWARD -m state --state ESTABLISHED,RELATED -j ACCEPT"

echo "[*] 4. Configurazione tunnel e routing sul Client..."
docker exec remote-employee sh -c "ip link add dev wg0 type wireguard && ip address add 10.13.13.2/24 dev wg0 && echo '$CL_PRIV' > /tmp/priv && wg set wg0 private-key /tmp/priv peer '$GW_PUB' endpoint 172.20.0.10:51820 allowed-ips 10.13.13.0/24,172.20.10.0/24,172.20.20.0/24 persistent-keepalive 25 && ip link set up dev wg0 && ip route add 172.20.10.0/24 dev wg0 && ip route add 172.20.20.0/24 dev wg0"

echo "[+] Configurazione completata! Esegui ./scripts/test_lab.sh per verificare."
