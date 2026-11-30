#!/bin/bash
# Instalador do Modem4G — o APP faz o switch (contexto gráfico = USB funciona).
# Rodar com: sudo bash install.sh
set -e
if [ "$(id -u)" != "0" ]; then echo "Rode com: sudo bash install.sh"; exit 1; fi

RUSER="${SUDO_USER:-$USER}"
RHOME=$(eval echo "~$RUSER")
HERE="$(cd "$(dirname "$0")" && pwd)"
APPSRC="$(cd "$HERE/.." && pwd)/Modem4G.app"
UIDN=$(id -u "$RUSER")
echo "==> usuário: $RUSER (uid $UIDN)"

# 0) compila do source se o app/switcher ainda não existirem (Intel e Apple Silicon)
if [ ! -d "$APPSRC" ] || [ ! -x "$HERE/modem4g-hlswitch" ]; then
  echo "==> compilando do source (build.sh)..."
  sudo -u "$RUSER" bash "$(cd "$HERE/.." && pwd)/build.sh"
fi

# 1) switcher SETUID-ROOT (o próprio app chama ele quando vê o modem em 1f01)
mkdir -p /usr/local/bin
cp "$HERE/modem4g-hlswitch" /usr/local/bin/modem4g-hlswitch
chown root:wheel /usr/local/bin/modem4g-hlswitch
# hardened runtime: senão o macOS (Apple Silicon) mata o setuid-root (exit 137)
codesign --force -s - --options runtime /usr/local/bin/modem4g-hlswitch 2>/dev/null
chmod 4755 /usr/local/bin/modem4g-hlswitch
echo "==> switcher setuid em /usr/local/bin/modem4g-hlswitch"

# 1b) libusb embutido (se o pacote pré-compilado trouxe junto) -> dispensa Homebrew
if [ -f "$HERE/libusb-1.0.0.dylib" ]; then
  mkdir -p /usr/local/lib
  cp "$HERE/libusb-1.0.0.dylib" /usr/local/lib/libusb-1.0.0.dylib
  echo "==> libusb embutido instalado em /usr/local/lib"
fi

# 2) app em /Applications
rm -rf /Applications/Modem4G.app
cp -R "$APPSRC" /Applications/Modem4G.app
chmod +x /Applications/Modem4G.app/Contents/MacOS/* 2>/dev/null || true  # caso venha de FAT (sem +x)
chown -R "$RUSER" /Applications/Modem4G.app
codesign --force --deep -s - /Applications/Modem4G.app 2>/dev/null || true
echo "==> Modem4G.app em /Applications"

# 3) remove daemon/agent de switch antigos (não são mais usados)
launchctl bootout system /Library/LaunchDaemons/io.github.guianayans.modem4g.switch.plist 2>/dev/null || true
rm -f /Library/LaunchDaemons/io.github.guianayans.modem4g.switch.plist
sudo -u "$RUSER" launchctl bootout "gui/$UIDN/io.github.guianayans.modem4g.switch" 2>/dev/null || true
rm -f "$RHOME/Library/LaunchAgents/io.github.guianayans.modem4g.switch.plist"
echo "==> componentes de switch antigos removidos"

# 4) open agent (abre o app em segundo plano quando o modem aparece — SEM roubar foco)
AGDIR="$RHOME/Library/LaunchAgents"
mkdir -p "$AGDIR"; chown "$RUSER" "$AGDIR"
cp "$HERE/io.github.guianayans.modem4g.open.plist" "$AGDIR/"
chown "$RUSER" "$AGDIR/io.github.guianayans.modem4g.open.plist"
sudo -u "$RUSER" launchctl bootout "gui/$UIDN/io.github.guianayans.modem4g.open" 2>/dev/null || true
sudo -u "$RUSER" launchctl bootstrap "gui/$UIDN" "$AGDIR/io.github.guianayans.modem4g.open.plist"
echo "==> open agent carregado (-g, sem roubar foco)"

echo ""
echo "✅ PRONTO! Desplugue e plugue o modem — o app abre (em 2º plano) e faz o switch sozinho."
