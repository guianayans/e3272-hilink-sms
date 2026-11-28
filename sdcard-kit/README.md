# Kit no microSD (dentro do modem)

O E3272 tem slot de **microSD**. A ideia: copiar um kit pequeno pro cartão e deixá-lo dentro do modem, pra o kit (instalador do Mac + guia) **viajar junto** e aparecer em qualquer computador.

## O que copiar pro cartão

Copie para a raiz do microSD:
- a pasta [`../macos/Modem4G-mac/`](../macos/Modem4G-mac) (o app do Mac + `install/install.sh`)
- os [`../docs/`](../docs) (guia de flash e de uso)
- este `README.md`

Um cartão de **256 MB** sobra (o kit tem poucos MB).

## Importante — o SD aparece como drive?

Depende de dois ajustes no modem:
1. **`sdcard_enabled`** no WebUI — vem **desligado** (`0`) no flash padrão. Para ligar, grave uma WEBUI_R1 com `/WebApp/common/config/sdcard/config.xml → <enable>1</enable>` (mesma técnica do SMS — veja [`../docs/RE_FINDINGS.md`](../docs/RE_FINDINGS.md)). Aí aparece a aba **Cartão SD** no WebUI.
2. **Expor como drive USB**: com `sdcard_enabled=1`, dá pra alternar no WebUI entre "SD via WebUI" e "SD como drive USB". Como drive, ele monta em qualquer PC/Mac.

> Observação honesta: o **app do Mac ainda precisa de 1 instalação** (o macOS não roda app direto de drive, por segurança). O SD serve pra **carregar** o instalador + o guia, não pra rodar sozinho. No **Windows** você não precisa de nada mesmo (plug-and-play).

## Alternativa sem SD

Não quer mexer no SD? O jeito mais simples continua sendo **clonar este repositório** em qualquer máquina.
