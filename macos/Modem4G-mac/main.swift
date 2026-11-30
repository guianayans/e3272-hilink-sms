import Cocoa
import ApplicationServices
import IOKit

// ===== Config =====
let BASE = "http://192.168.1.1"

// O modem (Huawei, idVendor 0x12D1) ainda está no USB? (usado p/ fechar o app ao desplugar)
func modemStillPresent() -> Bool {
    let p = Process(); p.launchPath = "/bin/sh"
    p.arguments = ["-c", "ioreg -p IOUSB -l -w 0 2>/dev/null | grep -q '\"idVendor\" = 4817'"]
    do { try p.run(); p.waitUntilExit(); return p.terminationStatus == 0 } catch { return true }
}

// ===== Helpers =====
func xmlVal(_ s: String, _ tag: String) -> String? {
    guard let a = s.range(of: "<\(tag)>"),
          let b = s.range(of: "</\(tag)>", range: a.upperBound..<s.endIndex) else { return nil }
    return String(s[a.upperBound..<b.lowerBound])
}
func fmtBytes(_ n: Double) -> String {
    let u = ["B","KB","MB","GB","TB"]; var v = n; var i = 0
    while v >= 1024 && i < u.count-1 { v /= 1024; i += 1 }
    return String(format: (v >= 100 || i == 0) ? "%.0f %@" : "%.1f %@", v, u[i])
}
func fmtDur(_ sec: Double) -> String {
    let s = Int(sec); let h = s/3600; let m = (s%3600)/60; let ss = s%60
    if h > 0 { return String(format:"%dh %02dm", h, m) }
    if m > 0 { return String(format:"%dm %02ds", m, ss) }
    return "\(ss)s"
}

// ===== Palette =====
let C_BG     = NSColor(srgbRed:0.035, green:0.040, blue:0.050, alpha:1)
let C_PANEL  = NSColor(srgbRed:0.075, green:0.080, blue:0.095, alpha:1)
let C_PANEL2 = NSColor(srgbRed:0.11,  green:0.12,  blue:0.14,  alpha:1)
let C_LINE   = NSColor(white:1, alpha:0.08)
let C_TXT    = NSColor(srgbRed:0.93,  green:0.94,  blue:0.96,  alpha:1)
let C_DIM    = NSColor(srgbRed:0.52,  green:0.55,  blue:0.61,  alpha:1)
let C_ACC    = NSColor(srgbRed:0.0,   green:0.85,  blue:0.58,  alpha:1)
let C_GREEN  = NSColor(srgbRed:0.11,  green:0.86,  blue:0.46,  alpha:1)
let C_YEL    = NSColor(srgbRed:0.98,  green:0.78,  blue:0.22,  alpha:1)
let C_RED    = NSColor(srgbRed:0.95,  green:0.37,  blue:0.37,  alpha:1)

func mkLabel(_ t: String, _ size: CGFloat, _ color: NSColor, _ weight: NSFont.Weight = .regular) -> NSTextField {
    let l = NSTextField(labelWithString: t)
    l.font = .systemFont(ofSize: size, weight: weight)
    l.textColor = color
    l.translatesAutoresizingMaskIntoConstraints = false
    return l
}

final class FlippedView: NSView { override var isFlipped: Bool { true } }

// ===== Signal bars =====
final class SignalBars: NSView {
    var level: Int = 0 { didSet { needsDisplay = true } }
    var tint: NSColor = C_GREEN { didSet { needsDisplay = true } }
    override func draw(_ dirty: NSRect) {
        let n = 5; let gap: CGFloat = 3
        let bw = (bounds.width - gap*CGFloat(n-1)) / CGFloat(n)
        for i in 0..<n {
            let h = bounds.height * (0.30 + 0.70*CGFloat(i)/CGFloat(n-1))
            let rect = NSRect(x: CGFloat(i)*(bw+gap), y: 0, width: bw, height: h)
            let path = NSBezierPath(roundedRect: rect, xRadius: 1.5, yRadius: 1.5)
            (i < level ? tint : C_DIM.withAlphaComponent(0.22)).setFill()
            path.fill()
        }
    }
}

final class Dot: NSView {
    var color: NSColor = C_DIM { didSet { needsDisplay = true } }
    override func draw(_ dirty: NSRect) {
        let d = min(bounds.width, bounds.height) - 6
        let rect = NSRect(x:(bounds.width-d)/2, y:(bounds.height-d)/2, width:d, height:d)
        color.withAlphaComponent(0.28).setFill()
        NSBezierPath(ovalIn: rect.insetBy(dx:-4, dy:-4)).fill()
        color.setFill(); NSBezierPath(ovalIn: rect).fill()
    }
}

final class LogoMark: NSView {
    override func draw(_ dirty: NSRect) {
        let r = bounds
        let tile = NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8)
        C_PANEL2.setFill(); tile.fill(); C_LINE.setStroke(); tile.lineWidth = 1; tile.stroke()
        let cx = r.minX + r.width*0.33, cy = r.minY + r.height*0.33
        for (i, rad) in [r.width*0.17, r.width*0.29, r.width*0.41].enumerated() {
            let arc = NSBezierPath()
            arc.appendArc(withCenter: NSPoint(x: cx, y: cy), radius: rad, startAngle: 15, endAngle: 75)
            arc.lineWidth = 2.2
            C_ACC.withAlphaComponent(0.5 + 0.17*Double(i)).setStroke(); arc.stroke()
        }
        C_ACC.setFill(); NSBezierPath(ovalIn: NSRect(x: cx-2.3, y: cy-2.3, width: 4.6, height: 4.6)).fill()
    }
}

