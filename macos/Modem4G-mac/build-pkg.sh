#!/bin/bash
# build-pkg.sh — gera o instalador Modem4G.pkg (universal) a partir do app já compilado.
# Pré-requisito: rode ./build.sh antes (gera Modem4G.app). Roda no macOS.
#
# O pkg instala o app em /Applications e, no postinstall (como root):
#  - instala o ajudante setuid-root (switch do modem),
#  - prioriza o Wi-Fi no topo da ordem de rede (modem fica abaixo),
#  - liga o auto-abrir ao conectar o modem (só modo CD/7937),
#  - abre o app.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
APP="$HERE/Modem4G.app"
[ -d "$APP" ] || { echo "ERRO: $APP não existe. Rode ./build.sh primeiro."; exit 1; }
OUT="${1:-$HERE/Modem4G.pkg}"

TMP="$(mktemp -d)"; ROOT="$TMP/root"; mkdir -p "$ROOT/Applications"
cp -R "$APP" "$ROOT/Applications/Modem4G.app"
xattr -cr "$ROOT/Applications/Modem4G.app" 2>/dev/null || true

# Component plist com relocação DESLIGADA.
# (Sem isso o Installer pode instalar numa cópia antiga do app achada em outro lugar,
#  em vez de /Applications, e o postinstall não encontra o app.)
CPL="$TMP/component.plist"
pkgbuild --analyze --root "$ROOT" "$CPL" >/dev/null
/usr/libexec/PlistBuddy -c "Set :0:BundleIsRelocatable false" "$CPL"

pkgbuild --root "$ROOT" --component-plist "$CPL" --scripts "$HERE/pkg" \
  --identifier io.github.guianayans.modem4g --version 2.11 --install-location / "$OUT"
rm -rf "$TMP"
echo "✅ Gerado: $OUT"
