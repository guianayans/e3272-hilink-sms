import Foundation

// Camada única de conversa com a WebUI do modem (GET/POST + SMS).
// (top-level code fica só no main.swift; aqui só declarações.)

struct SMSMessage {
    let index: String
    let phone: String
    let content: String
    let date: String
    let box: Int        // 1 = recebidas, 2 = enviadas
    let unread: Bool
}

func xmlEscape(_ s: String) -> String {
    s.replacingOccurrences(of: "&", with: "&amp;")
     .replacingOccurrences(of: "<", with: "&lt;")
     .replacingOccurrences(of: ">", with: "&gt;")
}
func xmlUnescape(_ s: String) -> String {
    s.replacingOccurrences(of: "&lt;", with: "<")
     .replacingOccurrences(of: "&gt;", with: ">")
     .replacingOccurrences(of: "&quot;", with: "\"")
     .replacingOccurrences(of: "&apos;", with: "'")
     .replacingOccurrences(of: "&amp;", with: "&")
}

enum Modem {
    // IMPORTANTE: o webserver do modem é o mini_httpd/1.19 (2003), MUITO frágil. O URLSession/CFNetwork
    // manda os headers e o corpo em pacotes TCP separados, e o mini_httpd responde erro 113017 nos POSTs
    // de SMS. O curl manda tudo num pacote só e funciona 100%. Então falamos com o modem via /usr/bin/curl.
    // Fila SERIAL: um curl por vez. O mini_httpd trava (113017) com requests concorrentes;
    // serializando, o app se comporta como um curl isolado (que sempre funciona).
    private static let q = DispatchQueue(label: "io.modem4g.http")
    private static func curlRun(_ args: [String], _ done: @escaping (String?) -> Void) {
        q.async {
            let p = Process(); p.launchPath = "/usr/bin/curl"
            p.arguments = ["-s", "--max-time", "9", "-H", "Connection: close"] + args
            let out = Pipe(); p.standardOutput = out; p.standardError = Pipe()
            do { try p.run() } catch { done(nil); return }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            let s = data.isEmpty ? nil : String(decoding: data, as: UTF8.self)   // lossy: nunca falha por byte inválido
            done(s)   // callers já fazem DispatchQueue.main quando precisam
        }
    }

    // GET simples (via curl)
    static func get(_ path: String, _ done: @escaping (String?) -> Void) {
        curlRun([BASE + path], done)
    }

    // POST. IMPORTANTE: neste E3272 o /api/webserver/SesTokInfo dá 100002 E, ao ser chamado,
    // "liga" a exigência de token CSRF no modem (POSTs seguintes dão erro 113017). Por isso o 1º
    // POST é SEMPRE direto (sem token). Só se o firmware responder com erro de token é que buscamos
    // o SesTokInfo e repetimos — assim firmwares que exigem token continuam funcionando.
    static func post(_ path: String, xml: String, _ done: @escaping (String?) -> Void) {
        rawPost(path, xml: xml, token: "", cookie: "") { s in
            if let s = s, s.contains("125003") {   // 125003 = token CSRF errado (113017 é "SMS ocupado", tratado com retry no smsList)
                get("/api/webserver/SesTokInfo") { t in
                    let tok = t.flatMap { xmlVal($0, "TokInfo") } ?? ""
                    let ses = t.flatMap { xmlVal($0, "SesInfo") } ?? ""
                    if tok.isEmpty { done(s) }
                    else { rawPost(path, xml: xml, token: tok, cookie: ses.isEmpty ? "" : "SessionID=" + ses, done) }
                }
            } else { done(s) }
        }
    }
    private static func rawPost(_ path: String, xml: String, token: String, cookie: String, _ done: @escaping (String?) -> Void) {
        var args = ["-H", "Content-Type: text/xml"]
        if !token.isEmpty { args += ["-H", "__RequestVerificationToken: " + token] }
        if !cookie.isEmpty { args += ["-H", "Cookie: " + cookie] }
        // --data-binary com @- (stdin) seria mais seguro, mas args do Process não passam por shell,
        // então o corpo literal é seguro aqui. É o conteúdo do próprio usuário (texto do SMS).
        args += ["--data-binary", "<?xml version=\"1.0\"?><request>\(xml)</request>", BASE + path]
        curlRun(args, done)
    }

