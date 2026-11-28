# Usar no Windows

**Não precisa baixar nenhum driver.** O E3272 em HiLink é plug-and-play no Windows.

## Como usar

1. Coloque o **chip (SIM)** no modem.
2. Plugue numa porta USB.
3. O Windows instala sozinho o driver **RNDIS** (o modem aparece como *"Remote NDIS based Internet Sharing Device"*). A internet já funciona.
   - Se um Windows mais antigo pedir driver, ele está no **CD virtual do próprio modem** (autorun) — não precisa baixar nada.
4. Abra o navegador em **`http://192.168.1.1`** → é o WebUI.
5. **SMS:** no WebUI, aba **Mensagens / SMS** (habilitada por este flash).

## Windows antigo (7/8) ou sem internet

Nesses casos, veja [`../windows-driver/`](../windows-driver/): o driver **oficial já vem no CD virtual do modem** (instala offline), e há um INF de emergência caso apareça "dispositivo desconhecido".

## Observações

- O endereço é `192.168.1.1` (este firmware), não `192.168.8.1`.
- Internet aparece como uma placa de rede Ethernet (via USB) — nada pra configurar.
- Não é preciso o "Mobile Partner" nem app nenhum — tudo pelo navegador.
- O **microSD** do modem aparece como pendrive automaticamente (plug-and-play).
