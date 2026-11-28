# Engenharia reversa — como descobrimos

## O problema
No firmware **Universal** o WebUI não mostra SMS: `GET /api/global/module-switch` retorna `<sms_enabled>0</sms_enabled>`, e a API de SMS responde **erro 100002** ("not supported by firmware"). Firmwares de operadora têm SMS, mas sobem em **stick** (serial, sem HiLink/plug-and-play).

## O que achamos
1. **O código de SMS existe no HiLink.** Extraindo as partições, o daemon `bin/sms`, o `bin/webserver` e o stack de SMS no VxWorks (`SMS_SendMnDataReq`, `NAS_EMM_SMS_*`) **estão presentes** no Universal — idênticos aos do firmware de operadora que faz SMS. Nada foi removido.
2. **O gate é uma config.** Descompilando o `global_module_switch` (em `bin/webserver`, ARM/Ghidra), ele monta a resposta lendo cada módulo com:
   ```c
   cfg_get_config("sms", "enable", buf, &len);
   if (fail || strcmp(buf,"1") != 0) buf = "0";   // some do WebUI
   ```
   E `cfg_get_config_path` lê de `/WebApp/<operadora>/config/` ou do fallback `/WebApp/common/config/` → ou seja, **`/WebApp/common/config/sms/config.xml` → `<enable>`**.
3. **A WebUI 17.100.08 "general" já traz `<enable>1</enable>`** no `sms/config.xml` (a Universal traz `0`). Então basta gravar essa WebUI.

## Detalhes úteis
- **Filesystem:** as partições System/APP/WEBUI são **YAFFS2, layout 2048+16** (packed_tags2: seq, objId, chunkId, nBytes). Os extratores estão em [`../scripts/`](../scripts) (`yaffs_scan.py` detecta o layout, `yaffs_extract.py` extrai).
- **HiLink vs stick depende do SIM:** com SIM o modem enumera **14db (HiLink/ECM)**; sem SIM fica **1442 (stick, porta AT)**. `AT^SETPORT` aceita mas **não persiste** neste firmware — não dá pra forçar o modo por AT.
- **IMEI:** fica no **Nvimage**. O Nvimage do firmware genérico tem IMEI **zerado** (`000000000000000`). Por isso **nunca gravamos o Nvimage** — assim o IMEI real do aparelho é preservado.
- **Ptable/Bootloader/Bootrom:** o `balong_flash` **rejeita** gravar o Ptable ("Отвергнут блок 0 … таймаут"). Não tem problema: os do aparelho já estão certos; pulamos.
- **Serviços quebrados por flash parcial:** gravar só algumas partições (ou flash truncado por conexão instável) deixa o HiLink subindo mas com DHCP/WebUI mudos. A cura foi um **flash completo e limpo** (conexão firme) do OS + WebUI.

## Resumo do "pulo do gato"
Universal (HiLink, Mac/Win-friendly) **+** WebUI 17.100.08 (SMS=1) **−** Nvimage (preserva IMEI) **−** Ptable (protegido) = **tudo funcionando**.
