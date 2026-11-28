# Switch manual / portátil (qualquer Mac — até antigos — e qualquer OS)

O modem só vira HiLink depois do switch **modo CD (`1f01`) → HiLink**. O app
**Modem4G** faz isso sozinho no Mac, mas se você não puder ou não quiser instalar
o app (ex: um MacBook muito antigo sem toolchain), dá pra trocar **na mão**.

> Depois do switch, **internet + WebUI + SMS funcionam só no navegador**
> (`http://192.168.1.1`) — em qualquer macOS, até antigo (CDC-ECM é nativo).
> E o microSD aparece como pendrive automaticamente.

Mensagem exata deste modem (HuaweiNewMode, 31 bytes):

```
55534243123456780000000000000011062000000101000100000000000000
```

## Opção A — `usb_modeswitch` (mais fácil, sem compilar)

```bash
# macOS:
brew install usb-modeswitch
# Linux:
sudo apt install usb-modeswitch

usb_modeswitch -v 0x12d1 -p 0x1f01 \
  -M 55534243123456780000000000000011062000000101000100000000000000
```

- `-p 0x1f01` é o modo CD deste modem. Se o seu enumerar com outro PID de CD,
  troque o `-p`. Veja o PID com `lsusb` (Linux) ou
  `system_profiler SPUSBDataType | grep -i -A3 huawei` (macOS).

## Opção B — o switcher em C (o mesmo que o app usa)

Fonte: [`../macos/Modem4G-mac/install/modem4g-hlswitch.c`](../macos/Modem4G-mac/install/modem4g-hlswitch.c)

```bash
brew install libusb
clang modem4g-hlswitch.c -o hlswitch \
  -I"$(brew --prefix libusb)/include" -L"$(brew --prefix libusb)/lib" -lusb-1.0
./hlswitch        # com o modem plugado em modo CD
```

## Opção C — Linux

Na maioria das distros o kernel + `usb_modeswitch` trocam **sozinhos** ao plugar.
Se não trocar, use a Opção A.

---

Depois de qualquer opção, o modem re-enumera: aparece a **placa de rede (HiLink)**
com internet + WebUI em `http://192.168.1.1`, e o **microSD como drive USB**.
O switch precisa ser refeito a cada vez que o modem é religado (é o que o app
automatiza no Mac; no Windows o próprio sistema cuida via RNDIS).
