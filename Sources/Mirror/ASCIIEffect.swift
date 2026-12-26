import CoreImage
import CoreText

/// Samples actual camera luminance into a character grid, then draws only text.
/// No camera pixels are composited underneath the glyphs.
final class ASCIIEffect {
    private let ramp = Array(" .:-=+*#%@")
    private let colorSpace = CGColorSpaceCreateDeviceRGB()
    private let ink = CGColor(red: 0.55, green: 1, blue: 0.74, alpha: 1)

    func render(_ input: CIImage, context: CIContext) -> CGImage? {
        let width = Int(input.extent.width)
        let height = Int(input.extent.height)
        guard width > 0, height > 0 else { return nil }
        let columns = min(120, max(1, width / 6))
        let cellWidth = CGFloat(width) / CGFloat(columns)
        let rows = max(1, Int(CGFloat(height) / (cellWidth * 1.8)))
        let cellHeight = CGFloat(height) / CGFloat(rows)
        let sampleBounds = CGRect(x: 0, y: 0, width: columns, height: rows)
        let sampled = input.transformed(by: CGAffineTransform(translationX: -input.extent.minX, y: -input.extent.minY))
            .applyingFilter("CILanczosScaleTransform", parameters: [
                kCIInputScaleKey: CGFloat(rows) / CGFloat(height),
                kCIInputAspectRatioKey: (CGFloat(columns) / CGFloat(width)) / (CGFloat(rows) / CGFloat(height))
            ])
        var pixels = [UInt8](repeating: 0, count: columns * rows * 4)
        pixels.withUnsafeMutableBytes {
            context.render(sampled, toBitmap: $0.baseAddress!, rowBytes: columns * 4,
                           bounds: sampleBounds, format: .RGBA8, colorSpace: colorSpace)
        }
        guard let canvas = CGContext(data: nil, width: width, height: height,
                                     bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        canvas.setFillColor(CGColor(red: 0.012, green: 0.02, blue: 0.018, alpha: 1))
        canvas.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("Menlo-Regular" as CFString, cellWidth / 0.60205, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink
        ]
        let baseline = (cellHeight - CTFontGetAscent(font) - CTFontGetDescent(font)) / 2 + CTFontGetDescent(font)
        for row in 0..<rows {
            var text = ""
            text.reserveCapacity(columns)
            for column in 0..<columns {
                let offset = (row * columns + column) * 4
                let luminance = (0.2126 * Double(pixels[offset]) + 0.7152 * Double(pixels[offset + 1])
                                 + 0.0722 * Double(pixels[offset + 2])) / 255
                // Lift midtones so a face is legible even in dim webcam light.
                let value = min(1, max(0, (luminance - 0.035) / 0.8))
                let index = min(ramp.count - 1, Int(pow(value, 0.8) * Double(ramp.count - 1)))
                text.append(ramp[index])
            }
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
            // Core Image's bitmap rows arrive top-first; Core Text positions
            // use a bottom-left origin. Reverse rows when placing glyphs.
            canvas.textPosition = CGPoint(x: 0, y: CGFloat(rows - 1 - row) * cellHeight + baseline)
            CTLineDraw(line, canvas)
        }
        return canvas.makeImage()
    }
}
