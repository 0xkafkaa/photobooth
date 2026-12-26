import AppKit
import CoreText

// Original artwork: an illuminated ASCII portrait inside a dark macOS tile.
// Render once at 1024px, then generate every standard macOS icon representation.
let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
let space = CGColorSpaceCreateDeviceRGB()
let canvas = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                       bytesPerRow: 0, space: space,
                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: r, green: g, blue: b, alpha: a)
}
let tile = CGPath(roundedRect: CGRect(x: 96, y: 96, width: 832, height: 832),
                  cornerWidth: 184, cornerHeight: 184, transform: nil)
canvas.saveGState()
canvas.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: color(0, 0, 0, 0.3))
canvas.addPath(tile)
canvas.setFillColor(color(0.025, 0.04, 0.045))
canvas.fillPath()
canvas.restoreGState()
canvas.saveGState()
canvas.addPath(tile)
canvas.clip()
let background = CGGradient(colorsSpace: space,
                            colors: [color(0.09, 0.14, 0.15), color(0.018, 0.025, 0.035)] as CFArray,
                            locations: [0, 1])!
canvas.drawLinearGradient(background, start: CGPoint(x: 300, y: 928), end: CGPoint(x: 700, y: 96),
                          options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
let halo = CGGradient(colorsSpace: space,
                     colors: [color(0.22, 0.55, 0.31, 0.22), color(0.04, 0.1, 0.08, 0)] as CFArray,
                     locations: [0, 1])!
canvas.drawRadialGradient(halo, startCenter: CGPoint(x: 512, y: 550), startRadius: 30,
                         endCenter: CGPoint(x: 512, y: 550), endRadius: 420, options: [])

// A quiet mirror outline makes the icon readable even at small Dock sizes.
let mirror = CGPath(roundedRect: CGRect(x: 286, y: 194, width: 452, height: 638),
                    cornerWidth: 216, cornerHeight: 216, transform: nil)
canvas.saveGState()
canvas.setShadow(offset: .zero, blur: 20, color: color(0.45, 0.93, 0.57, 0.5))
canvas.addPath(mirror)
canvas.setStrokeColor(color(0.45, 0.79, 0.57, 0.28))
canvas.setLineWidth(4)
canvas.strokePath()
canvas.restoreGState()

let font = CTFontCreateWithName("Menlo-Bold" as CFString, 24, nil)
for row in 0..<25 {
    let y = CGFloat(214 + row * 26)
    for column in 0..<23 {
        let x = CGFloat(248 + column * 24) + (row.isMultiple(of: 2) ? 0 : 12)
        let nx = (x - 512) / 170
        let ny = (y - 588) / 235
        let head = nx * nx + ny * ny < 1
        let neck = abs(x - 512) < 65 && y > 300 && y < 420
        let shoulders = pow((x - 512) / 276, 2) + pow((y - 175) / 170, 2) < 1 && y < 335
        guard head || neck || shoulders else { continue }
        var light: CGFloat
        if shoulders {
            light = 0.9 + (1 - abs(x - 512) / 276) * 0.1
        } else {
            let normal = sqrt(max(0, 1 - nx * nx - ny * ny))
            light = min(0.78, max(0.15, 0.2 + normal * 0.5 + ny * 0.1 - nx * 0.13))
            // Eye sockets, mouth, and nose give the tiny glyph silhouette volume.
            let eye = (pow((x - 454) / 29, 2) + pow((y - 637) / 20, 2) < 1)
                || (pow((x - 570) / 29, 2) + pow((y - 637) / 20, 2) < 1)
            if eye || (abs(x - 512) < 51 && abs(y - 476) < 12) { continue }
            if abs(x - 506) < 18 && y > 530 && y < 610 { light = 0.78 }
        }
        let ink: CGColor
        if light > 0.85 {
            ink = color(1, 0.47, 0.76)
        } else if light > 0.59 {
            ink = color(0.84 + light * 0.15, 0.94, 0.44)
        } else {
            ink = color(0.27 + light * 0.5, 0.53 + light * 0.45, 0.43)
        }
        let glyph = light > 0.6 ? "$" : "0"
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: glyph, attributes: attributes))
        canvas.saveGState()
        canvas.setShadow(offset: .zero, blur: 12, color: ink.copy(alpha: 0.65))
        canvas.textPosition = CGPoint(x: x - 7, y: y - 9)
        CTLineDraw(line, canvas)
        canvas.restoreGState()
    }
}
canvas.restoreGState()
canvas.addPath(tile)
canvas.setStrokeColor(color(0.8, 1, 0.94, 0.12))
canvas.setLineWidth(2)
canvas.strokePath()
let artwork = canvas.makeImage()!
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let resized = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        resized.interpolationQuality = .high
        resized.draw(artwork, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        let representation = NSBitmapImageRep(cgImage: resized.makeImage()!)
        let filename = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try representation.representation(using: .png, properties: [:])!.write(to: destination.appendingPathComponent(filename))
    }
}
print("Generated 10 icon representations in \(destination.path)")
