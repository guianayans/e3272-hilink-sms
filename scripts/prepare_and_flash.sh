#!/usr/bin/env bash
# E3272 HiLink + SMS — prepara o conjunto de partições e grava.
# Preserva o IMEI (NÃO grava Nvimage) e pula o Ptable (protegido).
# Roda no LINUX. Requer balong_flash + balong-usbdload (forth32) e python3/7z.
#
# Uso:
#   BALONG=/caminho/balong_flash USBDLOAD_DIR=/caminho/balong-usbdload \
#   ./prepare_and_flash.sh <firmware_Universal.bin> <webui_17.100.08.BIN>
#
# ⚠️ Conexão USB FIRME (sem extensor). Risco de brick. Use por sua conta.
set -euo pipefail

BALONG="${BALONG:-/tmp/balongflash/balong_flash}"
USBDLOAD_DIR="${USBDLOAD_DIR:-/tmp/balong-usbdload}"
WORK="${WORK:-/tmp/e3272flash}"
FW_BIN="${1:?uso: $0 <firmware_Universal.bin> <webui_17.100.08.BIN>}"
WEBUI_BIN="${2:?uso: $0 <firmware_Universal.bin> <webui_17.100.08.BIN>}"
SET="$WORK/set"

# rawfrom <split_dir> <split_txt> <NomePart> <saida>  -> extrai a partição RAW (sem header)
rawfrom() {
  local d=$1 t=$2 name=$3 out=$4 fw ds
  fw=$(ls "$d"/*"${name}"_R1.fw 2>/dev/null | head -1) || true
  ds=$(grep -E "^ [0-9]{2} [0-9a-f]+ +[0-9]+ +${name}_R1" "$t" | awk '{print $3}' | head -1)
  [ -n "${fw:-}" ] && [ -n "${ds:-}" ] || { echo "ERRO: não achei $name"; return 1; }
  tail -c "$ds" "$fw" > "$out"
  echo "  $name -> $(basename "$out") ($ds bytes)"
}

echo "== 1/4 separando firmware e webui =="
rm -rf "$WORK"; mkdir -p "$WORK/fp" "$WORK/wp" "$SET"
( cd "$WORK/fp" && "$BALONG" -s "$FW_BIN"   > "$WORK/fs.txt" 2>&1 )
( cd "$WORK/wp" && "$BALONG" -s "$WEBUI_BIN" > "$WORK/ws.txt" 2>&1 )

echo "== 2/4 montando conjunto (SEM Nvimage, SEM Ptable/Bootloader/Bootrom) =="
rawfrom "$WORK/fp" "$WORK/fs.txt" VxWorks  "$SET/00-00550103-VxWorks_R1.bin"
rawfrom "$WORK/fp" "$WORK/fs.txt" Kernel   "$SET/01-00000105-Kernel_R1.bin"
rawfrom "$WORK/fp" "$WORK/fs.txt" Fastboot "$SET/02-00000104-Fastboot_R1.bin"
rawfrom "$WORK/fp" "$WORK/fs.txt" System   "$SET/03-00000107-System_R1.bin"
rawfrom "$WORK/fp" "$WORK/fs.txt" APP      "$SET/04-00000109-APP_R1.bin"
rawfrom "$WORK/wp" "$WORK/ws.txt" WEBUI    "$SET/05-00000113-WEBUI_R1.bin"

echo
echo ">> Coloque o modem em DOWNLOAD MODE (pino de boot) — deve aparecer /dev/ttyUSB0 (12d1:1443)."
echo ">> Enter para carregar o loader e gravar (Ctrl-C para abortar)."; read -r _

echo "== 3/4 loader seguro (remove flash_eraseall) + disparo do modo flash =="
( cd "$USBDLOAD_DIR" && ./balong-usbdload -p /dev/ttyUSB0 -x1 usblsafe-327x.bin )
sleep 2
timeout 20 "$BALONG" -p /dev/ttyUSB0 -n "$SET" || true   # dá "Нет ответа em HDLC" e troca pra 1c05
sleep 3
ls /dev/ttyUSB* || true

echo "== 4/4 GRAVANDO na ttyUSB2 — NÃO INTERROMPA =="
"$BALONG" -p /dev/ttyUSB2 -n "$SET"

echo
echo "== OK! Coloque o chip (SIM) e pluge normal. O modem sobe em HiLink (12d1:14db)."
echo "   WebUI em http://192.168.1.1  (SMS na aba Mensagens)."
echo "   Se algum bloco der timeout: firme a conexão USB e rode de novo (blocos rejeitados não gravam)."
