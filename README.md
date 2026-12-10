# 🏢 Case Study: Implementazione di una VPN Enterprise Segmentata con WireGuard & Docker

![Demo Animata VPN Enterprise](assets/vpn-enterprise-demo.gif)

## 📋 Il Task Aziendale (Briefing)

> **Richiesta del Responsabile IT / Security (ACME Corp):**
> *"Abbiamo bisogno di una soluzione VPN semplice, open-source e sicura per permettere ai dipendenti in Smart Working di accedere al portale Intranet interno (`172.20.10.10`), impedendo però qualsiasi accesso diretto alla rete dei server critici HR/Contabilità (`172.20.20.10`). Prepara un ambiente di test riproducibile e documenta ogni passaggio."*

### 🎯 Cosa Andrò a Fare (Piano d'Azione)
Per soddisfare i requisiti di sicurezza (**riservatezza del traffico** + **principio del minimo privilegio**) e garantire la massima **riproducibilità**, realizzerò l'infrastruttura in 5 fasi:
1. **Provisioning dell'infrastruttura di rete (Docker Compose):** creare 3 reti virtuali isolate (`wan-net`, `lan-dipendenti`, `lan-server-critici`) e 4 container (Gateway VPN, Client Dipendente, Server Intranet, Server HR).
2. **Crittografia a chiave pubblica (WireGuard):** generare le coppie di chiavi asimmetriche per autenticare Gateway e Client senza password.
3. **Creazione del Tunnel (`wg0`):** configurare le interfacce virtuali e stabilire il tunnel cifrato UDP sulla porta `51820`.
4. **Routing & Micro-Segmentazione (`ip route` + `iptables`):** instradare il traffico aziendale nel tunnel e applicare regole firewall per consentire l'accesso solo alla Intranet, bloccando la subnet HR.
5. **Verifica & Audit (`wg show` + `curl`):** dimostrare che il tunnel trasporta dati cifrati e che il firewall applica correttamente l'isolamento.

---

## 🏗️ Architettura di Rete

```mermaid
flowchart LR
    subgraph WAN [Rete Esterna / Internet - 172.20.0.0/24]
        EMP[Remote Employee<br/>172.20.0.50<br/>wg0: 10.13.13.2]
    end

    subgraph GW_ZONE [Perimetro Aziendale]
        GW[WireGuard Gateway + Firewall<br/>WAN: 172.20.0.10 - wg0: 10.13.13.1]
    end

    subgraph LAN1 [LAN Dipendenti - 172.20.10.0/24]
        WEB[Portale Intranet<br/>172.20.10.10]
    end

    subgraph LAN2 [LAN Riservata - 172.20.20.0/24]
        HR[Server Critico HR<br/>172.20.20.10]
    end

    EMP == "Tunnel WireGuard UDP 51820" ==> GW
    GW -- "ACCEPT - Traffico Autorizzato" --> WEB
    GW -.-x |"DROP - Bloccato da iptables"| HR
```

---

## ⚡ Quickstart in 30 Secondi (Per Recruiter Tecnici)

Vuoi avviare e testare l'intera infrastruttura aziendale senza eseguire i passaggi manuali? Esegui questi 4 comandi su qualsiasi macchina Linux con Docker:

```bash
git clone https://github.com/michelabs01/lab-vpn-enterprise-docker.git && cd lab-vpn-enterprise-docker
docker compose up -d
sleep 8 && ./scripts/auto_configure.sh
./scripts/test_lab.sh
```

* **Cosa fa questo blocco:** avvia i 4 container e le 3 reti isolate, genera e scambia automaticamente le chiavi crittografiche WireGuard, applica le regole di micro-segmentazione `iptables` e verifica che la Intranet risponda mentre il server critico HR resti isolato.

---

## 🛠️ Guida Operativa Passo-Passo (Dal Primo all'Ultimo Comando)

### Fase 1: Clonazione e Avvio dell'Infrastruttura Base

```bash
git clone https://github.com/michelabs01/lab-vpn-enterprise-docker.git
cd lab-vpn-enterprise-docker
docker compose up -d
```

* **Spiegazione delle flag:**
  * `up`: legge il file `docker-compose.yml`, crea le 3 reti isolate e avvia i 4 container (`wireguard-gw`, `remote-employee`, `intranet-web`, `hr-server`).
  * `-d` (*detached*): avvia i container in background liberando il terminale.

