# Firmware (não incluído aqui)

O firmware é propriedade da Huawei; **não é redistribuído neste repo**. Baixe de uma fonte confiável e confira o nome/versão.

## 1) Firmware base — Universal `22.436.07.00.00`
Arquivo original: **`Firmware_Update_22.436.07.00.00.exe`** (ZIP ~19 MB; o `.exe` ~70 MB; o `.bin` interno ~54 MB).
- `md5` do `.exe` que usamos: `2809dade634415eb6d86e32a8a6a1c18`
- Marca interna esperada (strings): `B710S0:22.436.07.00.00`, `HWEW11.1`, `E3272s-153_22.436.07.00.00shuaxin`.

Fontes (mirrors de terceiros — valem como referência, podem sair do ar):
- 3ginfo.ru → página "Прошивка Huawei E3272s-153 22.436.07.00.00 Universal" (`downloads987.html`)
- huaweiflashfiles.com → "Huawei E3272 Firmware 22.436.07.00.00 Universal"
- dc-unlocker.com → lista de firmwares E3272

**Extrair o `.bin`** (o firmware fica embutido como recurso no `.exe`):
```bash
7z x -o out Firmware_Update_22.436.07.00.00.exe
# o .bin é o arquivo grande (~54 MB) dentro de out/ (recurso .rsrc/.../BIN/...)
```

## 2) WebUI com SMS — `17.100.08.00.03` "general" (Hilink V7R1)
Arquivo: **`WEBUI_17.100.08.00.03_Hilink_V7R1_V3R2_V3R3.BIN`** (dentro do pacote `Huawei_E3272s_WebUI_17.100.08.00.03_general`).
- Já traz `/WebApp/common/config/sms/config.xml → <enable>1</enable>` (é o que liga o SMS).
- É **assinado**, então o `balong_flash` recusa o `.bin` inteiro (erro 65). Por isso gravamos só a **partição WEBUI_R1 crua** (via `-n`), que não passa pela checagem de assinatura.

Fonte: 3ginfo.ru / huaweiflashfiles (pacote "WebUI 17.100.08.00.03 general").

## Verificação
Depois de extrair, confirme com:
```bash
/path/balong_flash -s firmware.bin   # deve mostrar "Версия: 22.436.07.00.00", "Платформа: B710S0", "подпись: не найдена"
```
