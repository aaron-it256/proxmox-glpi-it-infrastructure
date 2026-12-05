#!/bin/bash
# Automated Daily SNMP Network Discovery & Printer Polling Script for GLPI

SERVER_IP="192.168.100.89"
INVENTORY_PATH="front/inventory.php"
URL="http://$SERVER_IP/$INVENTORY_PATH"

SUBNET_START="192.168.100.1"
SUBNET_END="192.168.100.254"
PRINTER_IPS="192.168.100.13"

# 1. Discover active devices across the subnet
/usr/bin/glpi-netdiscovery --first "$SUBNET_START" --last "$SUBNET_END" > /tmp/netdiscovery.xml
/usr/bin/glpi-injector -f /tmp/netdiscovery.xml -u "$URL"
/usr/bin/glpi-netinventory --file /tmp/netdiscovery.xml | /usr/bin/glpi-injector --stdin -u "$URL"

# 2. Directly poll critical network printers by IP for toner/drum/page counters
for PRINTER in $PRINTER_IPS; do
    /usr/bin/glpi-netinventory --host "$PRINTER" | /usr/bin/glpi-injector --stdin -u "$URL"
done