*(💡 **Opzione Rapida per Recruiter:** se vuoi applicare automaticamente tutte le configurazioni delle Fasi 2–4 con un solo comando, esegui `./scripts/auto_configure.sh` e passa direttamente alla Fase 5. Altrimenti segui i comandi manuali qui sotto.)*

---

### Fase 2: Generazione delle Chiavi Crittografiche (Sul Gateway e sul Client)

WireGuard non usa password ma coppie di chiavi crittografiche (privata + pubblica). Generiamole su entrambi i nodi:

```bash
# 1. Sul Gateway VPN:
docker exec wireguard-gw sh -c "wg genkey | tee /etc/wireguard/private.key | wg pubkey > /etc/wireguard/public.key"

# 2. Sul Client Dipendente:
docker exec remote-employee sh -c "wg genkey | tee /etc/wireguard/private.key | wg pubkey > /etc/wireguard/public.key"
```

* **Spiegazione dei comandi e flag:**
  * `docker exec <container>`: esegue un comando all'interno di un container già avviato.
  * `sh -c "..."`: avvia una shell nel container per interpretare correttamente le pipe (`|`) e i reindirizzamenti (`>`).
  * `wg genkey`: genera una chiave privata crittografica casuale (Curve25519) in Base64.
  * `| tee /etc/wireguard/private.key`: legge l'output di `wg genkey`, lo salva nel file `private.key` e contemporaneamente lo passa al comando successivo tramite pipe (`|`).
  * `| wg pubkey > /etc/wireguard/public.key`: calcola la chiave pubblica corrispondente alla chiave privata e la salva in `public.key`.

---

### Fase 3: Creazione dell'Interfaccia Virtuale `wg0` e del Tunnel Cifrato

Leggiamo le due chiavi pubbliche appena create per scambiarle tra Gateway e Client:

```bash
GW_PUB=\$(docker exec wireguard-gw cat /etc/wireguard/public.key)
CL_PUB=\$(docker exec remote-employee cat /etc/wireguard/public.key)
```

#### 3A. Configurazione sul Gateway VPN (`wireguard-gw`)
```bash
docker exec wireguard-gw ip link add dev wg0 type wireguard
docker exec wireguard-gw ip address add 10.13.13.1/24 dev wg0
docker exec wireguard-gw wg set wg0 listen-port 51820 private-key /etc/wireguard/private.key peer "\$CL_PUB" allowed-ips 10.13.13.2/32
docker exec wireguard-gw ip link set up dev wg0
```

* **Spiegazione delle flag:**
  * `ip link add dev wg0 type wireguard`: crea una nuova scheda di rete virtuale chiamata `wg0` gestita dal modulo kernel WireGuard.
  * `ip address add 10.13.13.1/24 dev wg0`: assegna al Gateway l'indirizzo IP interno del tunnel (`10.13.13.1`) con subnet mask `/24`.
  * `wg set wg0`: applica i parametri WireGuard all'interfaccia `wg0`:
    * `listen-port 51820`: mette il server VPN in ascolto sulla porta UDP `51820`.
    * `private-key ...`: indica il percorso della chiave privata del Gateway.
    * `peer "$CL_PUB"`: autorizza il client identificato dalla sua chiave pubblica.
    * `allowed-ips 10.13.13.2/32`: *Cryptokey Routing* — accetta dal client solo pacchetti con IP sorgente `10.13.13.2`.
  * `ip link set up dev wg0`: accende (attiva) l'interfaccia di rete virtuale.

#### 3B. Configurazione sul Client Dipendente (`remote-employee`)
```bash
docker exec remote-employee ip link add dev wg0 type wireguard
docker exec remote-employee ip address add 10.13.13.2/24 dev wg0
docker exec remote-employee wg set wg0 private-key /etc/wireguard/private.key peer "\$GW_PUB" endpoint 172.20.0.10:51820 allowed-ips 10.13.13.0/24,172.20.10.0/24,172.20.20.0/24 persistent-keepalive 25
docker exec remote-employee ip link set up dev wg0
```

* **Spiegazione delle flag aggiuntive sul Client:**
  * `endpoint 172.20.0.10:51820`: indica l'IP pubblico (WAN) e la porta UDP del Gateway aziendale a cui collegarsi.
  * `allowed-ips 10.13.13.0/24,172.20.10.0/24,172.20.20.0/24`: definisce quali reti devono essere cifrate e inviate nel tunnel (*Split Tunneling* verso le sole reti aziendali).
  * `persistent-keepalive 25`: invia un pacchetto vuoto ogni 25 secondi per mantenere aperta la connessione attraverso router NAT e firewall domestici.

