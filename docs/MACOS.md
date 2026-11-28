# Usar no macOS

No Mac o modem **em HiLink (CDC-ECM) é nativo** — o problema é que o macOS **não troca o modo sozinho** (não tem `usb_modeswitch`). Por isso existe o app **Modem4G**, que faz o switch automático + abre sozinho + dispensa o diálogo de "disco ilegível".

## Instalar o app Modem4G

Pré-requisitos: **Xcode Command Line Tools** (`xcode-select --install`) e **libusb** (`brew install libusb`).

```bash
cd macos/Modem4G-mac
sudo bash install/install.sh
```
O instalador roda o `build.sh` e depois instala:
- compila o `main.swift` → `Modem4G.app` e o helper de switch (`modem4g-hlswitch`, libusb) — roda em **Intel e Apple Silicon**;
- instala o helper setuid-root em `/usr/local/bin/`;
- copia o app pra `/Applications/`;
- registra os LaunchAgents (`io.github.guianayans.modem4g.open`/`switch`) pra abrir/trocar sozinho quando o modem conectar.

## Usar

1. Chip no modem, plugue no Mac.
2. O app abre sozinho, manda a mensagem de switch (`1f01→14db`), fecha o aviso de disco e conecta.
3. Internet funciona (CDC-ECM nativo do macOS, sem driver).
4. WebUI: **`http://192.168.1.1`** (o app aponta pra cá). **SMS** na aba Mensagens.

## Permissões (macOS Tahoe+)

Na primeira vez, autorize em Ajustes do Sistema:
- **Rede Local** (pra falar com o modem)
- **Acessibilidade** (pra o app clicar em "Ignorar" no diálogo de disco)
- **Volumes removíveis** (pra dispensar o disco)

## Detalhes técnicos

- O switch é uma mensagem **bulk** de 31 bytes pro endpoint `0x01` (a mesma do `usb_modeswitch` HuaweiNewMode), feita pelo `modem4g-hlswitch` (libusb).
- O app não usa webview; é AppKit puro, consultando a API XML do modem em `192.168.1.1`.
- **Mac antigo, ou sem querer instalar o app:** veja [`SWITCH_MANUAL.md`](SWITCH_MANUAL.md) — troca o modo com `usb_modeswitch` (sem compilar nada) e você usa só o navegador. Serve pra Linux/Windows também.