final class Pill: NSView {
    private let label = NSTextField(labelWithString: "")
    var onClick: (() -> Void)?
    var fill: NSColor = C_PANEL2 { didSet { needsDisplay = true } }
    var title: String = "" { didSet { label.stringValue = title } }
    var titleColor: NSColor = C_TXT { didSet { label.textColor = titleColor } }
    init(_ t: String, fill: NSColor = C_PANEL2, color: NSColor = C_TXT) {
        super.init(frame: .zero); self.fill = fill
        translatesAutoresizingMaskIntoConstraints = false
        label.font = .systemFont(ofSize: 12.5, weight: .semibold)
        label.textColor = color; label.stringValue = t; label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            heightAnchor.constraint(equalToConstant: 30)
        ])
        self.title = t; self.titleColor = color
    }
    required init?(coder: NSCoder) { fatalError() }
    // Usa um SF Symbol (ex: "sdcard") tingido na cor do texto + um rótulo.
    func setSymbol(_ name: String, _ text: String) {
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { label.stringValue = text; return }
        let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        let sym = base.withSymbolConfiguration(cfg) ?? base
        let col = titleColor
        let img = NSImage(size: sym.size, flipped: false) { r in
            sym.draw(in: r); col.set(); r.fill(using: .sourceAtop); return true
        }
        img.isTemplate = false
        let font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        let att = NSTextAttachment(); att.image = img
        // centraliza o símbolo verticalmente com a altura do texto (senão fica abaixo da baseline)
        att.bounds = NSRect(x: 0, y: (font.capHeight - img.size.height) / 2, width: img.size.width, height: img.size.height)
        let s = NSMutableAttributedString(attachment: att)
        s.append(NSAttributedString(string: "  " + text, attributes: [.foregroundColor: col, .font: font]))
        label.attributedStringValue = s
    }
    override func draw(_ dirty: NSRect) {
        let p = NSBezierPath(roundedRect: bounds, xRadius: bounds.height/2, yRadius: bounds.height/2)
        fill.setFill(); p.fill(); C_LINE.setStroke(); p.lineWidth = 1; p.stroke()
    }
    override func mouseDown(with e: NSEvent) { alphaValue = 0.7 }
    override func mouseUp(with e: NSEvent) { alphaValue = 1; if bounds.contains(convert(e.locationInWindow, from: nil)) { onClick?() } }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

// ===== Dashboard building blocks =====
final class Row: NSView {
    let v = mkLabel("—", 12.5, C_TXT, .semibold)
    init(_ key: String, valueColor: NSColor = C_TXT) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let k = mkLabel(key, 12.5, C_DIM, .regular)
        v.alignment = .right; v.textColor = valueColor; v.lineBreakMode = .byTruncatingTail
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addSubview(k); addSubview(v)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 19),
            k.leadingAnchor.constraint(equalTo: leadingAnchor),
            k.centerYAnchor.constraint(equalTo: centerYAnchor),
            v.trailingAnchor.constraint(equalTo: trailingAnchor),
            v.centerYAnchor.constraint(equalTo: centerYAnchor),
            v.leadingAnchor.constraint(greaterThanOrEqualTo: k.trailingAnchor, constant: 10),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
    @discardableResult func set(_ s: String?) -> Row { v.stringValue = (s?.isEmpty ?? true) ? "—" : s!; return self }
    func color(_ c: NSColor) { v.textColor = c }
}

