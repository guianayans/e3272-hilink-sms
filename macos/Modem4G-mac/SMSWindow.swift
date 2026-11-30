import Cocoa

final class ClickableView: NSView {
    var onClick: (() -> Void)?
    override func mouseDown(with e: NSEvent) { onClick?() }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

// Agenda simples de contatos: número -> nome, persistida em ~/Library/Application Support/Modem4G/contacts.json
enum Contacts {
    private static let fileURL: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        let dir = base.appendingPathComponent("Modem4G", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("contacts.json")
    }()
    static var map: [String: String] = {
        guard let d = try? Data(contentsOf: fileURL),
              let m = try? JSONDecoder().decode([String: String].self, from: d) else { return [:] }
        return m
    }()
    static func save() { if let d = try? JSONEncoder().encode(map) { try? d.write(to: fileURL) } }
    // Chave normalizada: só dígitos (junta "+5562..." e "5562..."); remetentes alfanuméricos (ex. "Vivo") ficam como estão.
    static func key(_ phone: String) -> String { let d = phone.filter { $0.isNumber }; return d.isEmpty ? phone : d }
    static func name(_ phone: String) -> String? {
        let n = map[key(phone)]; return (n?.isEmpty ?? true) ? nil : n
    }
    static func display(_ phone: String) -> String { name(phone) ?? phone }
    static func set(_ phone: String, _ name: String) {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { map.removeValue(forKey: key(phone)) } else { map[key(phone)] = t }
        save()
    }
}

// Aba Mensagens estilo WhatsApp: conversas à esquerda, balões à direita, campo de envio embaixo.
final class SMSView: NSView {
    private var convos: [(phone: String, msgs: [SMSMessage])] = []
    private var selected = -1
    private var selectedPhone: String?          // seleção robusta por número (sobrevive ao reload)
    private var pending: Set<String> = []        // conversas criadas em "Nova" ainda sem msg no servidor
    private let convoStack = NSStackView()
    private let bubbleStack = NSStackView()
    private var bubbleScroll: NSScrollView!
    private let headerName = mkLabel("Mensagens", 15, C_TXT, .bold)
    private let editBtn = NSButton(title: "✏︎", target: nil, action: nil)
    private let msgField = NSTextField()
    private let statusLbl = mkLabel("", 11, C_DIM, .regular)
    private let emptyLbl = mkLabel("Selecione uma conversa à esquerda.", 13, C_DIM, .regular)

    override init(frame: NSRect) { super.init(frame: frame); build(); reload() }
    required init?(coder: NSCoder) { fatalError() }

