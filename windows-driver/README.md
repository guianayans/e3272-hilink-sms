# Driver no Windows (inclusive antigo / sem internet)

A ironia: você precisa do modem pra ter internet, mas um Windows antigo poderia
pedir um driver que normalmente se baixa... da internet. Então aqui vai o plano
offline. **Na maioria dos casos você não precisa de nada.**

## Windows 10 / 11
**Plug-and-play, sem driver.** Coloque o chip, plugue, abra `http://192.168.1.1`.

## Windows 7 / 8, ou sem internet

### 1º) O próprio modem já traz o driver (offline!)
O modem tem um **CD virtual** embutido (é pra isso que ele serve). Ao plugar,
aparece uma unidade de CD "Mobile Partner"/"AutoRun" com o **driver oficial da
Huawei** — que instala **sem internet**. Deixe rodar / rode o `AutoRun.exe`.
Esse é o caminho recomendado e mais confiável.

### 2º) Se aparecer um "dispositivo desconhecido"
Use o INF de emergência desta pasta (`huawei-hilink-rndis.inf`). Ele **não é um
driver próprio** — só manda o Windows usar o **RNDIS que ele já tem embutido**
(`netrndis`/`rndismp.sys`) para o VID/PID do modem.

1. Gerenciador de Dispositivos → ache o dispositivo com `!` (Rede ou Outros).
2. Botão direito → **Atualizar driver** → **Procurar no computador**.
3. Aponte para esta pasta (no cartão do modem, `windows-driver/`).
4. Confirme a instalação.

> ⚠️ Em **Windows 64-bit** um INF **não assinado** pode ser recusado pela
> verificação de assinatura. Se isso acontecer, volte ao passo 1 (o CD do modem),
> que é o driver oficial assinado.

## Depois de instalado
O modem vira uma **placa de rede** (Ethernet via USB) e a internet funciona.
Gerenciamento e **SMS** no navegador: `http://192.168.1.1`.
O **microSD** do modem também aparece como um pendrive automaticamente.
