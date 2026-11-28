import Cocoa

let S: CGFloat = 1024
let img = NSImage(size: NSSize(width: S, height: S))
img.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext

// transparent background
ctx.clear(CGRect(x: 0, y: 0, width: S, height: S))

// squircle tile
let pad: CGFloat = 92
let rect = CGRect(x: pad, y: pad, width: S - 2*pad, height: S - 2*pad)
let tile = NSBezierPath(roundedRect: rect, xRadius: 210, yRadius: 210)

// dark vertical gradient fill
let grad = NSGradient(colors: [
    NSColor(srgbRed: 0.10, green: 0.11, blue: 0.13, alpha: 1),
    NSColor(srgbRed: 0.03, green: 0.03, blue: 0.045, alpha: 1)
])!
tile.addClip()
grad.draw(in: rect, angle: -90)

// subtle inner border
NSGraphicsContext.current!.cgContext.resetClip()
NSColor(white: 1, alpha: 0.08).setStroke()
tile.lineWidth = 3
tile.stroke()

// signal arcs (accent green)
let acc = NSColor(srgbRed: 0.0, green: 0.86, blue: 0.58, alpha: 1)
let cx = S*0.40, cy = S*0.44
for (i, rad) in [S*0.14, S*0.235, S*0.33, S*0.425].enumerated() {
    let arc = NSBezierPath()
    arc.appendArc(withCenter: NSPoint(x: cx, y: cy), radius: rad, startAngle: 18, endAngle: 72)
    arc.lineWidth = 34
    arc.lineCapStyle = .round
    acc.withAlphaComponent(0.95 - 0.13*Double(i)).setStroke()
    arc.stroke()
}
// origin dot
acc.setFill()
NSBezierPath(ovalIn: CGRect(x: cx-26, y: cy-26, width: 52, height: 52)).fill()

// "4G" wordmark
let para = NSMutableParagraphStyle(); para.alignment = .center
let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 150, weight: .heavy),
    .foregroundColor: NSColor(white: 0.97, alpha: 1),
    .paragraphStyle: para
]
let txt = "4G" as NSString
let tw: CGFloat = 300
txt.draw(in: CGRect(x: S*0.5 - tw/2 + 40, y: S*0.16, width: tw, height: 180), withAttributes: attrs)

img.unlockFocus()

guard let tiff = img.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    FileHandle.standardError.write("falha ao gerar png\n".data(using: .utf8)!); exit(1)
}
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
try! png.write(to: URL(fileURLWithPath: out))
print("icone salvo: \(out)")
