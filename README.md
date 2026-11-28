# E3272 HiLink + SMS 🧟‍♂️⚡ ("Frankenmodem")

<p align="center"><img src="docs/images/logo.png" width="128" alt="Modem4G"></p>

Transforme um **Huawei E3272** (modem LTE Balong) num modem **totalmente desbloqueado**:
**internet plug-and-play (HiLink/CDC-ECM) + WebUI + SMS**, com o **IMEI preservado**, funcionando no **macOS** (app nativo incluso) e no **Windows** (sem driver).

> O firmware HiLink "Universal" do E3272 vem com o **SMS desativado**. Os firmwares de operadora têm SMS mas rodam em modo *stick* (sem HiLink/plug-and-play). Aqui a gente descobriu (por engenharia reversa) que **o SMS só está travado por configuração, não removido** — e consertou, mantendo o HiLink e o IMEI.

<p align="center"><i>Adicione aqui um screenshot do WebUI com a aba SMS (docs/images/webui-sms.png) 📸</i></p>

---

## ✅ Resultado

| Recurso | Status |
|---|---|
| HiLink / CDC-ECM (Mac plug-and-play) | ✅ |
| RNDIS (Windows plug-and-play, sem driver) | ✅ |
| Internet (4G/3G) | ✅ |
| WebUI (`http://192.168.1.1`) | ✅ |
| **SMS** (ler/enviar pelo WebUI) | ✅ |
| IMEI original preservado | ✅ |

Modelo testado: **E3272s-506**, chip **Balong Hi6920 V7R1**, plataforma **B710S0**, firmware **22.436.07.00.00 Universal** + WebUI **17.100.08.00.03** (com SMS habilitado).

---

## 🧠 A ideia em uma frase

O WebUI expõe o SMS só se `/WebApp/common/config/sms/config.xml` tiver `<enable>1</enable>`. A WebUI "Universal" vem com `0`; a **17.100.08 "general" vem com `1`**. Então: grava o firmware Universal (HiLink) + a WebUI 17.100.08 (SMS ligado), **pulando o Nvimage** (preserva IMEI) e o **Ptable** (protegido, não precisa). Detalhes em [`docs/RE_FINDINGS.md`](docs/RE_FINDINGS.md).

---

## 🔁 Fluxo do flash

```mermaid
flowchart TD
    A[Modem E3272] -->|pino de boot| B[Download mode 1443/ttyUSB0]
    B -->|balong-usbdload -x1 usblsafe| C[Loader seguro: flash_eraseall removido]
    C -->|trigger| D[1c05 + 3 TTY — modo flash]
    D -->|balong_flash -n na ttyUSB2| E[Grava: VxWorks, Kernel, Fastboot, System, APP, WEBUI_R1]
    E -.pula.-> F[Nvimage ❌ preserva IMEI / Ptable ❌ protegido]
    E -->|reboot + SIM| G[HiLink 14db + internet + WebUI + SMS ✅]
```

---

## 🚀 Começe aqui

1. **Consiga o firmware** → [`firmware/README.md`](firmware/README.md) (o `.bin` da Huawei não é redistribuído aqui)
2. **Flash** → [`docs/FLASH_GUIDE.md`](docs/FLASH_GUIDE.md)
3. **Usar no Windows** → [`docs/WINDOWS.md`](docs/WINDOWS.md) — plug-and-play, só abrir `192.168.1.1`
4. **Usar no macOS** → [`docs/MACOS.md`](docs/MACOS.md) — instale o app [`Modem4G`](macos/Modem4G-mac) (switch automático + WebUI + SMS)

## 📦 Conteúdo

```
scripts/     yaffs_scan.py, yaffs_extract.py (extratores YAFFS próprios) + flash helpers
macos/       Modem4G-mac/ — app nativo (AppKit) que faz o switch HiLink + abre sozinho no Mac
docs/        guia de flash, uso Windows/macOS, achados da engenharia reversa, notas de dev
firmware/    de onde baixar o firmware + a WebUI com SMS
windows-driver/  driver offline p/ Windows antigo (INF) + instruções
sdcard-kit/  kit pra copiar num microSD e deixar dentro do modem (leia o README de lá)
```

## 💳 Dica: kit no microSD

O E3272 tem slot de microSD. Dá pra copiar o conteúdo de [`sdcard-kit/`](sdcard-kit) num cartão e **deixar dentro do modem** — assim o kit (instalador do Mac + guia) viaja junto. Veja [`sdcard-kit/README.md`](sdcard-kit/README.md).

---

## ⚠️ Aviso

Flashear modem tem risco de **brick**. Faça por sua conta e risco. O IMEI é preservado **pulando o Nvimage** — não grave o Nvimage do firmware genérico (ele tem IMEI zerado). O firmware é propriedade da Huawei e **não é incluído** neste repo. Testado no E3272s-506; outras variantes podem diferir.

## 🙏 Créditos

- [forth32](https://github.com/forth32) — `balong_flash` e `balong-usbdload`
- Engenharia reversa, método e app **Modem4G**: este projeto
- Comunidade 3ginfo / chouffy.net pela base de conhecimento do E3272
