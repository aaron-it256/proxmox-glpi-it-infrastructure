@echo off
REM Silent Windows GLPI Agent Installer & Immediate Inventory Sync
cd /d "%~dp0"

set SERVER_IP=192.168.100.89
set INVENTORY_PATH=front/inventory.php
set SERVER_URL=http://%SERVER_IP%/%INVENTORY_PATH%
set INSTALLER=GLPI-Agent-1.15-x64.msi

echo Installing GLPI Agent... Please wait...
start /wait msiexec /i "%INSTALLER%" /qn SERVER="%SERVER_URL%"

echo Pushing inventory to GLPI server...
"C:\Program Files\GLPI-Agent\glpi-agent.bat" --force

echo DONE! Workstation inventory uploaded successfully.
pause
