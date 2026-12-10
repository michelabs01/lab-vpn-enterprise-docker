# 🏢 Lab VPN Enterprise & Micro-Segmentazione (WireGuard + Docker)

![Demo Animata VPN Enterprise](assets/vpn-enterprise-demo.gif)

## 🎯 Panoramica del Progetto (Per Recruiter & Hiring Manager)

Questo laboratorio simula l'infrastruttura di accesso remoto sicuro di un'azienda di medie dimensioni (**ACME Corp**), costruita interamente con tecnologie **Open-Source** e **Infrastructure-as-Code (Docker Compose)**.

* **Cosa dimostra per un profilo HR / Recruiter:** capacità di progettare una soluzione aziendale reale, documentarla in modo chiaro e renderla **100% riproducibile** con un solo comando su qualsiasi macchina Linux.
* **Cosa dimostra per un Technical Lead / Security Engineer:** padronanza dei protocolli VPN moderni (**WireGuard**), routing Linux (`ip route`), NAT/masquerading e **micro-segmentazione firewall (`iptables`)** per applicare il principio del *Minimo Privilegio* e prevenire movimenti laterali (*Lateral Movement*).

---

## 1. Introduzione Teorica: Perché una VPN Aziendale deve essere Segmentata?

Nelle aziende moderne, permettere ai dipendenti di lavorare da remoto (*Smart Working*) significa estendere il perimetro aziendale fino a casa loro. Tuttavia, collegarsi tramite VPN non deve significare avere accesso libero a tutta la rete interna:
* **Il rischio delle VPN piatte:** se il laptop di un dipendente viene compromesso, un attaccante potrebbe sfruttare il tunnel VPN per raggiungere server critici (database HR, contabilità, server di produzione).
* **La soluzione (Micro-Segmentazione):** il **Gateway VPN** agisce anche da **Firewall perimetrale interno**, instradando il dipendente solo verso le risorse necessarie al suo ruolo (es. la *Intranet*) e bloccando a livello di rete qualsiasi tentativo di accesso alle subnet riservate.

---

## 2. Architettura del Laboratorio

```mermaid
flowchart LR
    subgraph WAN [🌐 Rete Esterna / Internet - 172.20.0.0/24]
        EMP[💻 Remote Employee\n172.20.0.50\nwg0: 10.13.13.2]
    end

    subgraph GW_ZONE [🛡️ Perimetro Aziendale]
        GW[🔐 WireGuard Gateway + Firewall\nWAN: 172.20.0.10 | wg0: 10.13.13.1]
    end

    subgraph LAN1 [🟢 LAN Dipendenti - 172.20.10.0/24]
        WEB[🌐 Portale Intranet\n172.20.10.10]
    end

    subgraph LAN2 [🔴 LAN Riservata - 172.20.20.0/24]
        HR[🗄️ Server Critico HR\n172.20.20.10]
    end

    EMP == "🔒 Tunnel WireGuard UDP 51820" ==> GW
    GW -- "✅ ACCEPT (Traffico Autorizzato)" --> WEB
    GW -.-x |"❌ DROP (Bloccato da iptables)"| HR
```

---

## 3. Come Riprodurre il Lab (Guida Passo-Passo)

### Prerequisiti
* Sistema operativo **Linux** (Ubuntu / Debian / Kali) con **Docker** e **Docker Compose** installati.

### Step 1: Clona il repository ed entra nella cartella
```bash
git clone https://github.com/michelabs01/lab-vpn-enterprise-docker.git
cd lab-vpn-enterprise-docker
```

### Step 2: Avvia l'intera infrastruttura aziendale
```bash
docker compose up -d
```
* **Cosa succede dietro le quinte:** Docker crea le 3 reti isolate (`wan-net`, `lan-dipendenti`, `lan-server-critici`), avvia i 4 container e genera automaticamente le coppie di chiavi crittografiche WireGuard scambiandole in modo sicuro tra Gateway e Client.

### Step 3: Esegui i test di verifica (Tunnel & Segmentazione)
Attendi ~10 secondi per l'inizializzazione dei container, poi lancia lo script di test automatico:
```bash
chmod +x scripts/test_lab.sh
./scripts/test_lab.sh
```

---

## 4. Spiegazione Dettagliata dei Comandi & Regole Firewall

Per rendere il laboratorio didattico oltre che operativo, ecco cosa fanno i comandi principali configurati all'interno dei container:

| Comando / Regola | Ruolo nell'Infrastruttura | Spiegazione Semplice |
| :--- | :--- | :--- |
| `wg genkey \| tee private.key \| wg pubkey` | Crittografia WireGuard | Genera la chiave privata e ricava la chiave pubblica per autenticare il tunnel senza password. |
| `wg set wg0 listen-port 51820 ...` | Configurazione Tunnel | Apre l'interfaccia virtuale `wg0` (`10.13.13.0/24`) in ascolto sulla porta UDP `51820`. |
| `ip route add 172.20.10.0/24 dev wg0` | Routing sul Client | Dice al laptop del dipendente che per raggiungere le reti aziendali deve inviare i pacchetti dentro il tunnel `wg0`. |
| `iptables -t nat -A POSTROUTING -s 10.13.13.0/24 -j MASQUERADE` | NAT sul Gateway | Maschera gli IP della VPN con l'IP del Gateway quando comunicano con i server interni. |
| `iptables -A FORWARD -i wg0 -d 172.20.10.0/24 -j ACCEPT` | Firewall (Consenti) | Permette ai dipendenti in VPN di raggiungere la **Intranet** (`172.20.10.0/24`). |
| `iptables -A FORWARD -i wg0 -d 172.20.20.0/24 -j DROP` | Firewall (Blocca) | Blocca silenziosamente qualsiasi pacchetto diretto alla **LAN Riservata HR** (`172.20.20.0/24`). |

---

## 5. Risultato dei Test dal Vivo (Proof of Concept)

Eseguendo `./scripts/test_lab.sh` si ottengono tre evidenze immediate:
1. **Handshake WireGuard attivo (`wg show`):** conferma lo scambio crittografico avvenuto con successo tra `remote-employee` (`10.13.13.2`) e `wireguard-gw` (`10.13.13.1`).
2. **Accesso Intranet (`curl http://172.20.10.10`):** risponde con il portale aziendale interno.
3. **Blocco Server HR (`curl http://172.20.20.10`):** connessione scartata dal firewall `iptables`.

![Test Tunnel WireGuard e Micro-Segmentazione](assets/1-test-vpn-segmentazione.png)

---

## 6. Spegnimento e Pulizia del Laboratorio

Al termine dei test, puoi rimuovere tutti i container, le reti virtuali e i volumi temporanei con un solo comando:

```bash
docker compose down -v
```
