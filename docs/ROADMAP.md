# Modem4G Pro — Roadmap

Transformar o Modem4G de um painel simples num **centro de controle do modem**:
SMS completo, uso de dados sob controle, **API local** para outros apps, **automações**
e integração com **n8n** — mantendo o jeito "universal, sem Xcode/Homebrew, 1 clique".

> Status: **planejamento**. Este doc é a fonte da verdade; a gente marca os checkboxes
> conforme entrega. Cada fase sai **usável** por si só.

---

## 1. Princípios

- **Cada fase é utilizável** — nada de big-bang. Entrega incremental.
- **Sem dependências pesadas no app** — nativo (Swift/AppKit + Network.framework). Zero Node/Electron dentro do app.
- **Universal + self-contained** — continua rodando em Intel e Apple Silicon, instalado pelo `.pkg`.
- **Local-first e seguro** — a API nasce só em `127.0.0.1` com chave; expor na LAN é opt-in com aviso.
- **O modem é a fonte da verdade** — o app conversa com a WebUI HTTP do modem (`192.168.1.1`); o app guarda cache, histórico e regras.

---

## 2. Arquitetura

```
┌───────────────────────────── Modem4G.app (macOS, nativo) ─────────────────────────────┐
│                                                                                        │
│  UI (AppKit, menu lateral)     Núcleo                     Servidor API (Network.fwk)   │
│  ┌───────────────┐   ┌──────────────────────────┐   ┌───────────────────────────────┐ │
│  │ Dashboard     │   │ ModemClient (HTTP→modem) │   │ REST local  127.0.0.1:8787    │ │
│  │ SMS           │◄─►│  status/sms/usage/net    │◄─►│  (chave de API, opcional LAN) │ │
│  │ Dados         │   │ Store (SQLite/JSON)      │   │  + Webhooks de saída          │ │
│  │ Rede          │   │  cache SMS, histórico,   │   └───────────────▲───────────────┘ │
│  │ Automações    │   │  regras, settings        │                   │                 │
│  │ API           │   │ AutomationEngine         │───────────────────┘                 │
│  │ Ajustes       │   │  gatilhos → ações        │                                      │
│  └───────────────┘   └──────────────────────────┘                                      │
└────────────────────────────────────────────────────────────────────────────────────────┘
        │                                   ▲                         ▲
        │ switch USB (setuid helper)        │ HTTP (192.168.1.1)      │ REST + webhooks
        ▼                                   ▼                         ▼
   modem (CD→HiLink)                  Modem Huawei E3272         n8n / outros apps / scripts
```

**Componentes:**
- **ModemClient** — camada única que fala com a WebUI do modem (token de sessão, XML→modelo). Hoje está espalhado no `poll()`; vira um módulo.
- **Store** — persistência local em `~/Library/Application Support/Modem4G/` (SQLite ou JSON): cache de SMS, histórico de uso por dia/mês, regras de automação, settings, chave de API.
- **API Server** — `NWListener` (Network.framework, nativo) servindo REST em `127.0.0.1:8787`.
- **AutomationEngine** — observa eventos (SMS novo, limite de dados, conexão) e dispara ações/webhooks.

**Evolução do build:** de um `main.swift` único para **vários arquivos Swift** compilados por um
`build.sh` (ou um `Package.swift` SwiftPM) — continua gerando o `.app` universal sem Xcode.

---

## 3. Telas (UI com menu lateral)

| Seção | Conteúdo |
|---|---|
| **Dashboard** | Status, sinal (RSSI/RSRP/SINR), operadora, tipo de rede, velocidade ao vivo, uso do mês, botão conectar/desligar dados |
| **SMS** | Caixa de entrada / enviados / rascunhos, **conversas por contato**, compor e enviar, apagar, marcar lida, encaminhar; badge de não lidas |
| **Dados** | Sessão / mês / total, **resetar contador**, **ciclo mensal** configurável, **limite + alertas**, gráfico por dia |
| **Rede** | Banda LTE, Cell ID, modo de rede (auto/4G/3G), seleção de operadora, APN |
| **Automações** | Lista de regras (gatilho → ação), criar/editar/testar, log de execuções |
| **API** | Liga/desliga o servidor, mostra a **chave**, URL, endpoints, exemplos (curl/Shortcuts), webhooks |
| **Ajustes** | Início automático, notificações, tema, prioridade de Wi-Fi, idioma |

---

## 4. SMS (via WebUI do modem)

Endpoints Huawei (todos precisam do token de sessão de `/api/webserver/SesTokInfo` → headers `__RequestVerificationToken`):

| Ação | Endpoint | Método |
|---|---|---|
| Contagem | `/api/sms/sms-count` | GET |
| Listar | `/api/sms/sms-list` | POST (XML: PageIndex, ReadCount, BoxType) |
| Enviar | `/api/sms/send-sms` | POST (XML: Index=-1, Phones/Phone, Content, Length, Date) |
| Apagar | `/api/sms/delete-sms` | POST (Index) |
| Marcar lida | `/api/sms/set-read` | POST (Index) |

Recursos do app: conversas agrupadas por número, notificação nativa de SMS novo (polling do `sms-count` → se subiu, busca os novos), encaminhamento (SMS→webhook/outro número), envio em massa (lista de números).

