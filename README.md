# Enterprise IT Infrastructure: Proxmox VE + GLPI 12 + Pi-hole DNS

A production-ready, self-hosted IT Asset Management (ITAM), Helpdesk ticketing, and network-wide DNS filtering stack running on **Proxmox VE** using lightweight **Ubuntu LXC containers**, automated **SNMP network discovery**, **silent Windows agent deployment**, and **Tailscale Zero Trust subnet routing**.

---

## Architecture Overview

```text
+-----------------------------------------------------------------------+

|  Proxmox VE Host (pve - 192.168.100.90)                               |
|  Hardware: HP EliteBook 840 G3 (8 GB RAM, 512 GB SSD, Headless)       |
|                                                                       |
|  +-----------------------------------------------------------------+  |
|  |  LXC Container 100 (glpi-server - 192.168.100.89 / glpi.lan)    |  |
|  |  - Apache2 + PHP + MariaDB 11.8 (TCP 127.0.0.1)                 |  |
|  |  - GLPI 12 Web Application & Inventory Endpoint                 |  |
|  |  - Automated Daily SNMP Scanner (Cron) & SMTP Renewal Alerts    |  |
|  +-----------------------------------------------------------------+  |
|                                                                       |
|  +-----------------------------------------------------------------+  |
|  |  LXC Container 101 (pihole - 192.168.100.88 / pihole.lan)       |  |
|  |  - Network-wide DNS Ad/Tracker Blocking & Local DNS (.lan)      |  |
|  +-----------------------------------------------------------------+  |
|                                                                       |
|  +-----------------------------------------------------------------+  |
|  |  Tailscale Subnet Router (192.168.100.0/24)                     |  |
|  |  - Encrypted remote access & custom DNS (192.168.100.88)        |  |
|  +-----------------------------------------------------------------+  |
+-----------------------------------------------------------------------+
         ^                             ^                       ^

         | HTTP Inventory              | SNMP v1/v2c           | WireGuard
         |                             |                       |
+-----------------+          +-------------------+    +-----------------+

| Windows Laptops |          | Network Printers  |    | Remote Admin    |
| (GLPI Agent)    |          | (Canon iR2425)    |    | (Phone/Home PC) |
+-----------------+          +-------------------+    +-----------------+
```

### Key Features Implemented
* **Virtualization & High Efficiency:** Deployed isolated Ubuntu LXC containers on an HP EliteBook 840 G3 configured for headless 24/7 operation with automated weekly ZSTD snapshot backups.
* **Zero-Downtime GLPI 12 Migration:** Migrated a live bare-metal GLPI installation (database, encryption keys, and configuration) into Proxmox with zero agent reconfiguration by preserving the static IP lease (`192.168.100.89`).
* **Network-Wide DNS Filtering & Local DNS (Pi-hole):** Deployed Pi-hole (`192.168.100.88`) to block ads/trackers across the LAN, accelerate DNS resolution, and serve internal `.lan` hostnames (`glpi.lan`, `proxmox.lan`, `pihole.lan`) both on-site and remotely over Tailscale.
* **Automated SNMP Asset & Consumables Tracking:** Scheduled daily network discovery (`glpi-netdiscovery`) and deep SNMP polling (`glpi-netinventory`) to monitor printer toner, drum, fuser levels, and page counters.
* **Silent Windows Agent Rollout:** Built a batch installer (`scripts/install-glpi.bat`) for rapid USB deployment across workstations, automatically linking hardware specs, installed software, logged-in users, and departments.
* **Zero Trust Remote Access & Lifecycle Alerts:** Configured Proxmox as a Tailscale subnet router (`192.168.100.0/24`) for encrypted off-site administration behind ISP CGNAT, plus SMTP email alerts 30 days prior to software license expiration.

---

## Infrastructure & IP Allocation

| Component | Hostname | Local DNS | IP Address | Specs & Role |
| :--- | :--- | :--- | :--- | :--- |
| **Hypervisor** | `pve` | `proxmox.lan` | `192.168.100.90` | Proxmox VE (HP 840 G3, 8 GB RAM, 512 GB SSD) |
| **GLPI Server** | `glpi-server` | `glpi.lan` | `192.168.100.89` | Ubuntu LXC `100` (2 vCPUs, 2 GB RAM, 32 GB Disk) |
| **Pi-hole DNS** | `pihole` | `pihole.lan` | `192.168.100.88` | Ubuntu LXC `101` (1 vCPU, 512 MB RAM, 8 GB Disk) |
| **Network Printer** | `iR2425` | — | `192.168.100.13` | Canon imageRUNNER 2425 (SNMP v1/v2c monitored) |
| **Subnet Route** | `vmbr0` | — | `192.168.100.0/24` | Advertised via Tailscale for remote administration |