---

### Fase 4: Routing & Micro-Segmentazione Firewall (`ip route` + `iptables`)

Ora istruiamo il Client su come raggiungere le reti aziendali e configuriamo il Gateway per **consentire** l'accesso alla Intranet e **bloccare** quello al server critico HR:

```bash
# 1. Aggiunta delle rotte sul Client Dipendente:
docker exec remote-employee ip route add 172.20.10.0/24 dev wg0
docker exec remote-employee ip route add 172.20.20.0/24 dev wg0

# 2. NAT e Regole Firewall di Segmentazione sul Gateway VPN:
docker exec wireguard-gw iptables -t nat -A POSTROUTING -s 10.13.13.0/24 -j MASQUERADE
docker exec wireguard-gw iptables -A FORWARD -i wg0 -d 172.20.10.0/24 -j ACCEPT
docker exec wireguard-gw iptables -A FORWARD -i wg0 -d 172.20.20.0/24 -j DROP
docker exec wireguard-gw iptables -A FORWARD -m state --state ESTABLISHED,RELATED -j ACCEPT
```

* **Spiegazione dettagliata delle flag:**
  * `ip route add <rete> dev wg0`: aggiunge una rotta nella tabella di routing Linux inviando tutto il traffico destinato a `<rete>` dentro il tunnel `wg0`.
  * `-t nat`: seleziona la tabella *Network Address Translation* di `iptables`.
  * `-A POSTROUTING`: accoda (*Append*) una regola eseguita subito prima che i pacchetti lascino il Gateway.
  * `-s 10.13.13.0/24`: filtra i pacchetti provenienti dalla subnet VPN (*Source*).
  * `-j MASQUERADE`: sostituisce l'IP VPN del client con l'IP interno del Gateway (*Source NAT*), permettendo ai server interni di rispondere.
  * `-A FORWARD`: regola applicata ai pacchetti che attraversano il Gateway da un'interfaccia all'altra.
  * `-i wg0`: filtra il traffico in ingresso (*Input interface*) dal tunnel VPN.
  * `-d <rete>`: filtra la rete di destinazione (*Destination*).
  * `-j ACCEPT` / `-j DROP`: autorizza (`ACCEPT`) l'accesso alla **Intranet Dipendenti** e scarta silenziosamente (`DROP`) qualsiasi pacchetto diretto alla **LAN Riservata HR**.
  * `-m state --state ESTABLISHED,RELATED`: permette il ritorno dei pacchetti delle connessioni già autorizzate.

---

### Fase 5: Verifica & Proof of Concept (Ultimo Comando)

Controlliamo lo stato dell'handshake crittografico e verifichiamo che la Intranet risponda mentre il server HR venga bloccato:

```bash
# 1. Verifica handshake crittografico WireGuard:
docker exec wireguard-gw wg show

# 2. Test accesso alla Intranet (Atteso: 200 OK):
docker exec remote-employee curl -s --connect-timeout 3 http://172.20.10.10

# 3. Test accesso al Server Riservato HR (Atteso: Timeout / Bloccato):
docker exec remote-employee curl -s --connect-timeout 3 http://172.20.20.10 || echo "[BLOCCATO] Accesso negato dal firewall!"
```

* **Spiegazione delle flag di test:**
  * `wg show`: mostra chiave pubblica, porta di ascolto, peer connessi, ultimo handshake e byte cifrati scambiati.
  * `curl -s`: esegue una richiesta HTTP in modalità silenziosa (*silent*, senza barra di avanzamento).
  * `--connect-timeout 3`: interrompe il tentativo di connessione dopo 3 secondi se il firewall scarta (`DROP`) i pacchetti.

#### Risultato Reale Eseguito in Laboratorio
![Test Tunnel WireGuard e Micro-Segmentazione](assets/1-test-vpn-segmentazione.png)

---

## 🧹 Spegnimento e Pulizia del Laboratorio

Per terminare l'esercitazione e rimuovere container, reti e volumi temporanei:

```bash
docker compose down -v
```
* **Spiegazione delle flag:** `down` ferma e rimuove i container e le reti create; `-v` (*volumes*) elimina anche i volumi temporanei associati.
