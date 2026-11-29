#!/bin/bash
# build.sh — compila o Modem4G.app e o switcher modem4g-hlswitch a partir do source.
# Roda em Intel e Apple Silicon. NÃO precisa de sudo.
# Requer: Xcode Command Line Tools (swiftc/clang) + Homebrew libusb.
#   xcode-select --install
#   brew install libusb
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"

# 1) acha o libusb (Homebrew: ARM /opt/homebrew, Intel /usr/local)
LIBUSB=""
for P in /opt/homebrew/opt/libusb /usr/local/opt/libusb; do [ -d "$P" ] && LIBUSB="$P" && break; done
[ -z "$LIBUSB" ] && LIBUSB="$(brew --prefix libusb 2>/dev/null || true)"
if [ -z "$LIBUSB" ] || [ ! -d "$LIBUSB" ]; then
  echo "ERRO: libusb não encontrado. Instale com:  brew install libusb"; exit 1
fi
echo "==> libusb em $LIBUSB"

# 2) compila o switcher (libusb) — com rpath pra achar a dylib em runtime
clang "$HERE/install/modem4g-hlswitch.c" -o "$HERE/install/modem4g-hlswitch" \
  -I"$LIBUSB/include" -L"$LIBUSB/lib" -lusb-1.0 -Wl,-rpath,"$LIBUSB/lib"
echo "==> install/modem4g-hlswitch compilado"

# 3) compila o app (Swift/Cocoa) — AppKit + ApplicationServices (p/ fechar o diálogo de disco)
swiftc "$HERE/main.swift" "$HERE/ModemClient.swift" "$HERE/SMSWindow.swift" -o "$HERE/Modem4G" -O \
  -framework Cocoa -framework ApplicationServices
echo "==> binário Modem4G compilado"

# 4) monta o Modem4G.app
APP="$HERE/Modem4G.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$HERE/Modem4G"   "$APP/Contents/MacOS/Modem4G"
cp "$HERE/Info.plist" "$APP/Contents/Info.plist"
[ -f "$HERE/AppIcon.icns" ] && cp "$HERE/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "$HERE/install/modem4g-hlswitch" "$APP/Contents/Resources/modem4g-hlswitch" 2>/dev/null || true  # ajudante embutido (p/ auto-instalação pelo app)
printf 'APPL????' > "$APP/Contents/PkgInfo"
codesign --force --deep -s - "$APP" 2>/dev/null || true
echo "==> Modem4G.app montado"

echo ""
echo "✅ build OK. Agora instale:  sudo bash install/install.sh"