---

## Deployment Guide

### 1. Proxmox VE Host Configuration (Headless Laptop)
Disable laptop lid-close sleep so the Proxmox host runs continuously with the lid closed:

```bash
sed -i 's/^#HandleLidSwitch=.*/HandleLidSwitch=ignore/' /etc/systemd/logind.conf
sed -i 's/^#HandleLidSwitchExternalPower=.*/HandleLidSwitchExternalPower=ignore/' /etc/systemd/logind.conf
systemctl restart systemd-logind
```

### 2. GLPI 12 LXC Container (`100`) & LAMP Stack
Provision an unprivileged Ubuntu LXC container (`ID: 100`, `2 Cores`, `2048 MB RAM`, `32 GB Disk`, static IP `192.168.100.89/24`), install Apache, PHP, and MariaDB, and configure MariaDB over TCP (`127.0.0.1`):

```bash
apt update && apt upgrade -y
apt install -y apache2 mariadb-server mariadb-client \
php php-cli php-common php-mbstring php-xml php-ldap php-intl \
php-gd php-mysql php-zip php-bcmath php-curl php-bz2 \
libapache2-mod-php unzip wget curl unattended-upgrades

mariadb << 'EOF'
CREATE DATABASE glpidb CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'glpiuser'@'127.0.0.1' IDENTIFIED BY 'YOUR_DB_PASSWORD';
GRANT ALL PRIVILEGES ON glpidb.* TO 'glpiuser'@'127.0.0.1';
GRANT SELECT ON mysql.time_zone_name TO 'glpiuser'@'127.0.0.1';
FLUSH PRIVILEGES;
EOF

mariadb-tzinfo-to-sql /usr/share/zoneinfo | mariadb mysql
echo "*/2 * * * * www-data /usr/bin/php /var/www/html/glpi/front/cron.php &>/dev/null" > /etc/cron.d/glpi
```

### 3. Automated Daily SNMP Discovery & Windows Agent Rollout
* **SNMP Cron (`glpi-snmp-scan.sh`):** Installed `glpi-agent` (`--type=all`) inside Container `100` and scheduled [`scripts/glpi-snmp-scan.sh`](scripts/glpi-snmp-scan.sh) daily at 10:00 AM via `/etc/cron.d/glpi-snmp`.
* **Windows Deployment (`install-glpi.bat`):** Placed [`scripts/install-glpi.bat`](scripts/install-glpi.bat) alongside `GLPI-Agent-1.15-x64.msi` for silent workstation rollout.

### 4. Pi-hole Network-Wide DNS & Local `.lan` Records (`101`)
Provision an unprivileged Ubuntu LXC container (`ID: 101`, `1 Core`, `512 MB RAM`, `8 GB Disk`, static IP `192.168.100.88/24`), install Pi-hole, and set the web dashboard password:

```bash
apt update && apt install -y curl
PROTO="https"
HOST="install.pi-hole.net"
curl -sSL "PROTO://HOST" | bash
pihole setpassword
```

Configure Local DNS records (`glpi.lan` -> `192.168.100.89`, `proxmox.lan` -> `192.168.100.90`, `pihole.lan` -> `192.168.100.88`) and set `192.168.100.88` as the sole DHCP DNS server on the main router.

### 5. Remote Access & DNS via Tailscale Subnet Router
Install Tailscale on the Proxmox host (`pve`) and advertise `192.168.100.0/24`:

```bash
curl -fsSL https://tailscale.com | sh
echo 'net.ipv4.ip_forward = 1' > /etc/sysctl.d/99-tailscale.conf
sysctl -p /etc/sysctl.d/99-tailscale.conf
tailscale up --advertise-routes=192.168.100.0/24
```

Approve `192.168.100.0/24`, disable key expiry, and set `192.168.100.88` as a global custom nameserver (with **Override DNS servers** enabled) in the Tailscale Admin Console.

---

## Backup & Maintenance
* **Automated Snapshots:** Proxmox weekly snapshot job (`sat 02:00`, ZSTD compression, retaining the last 3 backups) covering Containers `100` (`glpi-server`) and `101` (`pihole`).
* **Security Patching:** `unattended-upgrades` enabled for automated OS security updates.