---

## 5. API local (Modem4G como serviço)

Servidor REST embutido, `127.0.0.1:8787` por padrão. Auth: header `Authorization: Bearer <chave>`
(chave gerada e mostrada na aba API). Expor na LAN (`0.0.0.0`) é opcional, com aviso.

| Endpoint | Método | Descrição |
|---|---|---|
| `/api/v1/status` | GET | conexão, sinal, tipo de rede, operadora |
| `/api/v1/usage` | GET | sessão / mês / total + limite |
| `/api/v1/sms?box=inbox&limit=50` | GET | lista SMS |
| `/api/v1/sms/send` | POST | `{ "to": "...", "message": "..." }` |
| `/api/v1/sms/{id}` | DELETE | apaga SMS |
| `/api/v1/data` | POST | `{ "on": true|false }` liga/desliga dados |
| `/api/v1/webhooks` | GET/POST | configura webhooks de eventos |

Respostas em JSON. Isso é o que permite **outros apps/scripts mandarem SMS** pelo modem,
e é o que o **n8n** consome.

---

## 6. Automação

**Gatilhos:** `sms.received` (filtros: remetente, contém/regex no texto), `data.threshold`
(≥ X% ou GB do plano), `connection.changed` (subiu/caiu), `signal.low`, `schedule` (cron).

**Ações:** encaminhar pra **webhook** (POST JSON), **enviar SMS** (auto-resposta/encaminhar),
rodar **Atalho/_shell_**, **notificação**, ligar/desligar dados.

Regras salvas como JSON no Store; UI pra montar sem código. Exemplo:
> "SMS de qualquer número contendo `código` → encaminha pro meu Telegram (webhook n8n)".

---

## 7. n8n — estratégia

Embutir o n8n no app seria pesado (Node.js, +300 MB). Em vez disso, **integração nativa**:

1. **App → n8n:** webhooks de saída. Em cada evento (SMS novo, etc.), o app faz POST no
   webhook do n8n. (Config na aba API/Automações.)
2. **n8n → App:** nós HTTP Request do n8n chamam a **API local** (`/api/v1/sms/send`, etc.).
3. **Receitas prontas** (em `docs/n8n/`): "SMS → Telegram", "alerta de limite de dados",
   "SMS de entrada → planilha".
4. **(Opcional, Fase 3+)** um "sidecar": botão que instala/roda o n8n via Docker ou `npx`
   e pré-configura a conexão — poder total do n8n sem inchar o app.

Resultado: toda a força do n8n, app continua leve.

---

## 8. Fases e entregas

### 🟢 Fase 1 — Base profissional
- [ ] Refatorar: `ModemClient` + `Store` + múltiplos arquivos Swift + `build.sh` novo
- [ ] UI com menu lateral (NSSplitView) e seções
- [ ] **SMS completo**: listar, conversas, enviar, apagar, marcar lida, notificação de novo
- [ ] **Dados**: sessão/mês/total, resetar, ciclo mensal, limite + alerta, gráfico
- [ ] **Rede**: banda, cell, RSSI/RSRP/SINR, modo de rede
- [ ] Verificar e explicar o "15 GB" (puxar valores reais do modem)

### 🔵 Fase 2 — API local
- [ ] Servidor REST (`NWListener`) em `127.0.0.1:8787` + chave de API
- [ ] Endpoints: status, usage, sms (list/send/delete), data
- [ ] Aba API na UI (liga/desliga, chave, exemplos curl/Shortcuts)
- [ ] Opção de expor na LAN (com aviso) + rate limit

### 🟣 Fase 3 — Automação + n8n
- [ ] AutomationEngine (gatilhos → ações) + UI de regras + log
- [ ] Webhooks de saída (eventos)
- [ ] Receitas de n8n em `docs/n8n/`
- [ ] (Opcional) sidecar n8n (Docker/npx) com 1 clique

### 🟡 Fase 4 — Polimento
- [ ] Item na **barra de menus** (status rápido)
- [ ] Gráficos e temas
- [ ] Mini **dashboard web** servido pela API (ver do celular na mesma rede)
- [ ] Notas de paridade Windows/web

---

## 9. Decisões em aberto (travar antes de codar)

1. **UI:** manter **AppKit** com menu lateral (leve, sem deps) ou migrar pra **SwiftUI** (mais bonito, exige macOS mais novo)?
2. **API:** só **localhost** por padrão, ou já deixar **LAN** opcional desde a Fase 2?
3. **n8n:** só **integração** (webhooks + API), ou já planejar o **sidecar bundled**?
4. **Storage:** **SQLite** (robusto, histórico/consulta) ou **JSON** (simples)?
5. **Escopo:** Mac-only por enquanto, ou já desenhar pensando em **Windows/web** depois?
6. **Build:** seguir com `build.sh` multi-arquivo ou adotar **Package.swift** (SwiftPM)?

> Minha recomendação pra começar: AppKit + menu lateral · API localhost (LAN opt-in depois) ·
> n8n integração (sidecar depois) · **SQLite** · Mac-first · build via `build.sh` multi-arquivo.
> Simples de entregar, dá pra evoluir pra tudo o resto.
