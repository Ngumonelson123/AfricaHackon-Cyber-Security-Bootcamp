# Exam Lab — Tools by Module

Two VMs, both auto-stop after 60 min idle. IPs change on restart; `lab.sh` always uses the current one.

| VM | Role | Get in |
|---|---|---|
| **Kali** | attacker / all offensive tooling | `./lab.sh ssh` |
| **Windows** | victim + Sysmon (blue team) | `./lab.sh win-rdp` → RDP `localhost:3390`, user `Administrator`, pass `./lab.sh win-pass` |

Practice targets on Kali (reach via `./lab.sh tunnel`): DVWA `:8081`, Juice Shop `:3000`, VAmPI `:5000`, WordPress `:8082`, Metasploitable2 (private `172.30.0.20`). crAPI compose at `/opt/crapi` (start when needed: `cd /opt/crapi && sudo docker-compose up -d`).

---

## 05 Recon & OSINT / 09 Web & API
`subfinder` `amass` `findomain` `sublist3r` `dnsx` `dnsenum` `dnsrecon` `fierce` `httpx` `katana` `gau` `waybackurls` `anew` `gowitness` `nuclei` `gobuster` `feroxbuster` `ffuf` `dirsearch` `wfuzz` `whatweb` `wafw00f`

## 09 Web & API exploitation
`burpsuite` (use over the tunnel from your laptop) `sqlmap` `nikto` `wpscan`
Targets: Juice Shop, DVWA, WordPress, crAPI (API), VAmPI (API).

## 10 Mobile Security
`apktool` `jadx` `d2j-dex2jar` `frida` `objection` · MobSF (docker): `sudo docker run -it --rm -p 8000:8000 opensecurity/mobile-security-framework-mobsf:latest` then tunnel `-L 8000`.

## 12 Penetration Testing / password attacks
`nmap` `msfconsole` `searchsploit` `hydra` `john` `hashcat` · rockyou at `/usr/share/wordlists/rockyou.txt`, SecLists at `/usr/share/seclists`.

## 14 Cloud Security
`aws` `scout` (ScoutSuite) `prowler` `pacu` · flaws.cloud is online (no local setup).

## 15 Malware Creation & C2  (attack Kali → Windows `172.31.46.247`)
`msfconsole` `sliver-server` / `sliver` `powershell-empire` + `starkiller` `beef-xss` `evilginx2` `unicorn.py` `setoolkit` `netexec` `responder` `impacket-*` `evil-winrm`

## 16 Threat Hunting & IR  (blue team, on Windows)
`velociraptor` (on Kali and Windows) · Windows has **Sysmon + olafhartong config** running — check Event Viewer → Applications and Services → Microsoft → Windows → Sysmon. `n8n` image pulled (`sudo docker run -p 5678:5678 n8nio/n8n`).

---

### Daily routine
```
./lab.sh start-all      # bring both up
./lab.sh ssh            # work on Kali
./lab.sh tunnel         # (2nd terminal) web targets + Kali desktop
./lab.sh win-rdp        # (3rd terminal) Windows desktop
./lab.sh stop-all       # ALWAYS when done
```
After the exam: `./lab.sh destroy`.
If SSH times out, your home IP changed → `./lab.sh up` (updates firewall, no rebuild).
