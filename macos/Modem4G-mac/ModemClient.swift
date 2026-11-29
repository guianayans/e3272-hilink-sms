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
    // GET simples
    static func get(_ path: String, _ done: @escaping (String?) -> Void) {
        guard let url = URL(string: BASE + path) else { done(nil); return }
        var req = URLRequest(url: url); req.timeoutInterval = 8
        URLSession.shared.dataTask(with: req) { d, _, _ in
            done(d.flatMap { String(data: $0, encoding: .utf8) })
        }.resume()
    }

    // POST com token de sessão (necessário p/ enviar/apagar SMS, trocar dados, etc.)
    static func post(_ path: String, xml: String, _ done: @escaping (String?) -> Void) {
        get("/api/webserver/SesTokInfo") { s in
            let tok = s.flatMap { xmlVal($0, "TokInfo") } ?? ""
            let ses = s.flatMap { xmlVal($0, "SesInfo") } ?? ""
            guard let url = URL(string: BASE + path) else { done(nil); return }
            var req = URLRequest(url: url); req.httpMethod = "POST"; req.timeoutInterval = 8
            req.setValue(tok, forHTTPHeaderField: "__RequestVerificationToken")
            if !ses.isEmpty { req.setValue("SessionID=" + ses, forHTTPHeaderField: "Cookie") }
            req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            let body = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><request>\(xml)</request>"
            req.httpBody = body.data(using: .utf8)
            URLSession.shared.dataTask(with: req) { d, _, _ in
                done(d.flatMap { String(data: $0, encoding: .utf8) })
            }.resume()
        }
    }

    // ===== SMS =====
    static func smsList(box: Int = 1, page: Int = 1, count: Int = 50, _ done: @escaping ([SMSMessage]) -> Void) {
        let xml = "<PageIndex>\(page)</PageIndex><ReadCount>\(count)</ReadCount>"
                + "<BoxType>\(box)</BoxType><SortType>0</SortType><Ascending>0</Ascending><UnreadPreferred>0</UnreadPreferred>"
        post("/api/sms/sms-list", xml: xml) { s in
            DispatchQueue.main.async { done(parseSMSList(s, box: box)) }
        }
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