final class Card: NSView {
    let body = NSStackView()
    init(_ title: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = C_PANEL.cgColor
        layer?.cornerRadius = 14; layer?.borderWidth = 1; layer?.borderColor = C_LINE.cgColor
        translatesAutoresizingMaskIntoConstraints = false
        let t = mkLabel(title.uppercased(), 11, C_DIM, .bold)
        body.orientation = .vertical; body.alignment = .leading; body.spacing = 9
        body.translatesAutoresizingMaskIntoConstraints = false
        addSubview(t); addSubview(body)
        NSLayoutConstraint.activate([
            t.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            t.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            body.topAnchor.constraint(equalTo: t.bottomAnchor, constant: 13),
            body.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            body.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            body.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
    func add(_ v: NSView) {
        body.addArrangedSubview(v)
        v.leadingAnchor.constraint(equalTo: body.leadingAnchor).isActive = true
        v.trailingAnchor.constraint(equalTo: body.trailingAnchor).isActive = true
    }
}

// ===== App =====
final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    let dot = Dot()
    let statusLabel = mkLabel("Conectando…", 13, C_TXT, .semibold)
    let bars = SignalBars()
    let netLabel = mkLabel("—", 12.5, C_DIM, .semibold)
    let dataLabel = mkLabel("↓ —   ↑ —", 12, C_DIM, .medium)
    var connectPill: Pill!
    var sdPill: Pill!
    var timer: Timer?
    var dataOn = false
    var infoLoaded = false
    var lastSwitchTry = Date.distantPast
    var helperCooldown = Date.distantPast
    var pollFails = 0
    var everSawModem = false

    // Se o modem estiver em modo CD (1f01), roda o switcher setuid-root (contexto gráfico do app = funciona).
    // Na 1ª vez, se o ajudante não estiver instalado, pede autorização e se instala sozinho (sem Terminal).
    func ensureModemSwitched() {
        guard Date().timeIntervalSince(lastSwitchTry) > 4 else { return }
        lastSwitchTry = Date()
        DispatchQueue.global().async { [weak self] in
            guard let self = self else { return }
            let check = Process()
            check.launchPath = "/bin/sh"
            check.arguments = ["-c", "ioreg -rc IOUSBHostDevice -w 0 2>/dev/null | grep -A20 'HUAWEI Mobile' | grep -q '\"idProduct\" = 7937'"]
            do { try check.run() } catch { return }
            check.waitUntilExit()
            guard check.terminationStatus == 0 else { return }   // não está em 1f01
            // Garante o ajudante setuid-root; na 1ª vez instala com 1 prompt nativo do macOS.
            if !self.helperInstalledOK() {
                guard Date() > self.helperCooldown else { return }
                DispatchQueue.main.async { self.bigSub.stringValue = "Instalando (autorize)…" }
                if !self.installHelper() {
                    self.helperCooldown = Date().addingTimeInterval(60)   // cancelou/falhou: espera p/ não insistir
                    DispatchQueue.main.async { self.bigSub.stringValue = "Precisa autorizar p/ ativar o modem" }
                    return
                }
            }
            DispatchQueue.main.async { self.bigSub.stringValue = "Ativando o modem…"; self.startDialogDismiss() }
            let sw = Process()
            sw.launchPath = "/usr/local/bin/modem4g-hlswitch"
            do { try sw.run(); sw.waitUntilExit() } catch { }
        }
    }

    // O ajudante já está instalado como setuid-root?
    func helperInstalledOK() -> Bool {
        let p = "/usr/local/bin/modem4g-hlswitch"
        let fm = FileManager.default
        guard fm.fileExists(atPath: p),
              let attrs = try? fm.attributesOfItem(atPath: p),
              let perms = (attrs[.posixPermissions] as? NSNumber)?.uint16Value,
              let owner = (attrs[.ownerAccountID] as? NSNumber)?.intValue
        else { return false }
        return owner == 0 && (perms & 0o4000) != 0   // dono root + bit setuid
    }

    // Instala o ajudante embutido no app em /usr/local/bin como setuid-root (1 prompt do macOS).
    func installHelper() -> Bool {
        guard let src = Bundle.main.path(forResource: "modem4g-hlswitch", ofType: nil) else { return false }
        let sh = "mkdir -p /usr/local/bin && cp '\(src)' /usr/local/bin/modem4g-hlswitch && chown root:wheel /usr/local/bin/modem4g-hlswitch; codesign --force -s - --options runtime /usr/local/bin/modem4g-hlswitch; chmod 4755 /usr/local/bin/modem4g-hlswitch"
        let esc = sh.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let p = Process()
        p.launchPath = "/usr/bin/osascript"
        p.arguments = ["-e", "do shell script \"\(esc)\" with administrator privileges with prompt \"O Modem4G precisa instalar um componente para ativar o modem.\""]
        do { try p.run(); p.waitUntilExit(); return p.terminationStatus == 0 } catch { return false }
    }

    // ===== Primeira execução: configura tudo com 1 autorização =====
    func setupComplete() -> Bool {
        let inApps = Bundle.main.bundlePath.hasPrefix("/Applications/")
        let agent = (NSHomeDirectory() as NSString).appendingPathComponent("Library/LaunchAgents/io.github.guianayans.modem4g.open.plist")
        return inApps && helperInstalledOK() && FileManager.default.fileExists(atPath: agent)
    }

    func offerFirstRunSetup() {
        guard !setupComplete() else { return }
        let a = NSAlert()
        a.messageText = "Configurar o Modem4G?"
        a.informativeText = "Vou instalar o app em Aplicativos, ligar a abertura automática ao conectar o modem, e instalar um componente para ativar o modem. Pede sua senha uma única vez."
        a.addButton(withTitle: "Instalar")
        a.addButton(withTitle: "Agora não")
        guard a.runModal() == .alertFirstButtonReturn else { return }
        DispatchQueue.global().async { [weak self] in self?.doFullInstall() }
    }

    func doFullInstall() {
        guard let helperSrc = Bundle.main.path(forResource: "modem4g-hlswitch", ofType: nil) else { return }
        let appSrc = Bundle.main.bundlePath
        let user = NSUserName()
        var sh = "mkdir -p /usr/local/bin && cp '\(helperSrc)' /usr/local/bin/modem4g-hlswitch && chown root:wheel /usr/local/bin/modem4g-hlswitch; codesign --force -s - --options runtime /usr/local/bin/modem4g-hlswitch; chmod 4755 /usr/local/bin/modem4g-hlswitch"
        if !appSrc.hasPrefix("/Applications/") {
            sh += " && rm -rf /Applications/Modem4G.app && cp -R '\(appSrc)' /Applications/Modem4G.app && chown -R \(user) /Applications/Modem4G.app"
        }
        let esc = sh.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let p = Process(); p.launchPath = "/usr/bin/osascript"
        p.arguments = ["-e", "do shell script \"\(esc)\" with administrator privileges with prompt \"Configurar o Modem4G\""]
        do { try p.run(); p.waitUntilExit() } catch { return }
        guard p.terminationStatus == 0 else {
            DispatchQueue.main.async { self.bigSub.stringValue = "Configuração cancelada" }
            return
        }
        installOpenAgent()
        DispatchQueue.main.async {
            let d = NSAlert(); d.messageText = "Pronto! ✅"
            d.informativeText = "Agora é só conectar o modem (com o chip) — o app abre e ativa a internet sozinho."
            d.addButton(withTitle: "OK"); d.runModal()
        }
    }

    func installOpenAgent() {
        let dir = (NSHomeDirectory() as NSString).appendingPathComponent("Library/LaunchAgents")
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let plistPath = (dir as NSString).appendingPathComponent("io.github.guianayans.modem4g.open.plist")
        let plist = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
            + "<plist version=\"1.0\"><dict>\n"
            + "<key>Label</key><string>io.github.guianayans.modem4g.open</string>\n"
            + "<key>ProgramArguments</key><array><string>/bin/sh</string><string>-c</string><string>/usr/local/bin/modem4g-hlswitch; pgrep -x Modem4G || open -a /Applications/Modem4G.app</string></array>\n"
            + "<key>LaunchEvents</key><dict><key>com.apple.iokit.matching</key><dict>\n"
            // SÓ o modo CD (7937): ele some depois do switch, então o app abre 1x por conexão
            // e NÃO reabre quando você fecha com o modem em HiLink.
            + "<key>m4g-cd</key><dict><key>IOProviderClass</key><string>IOUSBHostDevice</string><key>idVendor</key><integer>4817</integer><key>idProduct</key><integer>7937</integer></dict>\n"
            + "</dict></dict>\n"
            + "<key>ThrottleInterval</key><integer>5</integer>\n"
            + "</dict></plist>\n"
        try? plist.write(toFile: plistPath, atomically: true, encoding: .utf8)
        let uid = getuid()
        for args in [["bootout", "gui/\(uid)/io.github.guianayans.modem4g.open"], ["bootstrap", "gui/\(uid)", plistPath]] {
            let pr = Process(); pr.launchPath = "/bin/launchctl"; pr.arguments = args
            try? pr.run(); pr.waitUntilExit()
        }
    }

    // ===== Auto-fecha o aviso "disk not readable" (Accessibility) =====
    var dismissTimer: Timer?
    func startDialogDismiss() {
        guard AXIsProcessTrusted() else { return }   // sem permissão de Acessibilidade, ignora
        dismissTimer?.invalidate()
        var count = 0
        dismissTimer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] t in
            self?.dismissDiskDialog()
            count += 1
            if count >= 22 { t.invalidate() }   // ~18s cobrindo a janela do switch + aviso teimoso
        }
    }
    func dismissDiskDialog() {
        for app in NSWorkspace.shared.runningApplications {
            let ax = AXUIElementCreateApplication(app.processIdentifier)
            var winsRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(ax, kAXWindowsAttribute as CFString, &winsRef) == .success,
                  let windows = winsRef as? [AXUIElement] else { continue }
            for w in windows {
                if let btn = axFindButton(w, titles: ["Ignore", "Ignorar"], depth: 0) {
                    AXUIElementPerformAction(btn, kAXPressAction as CFString)
                }
            }
        }
    }
    func axFindButton(_ el: AXUIElement, titles: [String], depth: Int) -> AXUIElement? {
        if depth > 6 { return nil }
        var roleRef: CFTypeRef?
        AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &roleRef)
        if (roleRef as? String) == (kAXButtonRole as String) {
            var titleRef: CFTypeRef?
            AXUIElementCopyAttributeValue(el, kAXTitleAttribute as CFString, &titleRef)
            if let t = titleRef as? String, titles.contains(t) { return el }
        }
        var childrenRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(el, kAXChildrenAttribute as CFString, &childrenRef) == .success,
           let children = childrenRef as? [AXUIElement] {
            for c in children {
                if let found = axFindButton(c, titles: titles, depth: depth + 1) { return found }
            }
        }
        return nil
    }

    // big status in card
    let bigStatus = mkLabel("—", 22, C_TXT, .bold)
    let bigSub = mkLabel("", 12.5, C_DIM, .medium)
    // rows
    var R: [String: Row] = [:]
    // ===== menu lateral =====
    var contentContainer: NSView!
    var sectionViews: [NSView] = []
    var sidebarButtons: [NSButton] = []
    var sidebarItems: [(title: String, symbol: String)] = []
    var smsView: SMSView!
    func row(_ k: String, _ key: String, into card: Card, color: NSColor = C_TXT) {
        let r = Row(key, valueColor: color); R[k] = r; card.add(r)
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.regular)
        buildMenu()
        let vis = NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1280,height:800)
        let w = min(1180, vis.width*0.80), h = min(820, vis.height*0.88)
        let rect = NSRect(x: vis.midX - w/2, y: vis.midY - h/2, width: w, height: h)
        window = NSWindow(contentRect: rect,
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.title = "Modem4G"
        window.titlebarAppearsTransparent = true; window.titleVisibility = .hidden
        window.backgroundColor = C_BG; window.minSize = NSSize(width: 820, height: 560)
        window.collectionBehavior = [.fullScreenPrimary]
        window.appearance = NSAppearance(named: .darkAqua)

        let root = NSView(frame: rect); root.wantsLayer = true
        root.layer?.backgroundColor = C_BG.cgColor
        window.contentView = root

        let strip = buildStatusStrip()
        let sidebar = buildSidebar()
        contentContainer = NSView(); contentContainer.translatesAutoresizingMaskIntoConstraints = false
        [strip, sidebar, contentContainer].forEach { root.addSubview($0) }

        smsView = SMSView(frame: .zero)
        sectionViews = [
            scrollPane([makeConexao()]),
            smsView,
            scrollPane([makeDados()]),
            scrollPane([makeSinal()]),
            buildAjustes(),
        ]
        for v in sectionViews {
            v.translatesAutoresizingMaskIntoConstraints = false
            contentContainer.addSubview(v)
            NSLayoutConstraint.activate([
                v.topAnchor.constraint(equalTo: contentContainer.topAnchor),
                v.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
                v.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
                v.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),
            ])
        }
        NSLayoutConstraint.activate([
            strip.topAnchor.constraint(equalTo: root.topAnchor),
            strip.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            strip.heightAnchor.constraint(equalToConstant: 64),
            sidebar.topAnchor.constraint(equalTo: strip.bottomAnchor),
            sidebar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            sidebar.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: 170),
            contentContainer.topAnchor.constraint(equalTo: strip.bottomAnchor),
            contentContainer.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        selectSection(0)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        let t = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(t, forMode: .common)   // continua pollando em 2º plano / durante resize e menus
        timer = t
        poll()

        // Primeira vez: oferece configurar tudo (app em Aplicativos + ajudante + auto-abrir) com 1 prompt
        if ProcessInfo.processInfo.environment["M4G_NOSETUP"] == nil { offerFirstRunSetup() }

        watchModemRemoval()   // fecha o app quando o modem é desplugado

        // Acessibilidade é OPCIONAL: só faz o aviso do CD sumir instantâneo (via "Ignorar").
        // Sem ela, o aviso some sozinho quando o modem troca pra HiLink. Pede no MÁX. 1 vez.
        if !AXIsProcessTrusted() && !UserDefaults.standard.bool(forKey: "m4g.axAsked") {
            UserDefaults.standard.set(true, forKey: "m4g.axAsked")
            let axOpts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(axOpts)
        }
    }

    func buildStatusStrip() -> NSView {
        let strip = NSView(); strip.wantsLayer = true
        strip.layer?.backgroundColor = C_PANEL.cgColor
        strip.translatesAutoresizingMaskIntoConstraints = false
        let line = NSView(); line.wantsLayer = true; line.layer?.backgroundColor = C_LINE.cgColor
        line.translatesAutoresizingMaskIntoConstraints = false; strip.addSubview(line)
        let logo = LogoMark(); logo.translatesAutoresizingMaskIntoConstraints = false
        let brand = mkLabel("Modem4G", 15, C_TXT, .bold)
        let model = mkLabel("Huawei E3272 · LTE", 11, C_DIM, .medium)
        let bs = NSStackView(views: [brand, model]); bs.orientation = .vertical; bs.alignment = .leading; bs.spacing = 1
        bs.translatesAutoresizingMaskIntoConstraints = false
        dot.translatesAutoresizingMaskIntoConstraints = false
        bars.translatesAutoresizingMaskIntoConstraints = false
        let sig = NSStackView(views: [bars, netLabel]); sig.orientation = .horizontal; sig.spacing = 8; sig.alignment = .centerY
        sig.translatesAutoresizingMaskIntoConstraints = false
        sdPill = Pill("Ejetar SD"); sdPill.setSymbol("eject.fill", "Ejetar SD"); sdPill.onClick = { [weak self] in self?.toggleSD() }
        let webPill = Pill("WebUI"); webPill.setSymbol("globe", "WebUI"); webPill.onClick = { [weak self] in self?.openWebUI() }
        let smsPill = Pill("✉  SMS"); smsPill.onClick = { [weak self] in self?.openSMS() }
        let reloadPill = Pill("⟳  Atualizar"); reloadPill.onClick = { [weak self] in self?.poll() }
        connectPill = Pill("Conectar", fill: C_ACC.withAlphaComponent(0.16), color: C_ACC)
        connectPill.onClick = { [weak self] in self?.toggleData() }
        [logo, bs, dot, statusLabel, sig, dataLabel, sdPill, webPill, smsPill, reloadPill, connectPill].forEach { strip.addSubview($0) }
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: strip.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: strip.trailingAnchor),
            line.bottomAnchor.constraint(equalTo: strip.bottomAnchor), line.heightAnchor.constraint(equalToConstant: 1),
            logo.leadingAnchor.constraint(equalTo: strip.leadingAnchor, constant: 82),
            logo.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            logo.widthAnchor.constraint(equalToConstant: 34), logo.heightAnchor.constraint(equalToConstant: 34),
            bs.leadingAnchor.constraint(equalTo: logo.trailingAnchor, constant: 11),
            bs.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            dot.leadingAnchor.constraint(equalTo: bs.trailingAnchor, constant: 26),
            dot.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            dot.widthAnchor.constraint(equalToConstant: 18), dot.heightAnchor.constraint(equalToConstant: 18),
            statusLabel.leadingAnchor.constraint(equalTo: dot.trailingAnchor, constant: 8),
            statusLabel.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            bars.widthAnchor.constraint(equalToConstant: 26), bars.heightAnchor.constraint(equalToConstant: 18),
            sig.leadingAnchor.constraint(equalTo: statusLabel.trailingAnchor, constant: 22),
            sig.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            dataLabel.leadingAnchor.constraint(equalTo: sig.trailingAnchor, constant: 22),
            dataLabel.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            connectPill.trailingAnchor.constraint(equalTo: strip.trailingAnchor, constant: -18),
            connectPill.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            connectPill.widthAnchor.constraint(greaterThanOrEqualToConstant: 112),
            reloadPill.trailingAnchor.constraint(equalTo: connectPill.leadingAnchor, constant: -10),
            reloadPill.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            smsPill.trailingAnchor.constraint(equalTo: reloadPill.leadingAnchor, constant: -10),
            smsPill.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            webPill.trailingAnchor.constraint(equalTo: smsPill.leadingAnchor, constant: -10),
            webPill.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            sdPill.trailingAnchor.constraint(equalTo: webPill.leadingAnchor, constant: -10),
            sdPill.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
        ])
        return strip
    }

    func makeConexao() -> Card {
        let c = Card("Conexão")
        let statStack = NSStackView(views: [bigStatus, bigSub]); statStack.orientation = .vertical; statStack.alignment = .leading; statStack.spacing = 2
        statStack.translatesAutoresizingMaskIntoConstraints = false
        c.add(statStack)
        row("ip", "IP (WAN)", into: c)
        row("uptime", "Tempo conectado", into: c)
        row("op", "Operadora", into: c, color: C_ACC)
        return c
    }
    func makeSinal() -> Card {
        let c = Card("Sinal")
        let b2 = SignalBars(); b2.translatesAutoresizingMaskIntoConstraints = false
        b2.heightAnchor.constraint(equalToConstant: 22).isActive = true
        b2.widthAnchor.constraint(equalToConstant: 34).isActive = true
        self.bars2 = b2
        let bwrap = NSView(); bwrap.translatesAutoresizingMaskIntoConstraints = false; bwrap.addSubview(b2)
        NSLayoutConstraint.activate([b2.leadingAnchor.constraint(equalTo: bwrap.leadingAnchor), b2.topAnchor.constraint(equalTo: bwrap.topAnchor), b2.bottomAnchor.constraint(equalTo: bwrap.bottomAnchor)])
        c.add(bwrap)
        row("type", "Tecnologia", into: c)
        row("strength", "Intensidade", into: c)
        row("level", "Nível", into: c)
        row("roam", "Roaming", into: c)
        return c
    }
    func makeDados() -> Card {
        let c = Card("Dados")
        row("rate", "Agora", into: c, color: C_ACC)
        row("sess", "Sessão", into: c)
        row("month", "Mês atual", into: c)
        row("total", "Total", into: c)
        let resetPill = Pill("↺  Resetar contador"); resetPill.onClick = { [weak self] in self?.resetData() }
        c.add(resetPill)
        return c
    }
    func makeDispositivo() -> Card {
        let c = Card("Dispositivo")
        row("model", "Modelo", into: c)
        row("sim", "Nº do SIM", into: c)
        row("imei", "IMEI", into: c)
        row("iccid", "ICCID", into: c)
        row("fw", "Firmware", into: c)
        return c
    }
    func scrollPane(_ cards: [NSView], width: CGFloat = 560) -> NSScrollView {
        let scroll = NSScrollView(); scroll.drawsBackground = false
        scroll.hasVerticalScroller = true; scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 20, left: 0, bottom: 20, right: 0)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        let doc = FlippedView(); doc.translatesAutoresizingMaskIntoConstraints = false
        let stack = NSStackView(views: cards); stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        cards.forEach { $0.widthAnchor.constraint(equalToConstant: width).isActive = true }
        doc.addSubview(stack); scroll.documentView = doc
        NSLayoutConstraint.activate([
            doc.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            stack.topAnchor.constraint(equalTo: doc.topAnchor),
            stack.leadingAnchor.constraint(equalTo: doc.leadingAnchor, constant: 22),
            stack.bottomAnchor.constraint(equalTo: doc.bottomAnchor),
        ])
        return scroll
    }
    var bars2: SignalBars!

    func buildMenu() {
        let main = NSMenu(); let appItem = NSMenuItem(); main.addItem(appItem)
        let m = NSMenu()
        m.addItem(withTitle: "Atualizar", action: #selector(refresh), keyEquivalent: "r")
        m.addItem(withTitle: "Mensagens (SMS)", action: #selector(openSMS), keyEquivalent: "m")
        m.addItem(withTitle: "Montar / Ejetar cartão SD", action: #selector(toggleSD), keyEquivalent: "d")
        m.addItem(withTitle: "Abrir interface web", action: #selector(openWebUI), keyEquivalent: "w")
        let fs = m.addItem(withTitle: "Tela cheia", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fs.keyEquivalentModifierMask = [.command, .control]
        m.addItem(.separator())
        m.addItem(withTitle: "Ocultar", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        m.addItem(withTitle: "Sair", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = m; NSApp.mainMenu = main
    }
    @objc func refresh() { poll() }

    // ===== Menu lateral =====
    func buildSidebar() -> NSView {
        sidebarItems = [("Painel","house.fill"), ("Mensagens","message.fill"), ("Dados","chart.bar.fill"), ("Rede","antenna.radiowaves.left.and.right"), ("Ajustes","gearshape.fill")]
        let bar = NSView(); bar.wantsLayer = true; bar.layer?.backgroundColor = C_PANEL.cgColor
        bar.translatesAutoresizingMaskIntoConstraints = false
        let line = NSView(); line.wantsLayer = true; line.layer?.backgroundColor = C_LINE.cgColor
        line.translatesAutoresizingMaskIntoConstraints = false; bar.addSubview(line)
        let stack = NSStackView(); stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        for (i, it) in sidebarItems.enumerated() {
            let b = NSButton(title: "", target: self, action: #selector(sidebarClick(_:)))
            b.tag = i; b.isBordered = false
            b.translatesAutoresizingMaskIntoConstraints = false
            b.heightAnchor.constraint(equalToConstant: 36).isActive = true
            setSidebarButton(b, it.title, it.symbol, C_DIM)
            sidebarButtons.append(b); stack.addArrangedSubview(b)
            b.leadingAnchor.constraint(equalTo: stack.leadingAnchor).isActive = true
            b.trailingAnchor.constraint(equalTo: stack.trailingAnchor).isActive = true
        }
        bar.addSubview(stack)
        NSLayoutConstraint.activate([
            line.trailingAnchor.constraint(equalTo: bar.trailingAnchor), line.topAnchor.constraint(equalTo: bar.topAnchor),
            line.bottomAnchor.constraint(equalTo: bar.bottomAnchor), line.widthAnchor.constraint(equalToConstant: 1),
            stack.topAnchor.constraint(equalTo: bar.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -12),
        ])
        return bar
    }
    func setSidebarButton(_ b: NSButton, _ title: String, _ symbol: String, _ color: NSColor) {
        let para = NSMutableParagraphStyle(); para.alignment = .left
        let s = NSMutableAttributedString()
        if let base = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 13, weight: .semibold)) {
            let tint = NSImage(size: base.size, flipped: false) { r in base.draw(in: r); color.set(); r.fill(using: .sourceAtop); return true }
            let att = NSTextAttachment(); att.image = tint
            s.append(NSAttributedString(attachment: att)); s.append(NSAttributedString(string: "   "))
        }
        s.append(NSAttributedString(string: title, attributes: [.foregroundColor: color, .font: NSFont.systemFont(ofSize: 13.5, weight: .semibold)]))
        s.addAttribute(.paragraphStyle, value: para, range: NSRange(location: 0, length: s.length))
        b.attributedTitle = s
    }
    @objc func sidebarClick(_ sender: NSButton) { selectSection(sender.tag) }
    func selectSection(_ i: Int) {
        for (j, v) in sectionViews.enumerated() { v.isHidden = (j != i) }
        for (j, b) in sidebarButtons.enumerated() {
            setSidebarButton(b, sidebarItems[j].title, sidebarItems[j].symbol, j == i ? C_ACC : C_DIM)
        }
        if i < sectionViews.count, sectionViews[i] === smsView { smsView.reload() }
    }
    func buildAjustes() -> NSView {
        let dev = makeDispositivo()
        let about = Card("Sobre")
        let info = mkLabel("Modem4G — gerenciador do Huawei E3272\nApp universal (Intel + Apple Silicon)\ngithub.com/guianayans/e3272-hilink-sms", 12.5, C_DIM, .regular)
        info.lineBreakMode = .byWordWrapping; info.maximumNumberOfLines = 0
        about.add(info)
        return scrollPane([dev, about])
    }

    @objc func openSMS() {
        window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        if let i = sidebarItems.firstIndex(where: { $0.title == "Mensagens" }) { selectSection(i) }
    }

    // ===== Fecha o app quando o modem é desplugado =====
    var modemRemovalIter: io_iterator_t = 0
    func watchModemRemoval() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        IONotificationPortSetDispatchQueue(port, DispatchQueue.main)
        guard let match = IOServiceMatching("IOUSBHostDevice") as NSMutableDictionary? else { return }
        match["idVendor"] = 4817   // 0x12D1 Huawei
        let cb: IOServiceMatchingCallback = { _, iter in
            while IOIteratorNext(iter) != 0 {}            // consome os eventos (re-arma a notificação)
            // Espera 2s: ignora a re-enumeração do switch CD→HiLink; só fecha se sumiu de vez.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                if !modemStillPresent() { NSApp.terminate(nil) }
            }
        }
        var iter: io_iterator_t = 0
        IOServiceAddMatchingNotification(port, kIOTerminatedNotification, match as CFDictionary, cb, nil, &iter)
        while IOIteratorNext(iter) != 0 {}                // drena inicial (arma a notificação)
        modemRemovalIter = iter
    }

    // ===== Cartão SD: o botão monta (se preciso) e abre no Finder. SEM auto-desmontar
    //       (desmontar o disco fazia o modem re-enumerar -> loop de reabertura). =====
    // Disco do cartão (ex. "disk9") se presente — continua listado mesmo desmontado.
    func sdDisk() -> String? {
        let p = Process(); p.launchPath = "/bin/sh"
        p.arguments = ["-c", "for d in $(diskutil list external physical 2>/dev/null | awk '/^\\/dev\\/disk/{print $1}'); do diskutil info \"$d\" 2>/dev/null | grep -qiE 'HUAWEI|TF CARD|E3272' && { echo ${d##*/}; break; }; done"]
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = Pipe()
        try? p.run(); p.waitUntilExit()
        let out = (String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return out.isEmpty ? nil : out
    }
    func sdMounted() -> Bool {
        (try? FileManager.default.contentsOfDirectory(atPath: "/Volumes").contains { $0.contains("E3272") }) ?? false
    }
    // Deixa o botão com o rótulo/ícone certo conforme o cartão está montado ou não.
    func refreshSDButton() {
        guard sdPill != nil else { return }
        if sdMounted() { sdPill.setSymbol("eject.fill", "Ejetar SD") }
        else { sdPill.setSymbol("sdcard.fill", "Montar SD") }
    }
    // Botão dinâmico: montado → desmonta (seguro, sem aviso, e remontável); desmontado → monta.
    @objc func toggleSD() {
        let mounted = sdMounted(); let disk = sdDisk()
        if mounted, let d = disk { bigSub.stringValue = "Desmontando o cartão…"; runSD("diskutil unmountDisk force /dev/\(d)") }
        else if let d = disk { bigSub.stringValue = "Montando o cartão…"; runSD("diskutil mountDisk /dev/\(d)") }
        else { bigSub.stringValue = "Cartão não encontrado — reconecte o modem" }
    }
    private func runSD(_ cmd: String) {
        DispatchQueue.global().async { [weak self] in
            let p = Process(); p.launchPath = "/bin/sh"; p.arguments = ["-c", cmd]
            try? p.run(); p.waitUntilExit()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                guard let self = self else { return }
                self.refreshSDButton()
                self.bigSub.stringValue = self.sdMounted() ? "Cartão montado" : "Cartão desmontado — pode desplugar"
            }
        }
    }
    // Abre a interface web do modem (192.168.1.1) no navegador padrão.
    @objc func openWebUI() {
        bigSub.stringValue = "Abrindo a interface web…"
        if let u = URL(string: "http://192.168.1.1") { NSWorkspace.shared.open(u) }
    }

    // Reseta o contador de tráfego do modem (sessão/mês/total).
    @objc func resetData() {
        Modem.post("/api/monitoring/clear-traffic", xml: "<ClearTraffic>1</ClearTraffic>") { [weak self] _ in
            DispatchQueue.main.async { self?.bigSub.stringValue = "Contador de dados resetado"; self?.poll() }
        }
    }

    // ===== Networking =====
    func fetch(_ path: String, _ done: @escaping (String?) -> Void) {
        guard let url = URL(string: BASE + path) else { done(nil); return }
        var req = URLRequest(url: url); req.timeoutInterval = 4; req.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: req) { d, _, _ in done(d.flatMap { String(data: $0, encoding: .utf8) }) }.resume()
    }
    // Resolve 2G/3G/4G/5G preferindo CurrentNetworkTypeEx (o que o WebUI usa);
    // cai pro CurrentNetworkType legado só se o Ex não vier.
    func netLabels(ex: Int, legacy: Int) -> (short: String, long: String) {
        if ex >= 1 {
            if ex >= 111 { return ("5G", "5G NR") }
            if ex >= 101 { return ("4G", "4G LTE") }
            if ex >= 41  { return ("3G", "3G") }
            if ex <= 3   { return ("2G", "2G (EDGE/GPRS)") }
            return ("3G", "3G")
        }
        if legacy == 0 { return ("—", "—") }
        if legacy <= 3 { return ("2G", "2G (EDGE/GPRS)") }
        if legacy < 19 { return ("3G", "3G") }
        return ("4G", "4G LTE")
    }

    func poll() {
        refreshSDButton()
        fetch("/api/monitoring/status") { [weak self] s in
            guard let self = self else { return }
            DispatchQueue.main.async {
                guard let s = s, let csS = xmlVal(s, "ConnectionStatus") else {
                    self.pollFails += 1; if self.pollFails >= 2 { self.offline() }; return   // 1 falha isolada não pisca offline
                }
                self.pollFails = 0; self.everSawModem = true
                let cs = Int(csS) ?? 0
                let sig = Int(xmlVal(s, "SignalIcon") ?? "0") ?? 0
                let ntEx = Int(xmlVal(s, "CurrentNetworkTypeEx") ?? "0") ?? 0
                let nt = Int(xmlVal(s, "CurrentNetworkType") ?? "0") ?? 0
                self.R["ip"]?.set(xmlVal(s, "WanIPAddress"))
                self.R["strength"]?.set(xmlVal(s, "SignalStrength").map { $0 + "%" })
                self.R["roam"]?.set(xmlVal(s, "RoamingStatus") == "1" ? "Sim" : "Não")
                self.updateStatus(cs: cs, sig: sig, ex: ntEx, legacy: nt)
            }
        }
        fetch("/api/monitoring/traffic-statistics") { [weak self] s in
            guard let s = s else { return }
            let dl = Double(xmlVal(s,"CurrentDownloadRate") ?? "0") ?? 0
            let ul = Double(xmlVal(s,"CurrentUploadRate") ?? "0") ?? 0
            let sd = Double(xmlVal(s,"CurrentDownload") ?? "0") ?? 0
            let su = Double(xmlVal(s,"CurrentUpload") ?? "0") ?? 0
            let td = Double(xmlVal(s,"TotalDownload") ?? "0") ?? 0
            let tu = Double(xmlVal(s,"TotalUpload") ?? "0") ?? 0
            let ct = Double(xmlVal(s,"CurrentConnectTime") ?? "0") ?? 0
            DispatchQueue.main.async {
                self?.dataLabel.stringValue = "↓ \(fmtBytes(dl))/s   ↑ \(fmtBytes(ul))/s"
                self?.R["rate"]?.set("↓ \(fmtBytes(dl))/s   ↑ \(fmtBytes(ul))/s")
                self?.R["sess"]?.set("↓ \(fmtBytes(sd))   ↑ \(fmtBytes(su))")
                self?.R["total"]?.set("↓ \(fmtBytes(td))   ↑ \(fmtBytes(tu))")
                self?.R["uptime"]?.set(ct > 0 ? fmtDur(ct) : "—")
            }
        }
        fetch("/api/monitoring/month-statistics") { [weak self] s in
            guard let s = s else { return }
            let md = Double(xmlVal(s,"CurrentMonthDownload") ?? "0") ?? 0
            let mu = Double(xmlVal(s,"CurrentMonthUpload") ?? "0") ?? 0
            DispatchQueue.main.async { self?.R["month"]?.set("↓ \(fmtBytes(md))   ↑ \(fmtBytes(mu))") }
        }
        fetch("/api/net/current-plmn") { [weak self] s in
            guard let s = s else { return }
            let name = xmlVal(s,"FullName") ?? xmlVal(s,"ShortName") ?? ""
            DispatchQueue.main.async { self?.R["op"]?.set(name) }
        }
        fetch("/api/dialup/mobile-dataswitch") { [weak self] s in
            guard let s = s, let v = xmlVal(s,"dataswitch") else { return }
            DispatchQueue.main.async { self?.setDataState(v == "1") }
        }
        if !infoLoaded {
            fetch("/api/device/information") { [weak self] s in
                guard let s = s else { return }
                self?.infoLoaded = true
                DispatchQueue.main.async {
                    self?.R["model"]?.set(xmlVal(s,"DeviceName"))
                    self?.R["sim"]?.set(xmlVal(s,"Msisdn"))
                    self?.R["imei"]?.set(xmlVal(s,"Imei"))
                    self?.R["iccid"]?.set(xmlVal(s,"Iccid"))
                    self?.R["fw"]?.set(xmlVal(s,"SoftwareVersion"))
                }
            }
        }
    }

    func updateStatus(cs: Int, sig: Int, ex: Int, legacy: Int) {
        let lvl = max(0, min(5, sig)); bars.level = lvl; bars2?.level = lvl
        let (ns, nl) = netLabels(ex: ex, legacy: legacy)
        netLabel.stringValue = ns
        R["type"]?.set(nl)
        R["level"]?.set("\(lvl)/5")
        switch cs {
        case 901:
            dot.color = C_GREEN; bars.tint = C_GREEN; bars2?.tint = C_GREEN
            statusLabel.stringValue = "Conectado"; statusLabel.textColor = C_TXT; netLabel.textColor = C_ACC
            bigStatus.stringValue = "Conectado"; bigStatus.textColor = C_GREEN
            bigSub.stringValue = "Dados móveis ativos · \(nl)"
        case 900, 905, 904:
            dot.color = C_YEL; bars.tint = C_YEL; bars2?.tint = C_YEL
            statusLabel.stringValue = "Conectando…"; statusLabel.textColor = C_TXT; netLabel.textColor = C_DIM
            bigStatus.stringValue = "Conectando…"; bigStatus.textColor = C_YEL; bigSub.stringValue = "Registrando na rede"
        default:
            let noSig = (lvl == 0)
            dot.color = noSig ? C_RED : C_YEL; bars.tint = noSig ? C_RED : C_YEL; bars2?.tint = noSig ? C_RED : C_YEL
            statusLabel.stringValue = noSig ? "Sem sinal" : "Desconectado"; statusLabel.textColor = C_TXT; netLabel.textColor = C_DIM
            bigStatus.stringValue = noSig ? "Sem sinal" : "Desconectado"; bigStatus.textColor = noSig ? C_RED : C_DIM
            bigSub.stringValue = noSig ? "Rádio sem recepção (antena/posição)" : "Dados móveis desligados"
        }
    }

    func setDataState(_ on: Bool) {
        dataOn = on
        if on { connectPill.title = "Desconectar"; connectPill.titleColor = C_RED; connectPill.fill = C_RED.withAlphaComponent(0.14) }
        else  { connectPill.title = "Conectar";    connectPill.titleColor = C_ACC; connectPill.fill = C_ACC.withAlphaComponent(0.16) }
    }

    func offline() {
        // Se já vimos o modem e ele sumiu do USB de vez, fecha o app (fallback do IOKit).
        if everSawModem && !modemStillPresent() { NSApp.terminate(nil); return }
        dot.color = C_DIM; bars.level = 0; bars2?.level = 0
        statusLabel.stringValue = "Modem não encontrado"; statusLabel.textColor = C_DIM; netLabel.stringValue = "—"
        bigStatus.stringValue = "Offline"; bigStatus.textColor = C_DIM; bigSub.stringValue = "Procurando o modem…"
        ensureModemSwitched()
    }

    func toggleData() {
        let target = !dataOn
        fetch("/api/webserver/SesTokInfo") { [weak self] s in
            guard let s = s, let tok = xmlVal(s, "TokInfo") else { return }
            let ses = xmlVal(s, "SesInfo") ?? ""
            guard let url = URL(string: BASE + "/api/dialup/mobile-dataswitch") else { return }
            var req = URLRequest(url: url); req.httpMethod = "POST"
            req.setValue(tok, forHTTPHeaderField: "__RequestVerificationToken")
            if !ses.isEmpty { req.setValue("SessionID=" + ses, forHTTPHeaderField: "Cookie") }
            req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><request><dataswitch>\(target ? 1 : 0)</dataswitch></request>".data(using: .utf8)
            URLSession.shared.dataTask(with: req) { _, _, _ in
                DispatchQueue.main.async { self?.setDataState(target); self?.poll() }
            }.resume()
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
