#!/bin/sh
apk add --no-cache wireguard-tools iproute2 iptables >/dev/null
echo "[*] Gateway pronto per la configurazione manuale."
tail -f /dev/null
