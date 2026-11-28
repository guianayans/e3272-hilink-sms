#!/bin/bash
# Modem4G — auto-switch (LaunchAgent do usuário, sessão gráfica = contexto certo p/ USB).
# Chama o binário setuid-root modem4g-hlswitch (libusb embutido via rpath, sem DYLD).
SW=/usr/local/bin/modem4g-hlswitch
LOG=/tmp/modem4g-switch.log
echo "$(date '+%F %T') ==== plug detectado ====" >> "$LOG"
for i in 1 2 3 4 5; do
  if ! ioreg -rc IOUSBHostDevice -w 0 2>/dev/null | grep -A20 'HUAWEI Mobile' | grep -q '"idProduct" = 7937'; then
    echo "$(date '+%F %T') modo rede OK (tentativa $i)" >> "$LOG"
    break
  fi
  sleep 1.2
  "$SW" >> "$LOG" 2>&1
  sleep 1.3
done
