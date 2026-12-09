#!/bin/bash
# First boot: (Debian 12 -> Kali Rolling) + Kali tools + desktop + isolated Docker practice targets.
# Progress: sudo tail -f /var/log/lab-bootstrap.log    Done when /home/kali/LAB_READY exists.
# NOTE: this file is a Terraform template; bash vars are written as $VAR (never dollar-brace).
exec > /var/log/lab-bootstrap.log 2>&1
set -x
export DEBIAN_FRONTEND=noninteractive
APT="apt-get -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold"
# apt that self-heals: Debian->Kali upgrades often leave half-configured packages / file conflicts
apt_heal() {
  for n in 1 2 3; do
    $APT -o Dpkg::Options::=--force-overwrite "$@" && return 0
    dpkg --configure -a; $APT -o Dpkg::Options::=--force-overwrite --fix-broken install
  done
  return 1
}

%{ if convert_debian ~}
# ---------- Convert Debian 12 to Kali Rolling ----------
apt-get update && $APT install curl gnupg ca-certificates
curl -fsSL https://archive.kali.org/archive-keyring.gpg -o /usr/share/keyrings/kali-archive-keyring.gpg
rm -f /etc/apt/sources.list.d/*.sources /etc/apt/sources.list.d/*.list
echo "deb [signed-by=/usr/share/keyrings/kali-archive-keyring.gpg] http://http.kali.org/kali kali-rolling main contrib non-free non-free-firmware" > /etc/apt/sources.list
apt-get update
$APT install kali-archive-keyring
apt_heal full-upgrade
apt_heal install linux-image-cloud-amd64 cloud-init openssh-server
# Create the kali user with the same SSH key as the Debian 'admin' user
id kali || useradd -m -s /bin/bash -G sudo kali
echo 'kali ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/90-kali
mkdir -p /home/kali/.ssh && cp /home/admin/.ssh/authorized_keys /home/kali/.ssh/
chown -R kali:kali /home/kali/.ssh && chmod 700 /home/kali/.ssh && chmod 600 /home/kali/.ssh/authorized_keys
%{ endif ~}

# ---------- Kali tools ----------
apt-get update
apt_heal install kali-linux-default seclists subfinder dnsx docker.io docker-compose jq tmux
[ -f /usr/share/wordlists/rockyou.txt.gz ] && gunzip -f /usr/share/wordlists/rockyou.txt.gz
systemctl enable --now docker
until docker info >/dev/null 2>&1; do systemctl restart docker; sleep 5; done
usermod -aG docker kali

%{ if desktop ~}
# ---------- Desktop (RDP, reached only through the SSH tunnel) ----------
apt_heal install kali-desktop-xfce xrdp
echo "xfce4-session" > /home/kali/.xsession && chown kali:kali /home/kali/.xsession
sed -i 's/^port=3389/port=tcp:\/\/127.0.0.1:3389/' /etc/xrdp/xrdp.ini
systemctl enable --now xrdp
echo "kali:kali" | chpasswd   # RDP login password; change it with: passwd
%{ endif ~}

# ---------- Practice targets (web UIs on 127.0.0.1 only; all on 172.30.0.0/24) ----------
mkdir -p /opt/lab && cd /opt/lab
cat > docker-compose.yml <<'YML'
networks:
  lab:
    ipam:
      config:
        - subnet: 172.30.0.0/24
services:
  dvwa:
    image: vulnerables/web-dvwa
    restart: unless-stopped
    ports: ["127.0.0.1:8081:80"]
    networks: { lab: { ipv4_address: 172.30.0.11 } }
  juiceshop:
    image: bkimminich/juice-shop
    restart: unless-stopped
    ports: ["127.0.0.1:3000:3000"]
    networks: { lab: { ipv4_address: 172.30.0.12 } }
  vampi:
    image: erev0s/vampi
    restart: unless-stopped
    environment: [vulnerable=1, tokentimetolive=3600]
    ports: ["127.0.0.1:5000:5000"]
    networks: { lab: { ipv4_address: 172.30.0.13 } }
  wp-db:
    image: mariadb:10.6
    restart: unless-stopped
    environment: [MYSQL_ROOT_PASSWORD=rootpass, MYSQL_DATABASE=wordpress, MYSQL_USER=wp, MYSQL_PASSWORD=wppass]
    networks: { lab: { ipv4_address: 172.30.0.14 } }
  wordpress:
    image: wordpress:4.9-php7.2-apache
    restart: unless-stopped
    depends_on: [wp-db]
    environment: [WORDPRESS_DB_HOST=wp-db, WORDPRESS_DB_USER=wp, WORDPRESS_DB_PASSWORD=wppass, WORDPRESS_DB_NAME=wordpress]
    ports: ["127.0.0.1:8082:80"]
    networks: { lab: { ipv4_address: 172.30.0.15 } }
  metasploitable:
    image: tleemcjr/metasploitable2
    restart: unless-stopped
    command: sh -c "/bin/services.sh && tail -f /dev/null"
    networks: { lab: { ipv4_address: 172.30.0.20 } }
YML
for i in 1 2 3; do docker-compose up -d && break; sleep 20; done

# WordPress: finish the installer so there are users/content to enumerate
curl -sSLo /usr/local/bin/wp https://github.com/wp-cli/wp-cli/releases/download/v2.4.0/wp-cli-2.4.0.phar && chmod +x /usr/local/bin/wp
sleep 30
WP=$(docker-compose ps -q wordpress)
docker cp /usr/local/bin/wp "$WP":/usr/local/bin/wp
docker exec -u www-data "$WP" php /usr/local/bin/wp core install --url=http://localhost:8082 \
  --title="Exam Practice Blog" --admin_user=admin --admin_password=password123 --admin_email=admin@lab.local --skip-email || true
docker exec -u www-data "$WP" php /usr/local/bin/wp user create editor editor@lab.local --role=editor --user_pass=sunshine || true

# ---------- Networking that survives the Debian->Kali switch ----------
# Kali's packages bring NetworkManager, which ignores interfaces listed in the old Debian
# ifupdown config, so after reboot nothing brought ens5 up. Pin it to systemd-networkd (DHCP)
# and tell NetworkManager to leave the cloud NIC alone.
mkdir -p /etc/systemd/network /etc/NetworkManager/conf.d
cat > /etc/systemd/network/10-cloud-nic.network <<'NET'
[Match]
Name=en* eth*

[Network]
DHCP=yes
NET
cat > /etc/NetworkManager/conf.d/99-cloud-nic-unmanaged.conf <<'NM'
[keyfile]
unmanaged-devices=interface-name:en*;interface-name:eth*
NM
rm -f /etc/network/interfaces.d/50-cloud-init
systemctl enable systemd-networkd
systemctl disable networking 2>/dev/null || true

touch /home/kali/LAB_READY && chown kali:kali /home/kali/LAB_READY
echo "BOOTSTRAP COMPLETE - rebooting into the Kali kernel"
%{ if convert_debian ~}
reboot
%{ endif ~}
