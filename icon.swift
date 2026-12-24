// Dessine l'icône : swift icon.swift sortie.png
import AppKit

let image = NSImage(size: NSSize(width: 1024, height: 1024), flipped: false) { _ in
    NSColor.systemOrange.setFill()
    NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                 xRadius: 185, yRadius: 185).fill()
    // Deux croches liées, dessinées à la main (les SF Symbols sont interdits dans une icône).
    NSColor.white.setFill()
    for x in [270.0, 560.0] {
        let head = NSBezierPath(ovalIn: NSRect(x: -100, y: -75, width: 200, height: 150))
        let move = NSAffineTransform()
        move.translateX(by: x + 100, yBy: x < 400 ? 320 : 370)
        move.rotate(byDegrees: 20)
        head.transform(using: move as AffineTransform)
        head.fill()
        NSBezierPath(rect: NSRect(x: x + 144, y: x < 400 ? 340 : 390, width: 46, height: 380)).fill()
    }
    let beam = NSBezierPath()
    beam.move(to: NSPoint(x: 414, y: 680))
    beam.line(to: NSPoint(x: 750, y: 730))
    beam.line(to: NSPoint(x: 750, y: 830 - 10))
    beam.line(to: NSPoint(x: 414, y: 770))
    beam.close()
    beam.fill()
    return true
}
let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
try bitmap.representation(using: .png, properties: [:])!
    .write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