    private func build() {
        wantsLayer = true; layer?.backgroundColor = C_BG.cgColor
        translatesAutoresizingMaskIntoConstraints = false

        // ---- Coluna esquerda: lista de conversas ----
        let left = NSView(); left.wantsLayer = true; left.layer?.backgroundColor = C_PANEL.cgColor
        left.translatesAutoresizingMaskIntoConstraints = false
        let leftHdr = mkLabel("Conversas", 13, C_DIM, .bold)
        let newBtn = NSButton(title: "Nova", target: self, action: #selector(newConvo))
        newBtn.bezelStyle = .rounded; newBtn.translatesAutoresizingMaskIntoConstraints = false
        // Atualizar: recarrega a lista nativa (útil se o modem travou um POST transiente e já voltou).
        let refreshBtn = NSButton(title: "↻", target: self, action: #selector(doReload))
        refreshBtn.bezelStyle = .rounded; refreshBtn.translatesAutoresizingMaskIntoConstraints = false
        refreshBtn.toolTip = "Atualizar mensagens"
        // Fallback discreto: se precisar, abre a WebUI de SMS do modem no navegador.
        let webBtn = NSButton(title: "Abrir no navegador", target: self, action: #selector(openWebSMS))
        webBtn.bezelStyle = .inline; webBtn.controlSize = .small; webBtn.isBordered = false
        webBtn.contentTintColor = C_DIM; webBtn.translatesAutoresizingMaskIntoConstraints = false
        convoStack.orientation = .vertical; convoStack.alignment = .leading; convoStack.spacing = 2
        convoStack.translatesAutoresizingMaskIntoConstraints = false
        let cScrollDoc = FlippedView(); cScrollDoc.translatesAutoresizingMaskIntoConstraints = false
        cScrollDoc.addSubview(convoStack)
        let cScroll = NSScrollView(); cScroll.drawsBackground = false; cScroll.hasVerticalScroller = true
        cScroll.documentView = cScrollDoc; cScroll.translatesAutoresizingMaskIntoConstraints = false
        [leftHdr, newBtn, refreshBtn, cScroll, webBtn].forEach { left.addSubview($0) }
        NSLayoutConstraint.activate([
            leftHdr.topAnchor.constraint(equalTo: left.topAnchor, constant: 14),
            leftHdr.leadingAnchor.constraint(equalTo: left.leadingAnchor, constant: 16),
            refreshBtn.centerYAnchor.constraint(equalTo: leftHdr.centerYAnchor),
            refreshBtn.trailingAnchor.constraint(equalTo: left.trailingAnchor, constant: -12),
            newBtn.centerYAnchor.constraint(equalTo: leftHdr.centerYAnchor),
            newBtn.trailingAnchor.constraint(equalTo: refreshBtn.leadingAnchor, constant: -6),
            cScroll.topAnchor.constraint(equalTo: leftHdr.bottomAnchor, constant: 10),
            cScroll.leadingAnchor.constraint(equalTo: left.leadingAnchor),
            cScroll.trailingAnchor.constraint(equalTo: left.trailingAnchor),
            cScroll.bottomAnchor.constraint(equalTo: webBtn.topAnchor, constant: -8),
            webBtn.leadingAnchor.constraint(equalTo: left.leadingAnchor, constant: 10),
            webBtn.trailingAnchor.constraint(equalTo: left.trailingAnchor, constant: -10),
            webBtn.bottomAnchor.constraint(equalTo: left.bottomAnchor, constant: -12),
            cScrollDoc.widthAnchor.constraint(equalTo: cScroll.contentView.widthAnchor),
            convoStack.topAnchor.constraint(equalTo: cScrollDoc.topAnchor),
            convoStack.leadingAnchor.constraint(equalTo: cScrollDoc.leadingAnchor),
            convoStack.trailingAnchor.constraint(equalTo: cScrollDoc.trailingAnchor),
            convoStack.bottomAnchor.constraint(lessThanOrEqualTo: cScrollDoc.bottomAnchor),
        ])

        // ---- Coluna direita: thread + envio ----
        let right = NSView(); right.translatesAutoresizingMaskIntoConstraints = false
        let hdrLine = NSView(); hdrLine.wantsLayer = true; hdrLine.layer?.backgroundColor = C_LINE.cgColor
        hdrLine.translatesAutoresizingMaskIntoConstraints = false
        bubbleStack.orientation = .vertical; bubbleStack.alignment = .leading; bubbleStack.spacing = 6
        bubbleStack.translatesAutoresizingMaskIntoConstraints = false
        let bDoc = FlippedView(); bDoc.translatesAutoresizingMaskIntoConstraints = false; bDoc.addSubview(bubbleStack)
        bubbleScroll = NSScrollView(); bubbleScroll.drawsBackground = false; bubbleScroll.hasVerticalScroller = true
        bubbleScroll.documentView = bDoc; bubbleScroll.translatesAutoresizingMaskIntoConstraints = false
        emptyLbl.translatesAutoresizingMaskIntoConstraints = false
        emptyLbl.maximumNumberOfLines = 0; emptyLbl.alignment = .center
        msgField.placeholderString = "Mensagem…"; msgField.font = .systemFont(ofSize: 13)
        msgField.translatesAutoresizingMaskIntoConstraints = false
        let send = NSButton(title: "Enviar", target: self, action: #selector(sendMsg))
        send.bezelStyle = .rounded; send.keyEquivalent = "\r"; send.translatesAutoresizingMaskIntoConstraints = false
        statusLbl.translatesAutoresizingMaskIntoConstraints = false; headerName.translatesAutoresizingMaskIntoConstraints = false
        // Botão de renomear/salvar contato (aparece quando há conversa selecionada)
        editBtn.bezelStyle = .rounded; editBtn.isBordered = false; editBtn.font = .systemFont(ofSize: 15)
        editBtn.toolTip = "Renomear contato"; editBtn.target = self; editBtn.action = #selector(renameContact)
        editBtn.translatesAutoresizingMaskIntoConstraints = false; editBtn.isHidden = true
        [headerName, editBtn, hdrLine, bubbleScroll, emptyLbl, msgField, send, statusLbl].forEach { right.addSubview($0) }
        NSLayoutConstraint.activate([
            headerName.topAnchor.constraint(equalTo: right.topAnchor, constant: 14),
            headerName.leadingAnchor.constraint(equalTo: right.leadingAnchor, constant: 18),
            editBtn.centerYAnchor.constraint(equalTo: headerName.centerYAnchor),
            editBtn.leadingAnchor.constraint(equalTo: headerName.trailingAnchor, constant: 6),
            editBtn.trailingAnchor.constraint(lessThanOrEqualTo: right.trailingAnchor, constant: -18),
            hdrLine.topAnchor.constraint(equalTo: headerName.bottomAnchor, constant: 12),
            hdrLine.leadingAnchor.constraint(equalTo: right.leadingAnchor),
            hdrLine.trailingAnchor.constraint(equalTo: right.trailingAnchor), hdrLine.heightAnchor.constraint(equalToConstant: 1),
            bubbleScroll.topAnchor.constraint(equalTo: hdrLine.bottomAnchor),
            bubbleScroll.leadingAnchor.constraint(equalTo: right.leadingAnchor),
            bubbleScroll.trailingAnchor.constraint(equalTo: right.trailingAnchor),
            bubbleScroll.bottomAnchor.constraint(equalTo: msgField.topAnchor, constant: -10),
            emptyLbl.centerXAnchor.constraint(equalTo: bubbleScroll.centerXAnchor),
            emptyLbl.centerYAnchor.constraint(equalTo: bubbleScroll.centerYAnchor),
            bDoc.widthAnchor.constraint(equalTo: bubbleScroll.contentView.widthAnchor),
            bubbleStack.topAnchor.constraint(equalTo: bDoc.topAnchor, constant: 14),
            bubbleStack.leadingAnchor.constraint(equalTo: bDoc.leadingAnchor, constant: 16),
            bubbleStack.trailingAnchor.constraint(equalTo: bDoc.trailingAnchor, constant: -16),
            bubbleStack.bottomAnchor.constraint(equalTo: bDoc.bottomAnchor, constant: -8),
            send.trailingAnchor.constraint(equalTo: right.trailingAnchor, constant: -18),
            send.bottomAnchor.constraint(equalTo: right.bottomAnchor, constant: -34),
            send.widthAnchor.constraint(equalToConstant: 90),
            msgField.leadingAnchor.constraint(equalTo: right.leadingAnchor, constant: 18),
            msgField.trailingAnchor.constraint(equalTo: send.leadingAnchor, constant: -8),
            msgField.centerYAnchor.constraint(equalTo: send.centerYAnchor),
            statusLbl.leadingAnchor.constraint(equalTo: right.leadingAnchor, constant: 18),
            statusLbl.topAnchor.constraint(equalTo: send.bottomAnchor, constant: 6),
        ])

        let divider = NSView(); divider.wantsLayer = true; divider.layer?.backgroundColor = C_LINE.cgColor
        divider.translatesAutoresizingMaskIntoConstraints = false
        [left, divider, right].forEach { addSubview($0) }
        NSLayoutConstraint.activate([
            left.topAnchor.constraint(equalTo: topAnchor), left.bottomAnchor.constraint(equalTo: bottomAnchor),
            left.leadingAnchor.constraint(equalTo: leadingAnchor), left.widthAnchor.constraint(equalToConstant: 250),
            divider.leadingAnchor.constraint(equalTo: left.trailingAnchor), divider.widthAnchor.constraint(equalToConstant: 1),
            divider.topAnchor.constraint(equalTo: topAnchor), divider.bottomAnchor.constraint(equalTo: bottomAnchor),
            right.leadingAnchor.constraint(equalTo: divider.trailingAnchor), right.trailingAnchor.constraint(equalTo: trailingAnchor),
            right.topAnchor.constraint(equalTo: topAnchor), right.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    private func hhmm(_ date: String) -> String {
        // "2026-11-30 10:24:00" -> "10:24"
        let parts = date.split(separator: " ")
        if parts.count == 2 { return String(parts[1].prefix(5)) }
        return date
    }

    func reload() {
        statusLbl.stringValue = "Carregando…"
        Modem.smsListAll(box: 1) { [weak self] inbox in
            Modem.smsListAll(box: 2) { sent in
                guard let self = self else { return }
                var byPhone: [String: [SMSMessage]] = [:]   // chave normalizada -> msgs
                var disp: [String: String] = [:]            // chave -> número a exibir (prefere a forma mais completa)
                for m in inbox + sent {
                    let raw = m.phone.isEmpty ? "(sem número)" : m.phone
                    let k = Contacts.key(raw)
                    byPhone[k, default: []].append(m)
                    if disp[k] == nil || raw.count > disp[k]!.count { disp[k] = raw }   // ex.: "+5562..." vence "5562..."
                }
                self.convos = byPhone.map { (phone: disp[$0.key] ?? $0.key, msgs: $0.value.sorted { $0.date < $1.date }) }
                    .sorted { ($0.msgs.last?.date ?? "") > ($1.msgs.last?.date ?? "") }
                // mantém conversas novas (criadas em "Nova") que ainda não têm mensagem no servidor
                for p in self.pending where !self.convos.contains(where: { $0.phone == p }) {
                    self.convos.insert((phone: p, msgs: []), at: 0)
                }
                self.rebuildConvos()
                self.statusLbl.stringValue = self.convos.isEmpty ? "Nenhuma conversa." : "\(self.convos.count) conversa(s)"
                // restaura a seleção pelo NÚMERO (não pelo índice), senão fica selecionada a conversa que o usuário abriu
                if let sp = self.selectedPhone, let idx = self.convos.firstIndex(where: { $0.phone == sp }) {
                    self.selectConvo(idx)
                } else if self.selectedPhone == nil, !self.convos.isEmpty {
                    self.selectConvo(0)
                } else {
                    self.showThread()
                }
            }
        }
    }

    private func rebuildConvos() {
        convoStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (i, c) in convos.enumerated() {
            let r = ClickableView(); r.translatesAutoresizingMaskIntoConstraints = false
            r.wantsLayer = true
            r.layer?.backgroundColor = (i == selected ? C_PANEL2 : NSColor.clear).cgColor
            let unread = c.msgs.contains { $0.unread }
            let name = mkLabel(Contacts.display(c.phone), 13, C_TXT, unread ? .bold : .semibold)
            name.lineBreakMode = .byTruncatingTail; name.maximumNumberOfLines = 1
            let last = c.msgs.last
            let prev = mkLabel((last?.content ?? "").replacingOccurrences(of: "\n", with: " "), 11.5, C_DIM, .regular)
            prev.lineBreakMode = .byTruncatingTail; prev.maximumNumberOfLines = 1
            let t = mkLabel(last.map { hhmm($0.date) } ?? "", 10.5, C_DIM, .regular)
            [name, prev, t].forEach { r.addSubview($0) }
            convoStack.addArrangedSubview(r)
            NSLayoutConstraint.activate([
                r.widthAnchor.constraint(equalTo: convoStack.widthAnchor),
                r.heightAnchor.constraint(equalToConstant: 48),
                name.topAnchor.constraint(equalTo: r.topAnchor, constant: 7),
                name.leadingAnchor.constraint(equalTo: r.leadingAnchor, constant: 14),
                t.topAnchor.constraint(equalTo: r.topAnchor, constant: 8),
                t.trailingAnchor.constraint(equalTo: r.trailingAnchor, constant: -12),
                name.trailingAnchor.constraint(lessThanOrEqualTo: t.leadingAnchor, constant: -6),
                prev.leadingAnchor.constraint(equalTo: r.leadingAnchor, constant: 14),
                prev.trailingAnchor.constraint(equalTo: r.trailingAnchor, constant: -12),
                prev.topAnchor.constraint(equalTo: name.bottomAnchor, constant: 2),
            ])
            r.onClick = { [weak self] in self?.selectConvo(i) }
        }
    }

    private func selectConvo(_ i: Int) {
        guard i >= 0, i < convos.count else { selected = -1; selectedPhone = nil; editBtn.isHidden = true; showThread(); return }
        selected = i; selectedPhone = convos[i].phone
        rebuildConvos()   // atualiza o highlight
        headerName.stringValue = Contacts.display(convos[i].phone)
        headerName.toolTip = convos[i].phone     // número sempre acessível
        editBtn.isHidden = false
        showThread()
    }

    private func showThread() {
        bubbleStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard selected >= 0, selected < convos.count else { emptyLbl.isHidden = false; return }
        emptyLbl.isHidden = true
        for m in convos[selected].msgs {
            let sent = (m.box == 2)
            let b = makeBubble(m.content, time: hhmm(m.date), sent: sent)
            bubbleStack.addArrangedSubview(b)
            // largura só pode referenciar o bubbleStack DEPOIS de estar no stack (senão crash: sem ancestral comum)
            b.widthAnchor.constraint(equalTo: bubbleStack.widthAnchor).isActive = true
            if m.unread { Modem.smsSetRead(index: m.index) { _ in } }
        }
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let doc = self.bubbleScroll.documentView else { return }
            self.bubbleScroll.contentView.scroll(to: NSPoint(x: 0, y: max(0, doc.frame.height - self.bubbleScroll.contentView.bounds.height)))
        }
    }

    private func makeBubble(_ text: String, time: String, sent: Bool) -> NSView {
        let rowV = NSView(); rowV.translatesAutoresizingMaskIntoConstraints = false
        let bg = NSView(); bg.wantsLayer = true
        bg.layer?.backgroundColor = (sent ? NSColor(srgbRed: 0.09, green: 0.34, blue: 0.26, alpha: 1) : C_PANEL2).cgColor
        bg.layer?.cornerRadius = 12; bg.translatesAutoresizingMaskIntoConstraints = false
        let txt = mkLabel(text, 13, C_TXT, .regular); txt.lineBreakMode = .byWordWrapping; txt.maximumNumberOfLines = 0
        txt.preferredMaxLayoutWidth = 360
        let t = mkLabel(time, 9.5, C_DIM, .regular)
        [txt, t].forEach { bg.addSubview($0) }
        rowV.addSubview(bg)
        NSLayoutConstraint.activate([
            txt.topAnchor.constraint(equalTo: bg.topAnchor, constant: 7),
            txt.leadingAnchor.constraint(equalTo: bg.leadingAnchor, constant: 11),
            txt.trailingAnchor.constraint(equalTo: bg.trailingAnchor, constant: -11),
            t.topAnchor.constraint(equalTo: txt.bottomAnchor, constant: 2),
            t.trailingAnchor.constraint(equalTo: bg.trailingAnchor, constant: -11),
            t.bottomAnchor.constraint(equalTo: bg.bottomAnchor, constant: -6),
            bg.topAnchor.constraint(equalTo: rowV.topAnchor),
            bg.bottomAnchor.constraint(equalTo: rowV.bottomAnchor),
            bg.widthAnchor.constraint(lessThanOrEqualTo: rowV.widthAnchor, multiplier: 0.75),
        ])
        if sent { bg.trailingAnchor.constraint(equalTo: rowV.trailingAnchor).isActive = true }
        else    { bg.leadingAnchor.constraint(equalTo: rowV.leadingAnchor).isActive = true }
        return rowV
    }

    @objc private func newConvo() {
        let a = NSAlert(); a.messageText = "Nova conversa"; a.informativeText = "Número de destino:"
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24)); a.accessoryView = f
        a.addButton(withTitle: "OK"); a.addButton(withTitle: "Cancelar")
        if a.runModal() == .alertFirstButtonReturn {
            let phone = f.stringValue.trimmingCharacters(in: .whitespaces)
            if !phone.isEmpty {
                pending.insert(phone)
                if let idx = convos.firstIndex(where: { $0.phone == phone }) { selectConvo(idx) }
                else { convos.insert((phone: phone, msgs: []), at: 0); selectConvo(0) }
            }
        }
    }

    @objc private func doReload() { reload() }

    // Renomear / salvar contato para o número da conversa selecionada.
    @objc private func renameContact() {
        guard selected >= 0, selected < convos.count else { return }
        let phone = convos[selected].phone
        let a = NSAlert()
        a.messageText = "Nome do contato"
        a.informativeText = "Número: \(phone)\nDeixe em branco para voltar a mostrar o número."
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        f.stringValue = Contacts.name(phone) ?? ""
        a.accessoryView = f
        a.addButton(withTitle: "Salvar"); a.addButton(withTitle: "Cancelar")
        a.window.initialFirstResponder = f
        if a.runModal() == .alertFirstButtonReturn {
            Contacts.set(phone, f.stringValue)
            headerName.stringValue = Contacts.display(phone)
            rebuildConvos()
        }
    }

    // Fallback: abre a WebUI de SMS do modem no navegador.
    @objc private func openWebSMS() {
        for u in ["http://192.168.1.1/html/smsinbox.html", "http://192.168.1.1/html/index.html", "http://192.168.1.1"] {
            if let url = URL(string: u) { NSWorkspace.shared.open(url); break }
        }
    }

    @objc private func sendMsg() {
        let to = selectedPhone ?? (selected >= 0 && selected < convos.count ? convos[selected].phone : "")
        guard !to.isEmpty else { statusLbl.stringValue = "Selecione ou crie uma conversa (botão Nova)."; return }
        let body = msgField.stringValue
        guard !body.isEmpty else { return }
        statusLbl.stringValue = "Enviando…"
        Modem.smsSend(to: to, content: body) { [weak self] ok in
            self?.statusLbl.stringValue = ok ? "Enviada ✅" : "Falha ao enviar ❌"
            if ok { self?.msgField.stringValue = ""; self?.reload() }
        }
    }
}

// Janela própria opcional (hospeda a mesma SMSView).
final class SMSWindowController: NSWindowController {
    convenience init() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 600),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable],
                         backing: .buffered, defer: false)
        w.title = "Mensagens (SMS)"; w.backgroundColor = C_BG
        w.minSize = NSSize(width: 640, height: 460); w.appearance = NSAppearance(named: .darkAqua)
        self.init(window: w); w.center()
        w.contentView = SMSView(frame: .zero)
    }
}
