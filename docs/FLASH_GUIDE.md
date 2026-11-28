# Guia de Flash — E3272 HiLink + SMS

> Feito num **Linux** (o `balong_flash` grava pela porta serial). Testado no E3272s-506 / B710S0.
> ⚠️ Risco de brick. O IMEI é preservado **não gravando o Nvimage**.

## Pré-requisitos

- Uma máquina **Linux** com uma porta USB livre.
- Ferramentas do [forth32](https://github.com/forth32) (compile com `make`):
  ```bash
  git clone https://github.com/forth32/balongflash.git     && (cd balongflash && make)
  git clone https://github.com/forth32/balong-usbdload.git && (cd balong-usbdload && make)   # inclui usblsafe-327x.bin
  ```
- O firmware **Universal 22.436.07.00.00** (`.bin`) e a **WebUI 17.100.08** (com SMS). Veja [`../firmware/README.md`](../firmware/README.md).
- `python3`, `7z`.

## Passo 0 — Extrair as partições

A partição **WEBUI_R1** da WebUI 17.100.08 é o que liga o SMS (ela já vem com `sms/config.xml → enable=1`).

Use [`../scripts/prepare_and_flash.sh`](../scripts/prepare_and_flash.sh) OU faça à mão:
```bash
# separa o firmware em partições (com header)
mkdir fp && cd fp && /path/balong_flash -s /path/Firmware_Update_22.436.07.00.00.bin
# para cada partição que vamos gravar, extraia o RAW (sem header): tail -c <tamanho> arquivo.fw
# tamanho = coluna "Размер" da tabela que o -s imprime
```
Monte um diretório com os RAW nomeados **sequencial `NN-<id>-Nome.bin`**, **nesta ordem e PULANDO Nvimage e Ptable**:
```
00-00550103-VxWorks_R1.bin
01-00000105-Kernel_R1.bin
02-00000104-Fastboot_R1.bin
03-00000107-System_R1.bin
04-00000109-APP_R1.bin
05-00000113-WEBUI_R1.bin     <- da WebUI 17.100.08 (SMS=1)
```
- **Nvimage: NÃO gravar** → preserva o IMEI (o Nvimage do firmware genérico tem IMEI zerado `000000000000000`).
- **Ptable: NÃO gravar** → é protegido; o `balong_flash` o rejeita ("Отвергнут блок 0 … таймаут") e ele não precisa (o do modem já está correto). O mesmo vale pra Bootloader/Bootrom.

## Passo 1 — Download mode (pino de boot)

O firmware HiLink não tem porta AT; use o **pino de boot** (aterrar o pino BOOT perto do slot de microSD enquanto pluga). O modem aparece como `12d1:1443` → `/dev/ttyUSB0`.

> 🔌 **Conexão firme é ESSENCIAL.** Placa solta / extensor USB = timeouts e o flash falha. Plugue **direto** numa porta USB e firme a placa.

## Passo 2 — Loader seguro

```bash
cd balong-usbdload
./balong-usbdload -p /dev/ttyUSB0 -x1 usblsafe-327x.bin
# "Удалена процедура flash_eraseall" = ok, o loader seguro removeu o erase-tudo
```

## Passo 3 — Disparar o modo flash

```bash
/path/balong_flash -p /dev/ttyUSB0 -n /caminho/do/conjunto   # dá "Нет ответа em HDLC" (normal) e troca pra 1c05
# agora deve aparecer 12d1:1c05 com /dev/ttyUSB0, ttyUSB1, ttyUSB2
```

## Passo 4 — Gravar (SEMPRE na ttyUSB2)

```bash
/path/balong_flash -p /dev/ttyUSB2 -n /caminho/do/conjunto
# espere "записано" em cada partição e "Перезагрузка модема..." no fim. NÃO interrompa.
```
Se der timeout num bloco (conexão): confirme que a placa está firme e **repita** (os blocos "rejeitados" não foram gravados).

## Passo 5 — Testar

Coloque o **chip (SIM)** e pluge normal. Com SIM, o modem sobe em **HiLink (`12d1:14db`)**. Teste:
```bash
# no Linux: a interface enxXXXX pega IP via DHCP (ex. 192.168.1.100), gateway 192.168.1.1
curl http://192.168.1.1/api/global/module-switch     # deve ter <sms_enabled>1</sms_enabled>
curl http://192.168.1.1/api/sms/sms-count             # conta as mensagens
```

Pronto. Agora use no [Windows](WINDOWS.md) ou [macOS](MACOS.md).

## Dicas / armadilhas

- `pkill`/`pgrep` do balong_flash: use **`-x balong_flash`** (sem `-f`, senão mata o próprio shell).
- Sem SIM o modem fica em modo *stick* (`12d1:1442`, porta AT) — útil pra rodar `AT^...`. **Com** SIM vira HiLink.
- `AT^SETPORT` responde OK mas **não persiste** neste firmware — não conte com ele pra mudar o modo.