    // ===== SMS =====
    // Lista uma PÁGINA de SMS. Re-tenta no 113017 transiente (logo após reconectar).
    // IMPORTANTE (descoberto por RE + teste 2026-11-30): o modem REJEITA ReadCount alto com
    // erro 113017 de forma DETERMINÍSTICA — ReadCount<=50 funciona, >=80 sempre dá 113017.
    // (Era ESSA a causa do "SMS não carrega no app": o reload usava ReadCount=100.)
    // Por isso o default é 50 e NUNCA se deve passar count alto; para ler tudo use smsListAll (pagina).
    static func smsList(box: Int = 1, page: Int = 1, count: Int = 50, retries: Int = 5, _ done: @escaping ([SMSMessage]) -> Void) {
        let count = min(count, 50)   // trava de segurança: acima de ~50 o modem devolve 113017
        let xml = "<PageIndex>\(page)</PageIndex><ReadCount>\(count)</ReadCount>"
                + "<BoxType>\(box)</BoxType><SortType>0</SortType><Ascending>0</Ascending><UnreadPreferred>0</UnreadPreferred>"
        post("/api/sms/sms-list", xml: xml) { s in
            let busy = (s ?? "").contains("113017") || (s ?? "").contains("113018") || (s ?? "").contains("100005")
            if busy && retries > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
                    smsList(box: box, page: page, count: count, retries: retries - 1, done)
                }
            } else {
                DispatchQueue.main.async { done(parseSMSList(s, box: box)) }
            }
        }
    }

    // Lê TODAS as mensagens de uma caixa, paginando em blocos de 50 (abaixo do limite do modem).
    static func smsListAll(box: Int, pageSize: Int = 50, maxPages: Int = 20, _ done: @escaping ([SMSMessage]) -> Void) {
        var all: [SMSMessage] = []
        func fetchPage(_ page: Int) {
            smsList(box: box, page: page, count: pageSize) { msgs in
                all += msgs
                if msgs.count >= pageSize && page < maxPages { fetchPage(page + 1) }
                else { done(all) }
            }
        }
        fetchPage(1)
    }

    static func parseSMSList(_ s: String?, box: Int) -> [SMSMessage] {
        guard let s = s else { return [] }
        var out: [SMSMessage] = []
        var from = s.startIndex
        while let a = s.range(of: "<Message>", range: from..<s.endIndex),
              let b = s.range(of: "</Message>", range: a.upperBound..<s.endIndex) {
            let blk = String(s[a.upperBound..<b.lowerBound])
            out.append(SMSMessage(
                index: xmlVal(blk, "Index") ?? "",
                phone: xmlUnescape(xmlVal(blk, "Phone") ?? ""),
                content: xmlUnescape(xmlVal(blk, "Content") ?? ""),
                date: xmlVal(blk, "Date") ?? "",
                box: box,
                unread: (xmlVal(blk, "Smstat") ?? "1") == "0"))
            from = b.upperBound
        }
        return out
    }

    static func smsSend(to: String, content: String, _ done: @escaping (Bool) -> Void) {
        let phones = to.split(separator: ",")
            .map { "<Phone>\(xmlEscape($0.trimmingCharacters(in: .whitespaces)))</Phone>" }.joined()
        let df = DateFormatter(); df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let xml = "<Index>-1</Index><Phones>\(phones)</Phones><Sca></Sca>"
                + "<Content>\(xmlEscape(content))</Content><Length>\(content.count)</Length>"
                + "<Reserved>1</Reserved><Date>\(df.string(from: Date()))</Date>"
        post("/api/sms/send-sms", xml: xml) { s in
            DispatchQueue.main.async { done((s ?? "").contains("OK")) }
        }
    }

    static func smsDelete(index: String, _ done: @escaping (Bool) -> Void) {
        post("/api/sms/delete-sms", xml: "<Index>\(index)</Index>") { s in
            DispatchQueue.main.async { done((s ?? "").contains("OK")) }
        }
    }

    static func smsSetRead(index: String, _ done: @escaping (Bool) -> Void) {
        post("/api/sms/set-read", xml: "<Index>\(index)</Index>") { s in
            DispatchQueue.main.async { done((s ?? "").contains("OK")) }
        }
    }

    // Contagem (p/ badge e notificação de novo SMS)
    static func smsUnread(_ done: @escaping (Int) -> Void) {
        get("/api/monitoring/check-notifications") { _ in
            get("/api/sms/sms-count") { s in
                let local = Int(s.flatMap { xmlVal($0, "LocalUnread") } ?? "0") ?? 0
                let sim   = Int(s.flatMap { xmlVal($0, "SimUnread") } ?? "0") ?? 0
                DispatchQueue.main.async { done(local + sim) }
            }
        }
    }
}
