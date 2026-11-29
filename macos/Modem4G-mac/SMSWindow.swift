import Cocoa

// View de SMS embutível (usada na aba "Mensagens" do menu lateral e numa janela própria).
final class SMSView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    private var box = 1                  // 1 = recebidas, 2 = enviadas
    private var msgs: [SMSMessage] = []
    private let table = NSTableView()
    private var detail: NSTextView!
    private let toField = NSTextField()
    private let msgField = NSTextField()
    private let seg = NSSegmentedControl(labels: ["Recebidas", "Enviadas"], trackingMode: .selectOne, target: nil, action: nil)
    private let statusLbl = mkLabel("", 11.5, C_DIM, .regular)

    override init(frame: NSRect) { super.init(frame: frame); build(); reload() }
    required init?(coder: NSCoder) { fatalError() }

    private func build() {
        wantsLayer = true; layer?.backgroundColor = C_BG.cgColor
        translatesAutoresizingMaskIntoConstraints = false

        seg.selectedSegment = 0; seg.target = self; seg.action = #selector(switchBox)
        seg.translatesAutoresizingMaskIntoConstraints = false
        let refresh = NSButton(title: "Atualizar", target: self, action: #selector(reloadBtn))
        let del = NSButton(title: "Apagar", target: self, action: #selector(deleteSel))
        let read = NSButton(title: "Marcar lida", target: self, action: #selector(markReadSel))
        for b in [refresh, del, read] { b.bezelStyle = .rounded; b.translatesAutoresizingMaskIntoConstraints = false }
        let spacer = NSView(); spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let header = NSStackView(views: [seg, spacer, read, del, refresh])
        header.orientation = .horizontal; header.spacing = 8
        header.translatesAutoresizingMaskIntoConstraints = false

        table.dataSource = self; table.delegate = self
        table.backgroundColor = C_PANEL; table.usesAlternatingRowBackgroundColors = false
        table.rowHeight = 22; table.gridStyleMask = []
        addCol("u", "", 20); addCol("phone", "Número", 140); addCol("content", "Mensagem", 330); addCol("date", "Data", 130)
        let scroll = NSScrollView(); scroll.documentView = table; scroll.hasVerticalScroller = true
        scroll.drawsBackground = true; scroll.backgroundColor = C_PANEL
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.wantsLayer = true; scroll.layer?.cornerRadius = 10; scroll.layer?.borderWidth = 1; scroll.layer?.borderColor = C_LINE.cgColor

        let dscroll = NSTextView.scrollableTextView()
        detail = dscroll.documentView as? NSTextView
        detail.isEditable = false; detail.drawsBackground = true; detail.backgroundColor = C_PANEL
        detail.textColor = C_TXT; detail.font = .systemFont(ofSize: 13)
        detail.textContainerInset = NSSize(width: 10, height: 8)
        dscroll.translatesAutoresizingMaskIntoConstraints = false
        dscroll.wantsLayer = true; dscroll.layer?.cornerRadius = 10; dscroll.layer?.borderWidth = 1; dscroll.layer?.borderColor = C_LINE.cgColor

        toField.placeholderString = "Para: número (vários separados por vírgula)"
        msgField.placeholderString = "Mensagem…"
        for f in [toField, msgField] { f.translatesAutoresizingMaskIntoConstraints = false; f.font = .systemFont(ofSize: 12.5) }
        let send = NSButton(title: "Enviar", target: self, action: #selector(sendMsg))
        send.bezelStyle = .rounded; send.keyEquivalent = "\r"; send.translatesAutoresizingMaskIntoConstraints = false
        statusLbl.translatesAutoresizingMaskIntoConstraints = false

        for v in [header, scroll, dscroll, toField, msgField, send, statusLbl] { addSubview(v) }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            header.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            header.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),

            scroll.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 10),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 220),

            dscroll.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 10),
            dscroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            dscroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            dscroll.heightAnchor.constraint(equalToConstant: 92),

            toField.topAnchor.constraint(equalTo: dscroll.bottomAnchor, constant: 10),
            toField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            toField.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),

            send.topAnchor.constraint(equalTo: toField.bottomAnchor, constant: 8),
            send.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            send.widthAnchor.constraint(equalToConstant: 92),
            msgField.centerYAnchor.constraint(equalTo: send.centerYAnchor),
            msgField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            msgField.trailingAnchor.constraint(equalTo: send.leadingAnchor, constant: -8),

            statusLbl.topAnchor.constraint(equalTo: send.bottomAnchor, constant: 8),
            statusLbl.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            statusLbl.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -12),
        ])
    }

    private func addCol(_ id: String, _ title: String, _ w: CGFloat) {
        let c = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
        c.title = title; c.width = w; c.minWidth = 16
        table.addTableColumn(c)
    }

    @objc private func switchBox() { box = seg.selectedSegment == 0 ? 1 : 2; reload() }
    @objc private func reloadBtn() { reload() }

    func reload() {
        statusLbl.stringValue = "Carregando…"
        Modem.smsList(box: box, count: 50) { [weak self] list in
            guard let self = self else { return }
            self.msgs = list; self.table.reloadData(); self.detail.string = ""
            self.statusLbl.stringValue = list.isEmpty ? "Nenhuma mensagem." : "\(list.count) mensagem(ns)."
        }
    }

    private var selIndex: Int? { (0..<msgs.count).contains(table.selectedRow) ? table.selectedRow : nil }

    func tableViewSelectionDidChange(_ n: Notification) {
        guard let i = selIndex else { detail.string = ""; return }
        let m = msgs[i]
        detail.string = "\(box == 1 ? "De" : "Para"): \(m.phone)\nData: \(m.date)\n\n\(m.content)"
        if m.unread { Modem.smsSetRead(index: m.index) { _ in } }
    }

    @objc private func deleteSel() {
        guard let i = selIndex else { statusLbl.stringValue = "Selecione uma mensagem."; return }
        Modem.smsDelete(index: msgs[i].index) { [weak self] ok in
            self?.statusLbl.stringValue = ok ? "Apagada." : "Falha ao apagar."
            if ok { self?.reload() }
        }
    }
    @objc private func markReadSel() {
        guard let i = selIndex else { return }
        Modem.smsSetRead(index: msgs[i].index) { [weak self] _ in self?.reload() }
    }
    @objc private func sendMsg() {
        let to = toField.stringValue.trimmingCharacters(in: .whitespaces)
        let body = msgField.stringValue
        guard !to.isEmpty, !body.isEmpty else { statusLbl.stringValue = "Preencha número e mensagem."; return }
        statusLbl.stringValue = "Enviando…"
        Modem.smsSend(to: to, content: body) { [weak self] ok in
            self?.statusLbl.stringValue = ok ? "Enviada ✅" : "Falha ao enviar ❌"
            if ok { self?.msgField.stringValue = ""; if self?.box == 2 { self?.reload() } }
        }
    }

    // ===== Table data =====
    func numberOfRows(in tableView: NSTableView) -> Int { msgs.count }
    func tableView(_ t: NSTableView, objectValueFor col: NSTableColumn?, row: Int) -> Any? {
        let m = msgs[row]
        switch col?.identifier.rawValue {
        case "u": return m.unread ? "●" : ""
        case "phone": return m.phone
        case "content": return m.content.replacingOccurrences(of: "\n", with: " ")
        case "date": return m.date
        default: return nil
        }
    }
    func tableView(_ t: NSTableView, willDisplayCell cell: Any, for col: NSTableColumn?, row: Int) {
        guard let c = cell as? NSTextFieldCell, row < msgs.count else { return }
        if col?.identifier.rawValue == "u" { c.textColor = C_ACC }
        else { c.textColor = msgs[row].unread ? C_TXT : C_DIM }
        c.font = .systemFont(ofSize: 12, weight: msgs[row].unread ? .semibold : .regular)
    }
}

// Janela própria opcional (hospeda a mesma SMSView).
final class SMSWindowController: NSWindowController {
    convenience init() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 740, height: 580),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable],
                         backing: .buffered, defer: false)
        w.title = "Mensagens (SMS)"; w.backgroundColor = C_BG
        w.minSize = NSSize(width: 560, height: 440); w.appearance = NSAppearance(named: .darkAqua)
        self.init(window: w); w.center()
        w.contentView = SMSView(frame: .zero)
    }
}
