#!/bin/bash
echo "=================================================="
echo "🔍 VERIFICA INFRASTRUTTURA VPN ENTERPRISE"
echo "=================================================="

echo -e "\n[1] Stato Handshake WireGuard sul Gateway:"
docker exec wireguard-gw wg show

echo -e "\n[2] Test Accesso Intranet Dipendenti (172.20.10.10 - Atteso: OK):"
docker exec remote-employee curl -s --connect-timeout 3 http://172.20.10.10

echo -e "\n[3] Test Accesso Server Riservato HR (172.20.20.10 - Atteso: BLOCCATO):"
if docker exec remote-employee curl -s --connect-timeout 3 http://172.20.20.10 >/dev/null; then
  echo "⚠️ ERRORE: Il server HR è raggiungibile!"
else
  echo "✅ OK: Connessione bloccata dal firewall di segmentazione (Zero-Trust)."
fi
echo ""
