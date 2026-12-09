#!/bin/bash
# AfricaHackon final-exam toolset installer (durable, re-runnable).
# Run on the Kali VM AFTER the base bootstrap (kali-linux-default) is done:
#   sudo bash install_tools.sh
# Logs to /var/log/tools-install.log. Safe to re-run.
exec > >(tee -a /var/log/tools-install.log) 2>&1
set -x
export DEBIAN_FRONTEND=noninteractive
APT="apt-get -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold -o Dpkg::Options::=--force-overwrite"
KHOME=/home/kali
mark(){ echo "===== $1 ===== $(date +%T)"; }
wait_apt(){ for i in $(seq 1 60); do fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1 || return 0; sleep 5; done; }

# ---- newer Go ----
mark GO
if ! /usr/local/go/bin/go version 2>/dev/null | grep -q 'go1.2'; then
  curl -sSLo /tmp/go.tgz https://go.dev/dl/go1.22.10.linux-amd64.tar.gz
  rm -rf /usr/local/go && tar -C /usr/local -xzf /tmp/go.tgz
fi
export PATH=$PATH:/usr/local/go/bin GOBIN=/usr/local/bin GOPATH=$KHOME/go
grep -q /usr/local/go/bin $KHOME/.bashrc 2>/dev/null || echo 'export PATH=$PATH:/usr/local/go/bin:$HOME/go/bin' >> $KHOME/.bashrc

# ---- apt tools (INDIVIDUALLY: one bad name must not kill the rest) ----
mark APT
wait_apt; apt-get update
for p in apktool jadx dex2jar beef-xss enum4linux-ng default-jre ruby ruby-dev \
         nodejs npm gobuster dirb wfuzz dnsrecon fierce whatweb nikto wpscan \
         smbmap evil-winrm exploitdb seclists wordlists jq git unzip python3-pip pipx; do
  wait_apt; $APT install "$p" || echo "APT-FAIL $p"
done

# ---- Go recon tools ----
mark GOTOOLS
for pkg in \
  github.com/tomnomnom/anew@latest \
  github.com/tomnomnom/waybackurls@latest \
  github.com/lc/gau/v2/cmd/gau@latest \
  github.com/sensepost/gowitness@latest \
  github.com/projectdiscovery/katana/cmd/katana@latest ; do
  /usr/local/go/bin/go install -v "$pkg" || echo "GO-FAIL $pkg"
done

# ---- findomain ----
mark FINDOMAIN
curl -sSLo /tmp/findomain.zip https://github.com/Findomain/Findomain/releases/latest/download/findomain-linux.zip \
  && unzip -o /tmp/findomain.zip -d /usr/local/bin/ && chmod +x /usr/local/bin/findomain

# ---- dirsearch ----
mark DIRSEARCH
[ -d /opt/dirsearch ] || git clone --depth 1 https://github.com/maurosoria/dirsearch /opt/dirsearch
printf '#!/bin/bash\nexec python3 /opt/dirsearch/dirsearch.py "$@"\n' > /usr/local/bin/dirsearch; chmod +x /usr/local/bin/dirsearch

# ---- sublist3r ----
mark SUBLIST3R
[ -d /opt/sublist3r ] || git clone --depth 1 https://github.com/aboul3la/Sublist3r /opt/sublist3r
pip install -q -r /opt/sublist3r/requirements.txt --break-system-packages 2>/dev/null
printf '#!/bin/bash\nexec python3 /opt/sublist3r/sublist3r.py "$@"\n' > /usr/local/bin/sublist3r; chmod +x /usr/local/bin/sublist3r

# ---- pipx: cloud + mobile ----
mark PIPX
export PIPX_HOME=/opt/pipx PIPX_BIN_DIR=/usr/local/bin
pipx install scoutsuite || echo "PIPX-FAIL scoutsuite"
pipx install prowler    || echo "PIPX-FAIL prowler"
pipx install frida-tools|| echo "PIPX-FAIL frida-tools"
pipx install objection  || echo "PIPX-FAIL objection"
[ -d /opt/pacu ] || git clone --depth 1 https://github.com/RhinoSecurityLabs/pacu /opt/pacu
pipx install /opt/pacu  || echo "PIPX-FAIL pacu"

# ---- Sliver C2 (client via installer, server as release binary) ----
mark SLIVER
curl -sSL https://sliver.sh/install | bash || echo "sliver client install issue"
SURL=$(curl -s https://api.github.com/repos/BishopFox/sliver/releases/latest | grep -oE 'https://[^"]*sliver-server_linux-amd64' | head -1)
[ -n "$SURL" ] && curl -sSL -o /usr/local/bin/sliver-server "$SURL" && chmod +x /usr/local/bin/sliver-server

# ---- evilginx2 (release zip) ----
mark EVILGINX
EURL=$(curl -s https://api.github.com/repos/kgretzky/evilginx2/releases/latest | grep -oE 'https://[^"]*linux-64bit[^"]*\.zip' | head -1)
if [ -n "$EURL" ]; then
  T=$(mktemp -d); curl -sSL -o "$T/e.zip" "$EURL"; unzip -oq "$T/e.zip" -d "$T"
  EB=$(find "$T" -name evilginx -type f | head -1); install -m755 "$EB" /usr/local/bin/evilginx2
  ln -sf /usr/local/bin/evilginx2 /usr/local/bin/evilginx
  PD=$(find "$T" -type d -name phishlets | head -1); mkdir -p /opt/evilginx; [ -n "$PD" ] && cp -r "$PD" /opt/evilginx/
  rm -rf "$T"
fi

# ---- unicorn (trustedsec) ----
mark UNICORN
[ -d /opt/unicorn ] || git clone --depth 1 https://github.com/trustedsec/unicorn /opt/unicorn
ln -sf /opt/unicorn/unicorn.py /usr/local/bin/unicorn.py

# ---- Velociraptor ----
mark VELOCIRAPTOR
VURL=$(curl -s https://api.github.com/repos/Velocidex/velociraptor/releases/latest | grep -oE 'https://[^"]*linux-amd64' | head -1)
[ -n "$VURL" ] && curl -sSL -o /usr/local/bin/velociraptor "$VURL" && chmod +x /usr/local/bin/velociraptor

# ---- docker images for MobSF / n8n; crAPI compose ----
mark DOCKERIMAGES
docker pull opensecurity/mobile-security-framework-mobsf:latest || true
docker pull n8nio/n8n:latest || true
mkdir -p /opt/crapi && curl -sSLo /opt/crapi/docker-compose.yml \
  https://raw.githubusercontent.com/OWASP/crAPI/develop/deploy/docker/docker-compose.yml || true

chown -R kali:kali $KHOME/go 2>/dev/null || true
mark DONE
echo "TOOLS INSTALL COMPLETE"
