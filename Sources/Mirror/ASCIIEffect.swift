import CoreImage
import CoreText

/// Samples actual camera luminance into a character grid, then draws only text.
/// No camera pixels are composited underneath the glyphs.
final class ASCIIEffect {
    private let ramp = Array("  .:1100000$$$$")
    private let colorSpace = CGColorSpaceCreateDeviceRGB()
    private var exposure: (black: Double, white: Double)?
    // The reference uses an emission/heat ramp, not one flat terminal green:
    // shadow teal → leafy green → yellow highlights → warm pink hot spots.
    private let palette: [CGColor] = (0..<48).map { level in
        let stops: [(Double, [Double])] = [
            (0, [0.10, 0.23, 0.21]), (0.20, [0.22, 0.48, 0.35]),
            (0.43, [0.49, 0.73, 0.32]), (0.65, [0.84, 0.91, 0.38]),
            (0.80, [1.0, 0.88, 0.50]), (1, [0.96, 0.38, 0.70])
        ]
        let value = Double(level) / 47
        let upper = stops.firstIndex(where: { $0.0 >= value }) ?? (stops.count - 1)
        let lower = max(0, upper - 1)
        let t = (value - stops[lower].0) / max(0.001, stops[upper].0 - stops[lower].0)
        let rgb = (0..<3).map { stops[lower].1[$0] * (1 - t) + stops[upper].1[$0] * t }
        return CGColor(red: rgb[0], green: rgb[1], blue: rgb[2], alpha: 1)
    }

    func render(_ input: CIImage, context: CIContext, glow: Bool = true) -> CGImage? {
        let width = Int(input.extent.width)
        let height = Int(input.extent.height)
        guard width > 0, height > 0 else { return nil }
        let columns = min(128, max(1, width / 7))
        let cellWidth = CGFloat(width) / CGFloat(columns)
        let rows = max(1, Int(CGFloat(height) / (cellWidth * 1.42)))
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
        let luminance = (0..<(columns * rows)).map { index in
            let offset = index * 4
            return (0.2126 * Double(pixels[offset]) + 0.7152 * Double(pixels[offset + 1])
                    + 0.0722 * Double(pixels[offset + 2])) / 255
        }
        // Expand the available lighting range, but smooth exposure changes so
        // webcam noise doesn't make the whole face flash between tones.
        // Ignore the removed background when metering the subject.
        let subject = luminance.filter { $0 > 0.025 }.sorted()
        let sorted = subject.isEmpty ? [0.0] : subject
        let black = min(0.12, sorted[Int(Double(sorted.count - 1) * 0.06)])
        let white = max(black + 0.35, sorted[Int(Double(sorted.count - 1) * 0.98)])
        if let previous = exposure {
            exposure = (previous.black * 0.88 + black * 0.12, previous.white * 0.88 + white * 0.12)
        } else {
            exposure = (black, white)
        }
        let low = exposure?.black ?? black
        let range = max(0.3, (exposure?.white ?? white) - low)

        guard let canvas = CGContext(data: nil, width: width, height: height,
                                     bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        canvas.setFillColor(CGColor(red: 0.105, green: 0.11, blue: 0.105, alpha: 1))
        canvas.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("Menlo-Regular" as CFString, cellWidth * 0.76 / 0.60205, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTKernAttributeName as String): cellWidth * 0.24,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): palette[0]
        ]
        let baseline = (cellHeight - CTFontGetAscent(font) - CTFontGetDescent(font)) / 2 + CTFontGetDescent(font)
        for row in 0..<rows {
            var text = ""
            text.reserveCapacity(columns)
            var shades = [Int]()
            shades.reserveCapacity(columns)
            for column in 0..<columns {
                let index = row * columns + column
                let center = luminance[index]
                let neighbors = (luminance[row * columns + max(0, column - 1)]
                    + luminance[row * columns + min(columns - 1, column + 1)]
                    + luminance[max(0, row - 1) * columns + column]
                    + luminance[min(rows - 1, row + 1) * columns + column]) / 4
                // Local contrast preserves the nose, cheeks and eye sockets.
                // Density AND ink brightness now convey the lighting volume.
                let value = pow(min(1, max(0, (center - low + (center - neighbors) * 0.5) / range)), 0.95)
                text.append(ramp[min(ramp.count - 1, Int(value * Double(ramp.count - 1)))])
                shades.append(min(palette.count - 1, Int(value * Double(palette.count - 1))))
            }
            let attributed = NSMutableAttributedString(string: text, attributes: attributes)
            var start = 0
            while start < columns {
                var end = start + 1
                while end < columns && shades[end] == shades[start] { end += 1 }
                attributed.addAttribute(NSAttributedString.Key(kCTForegroundColorAttributeName as String),
                                        value: palette[shades[start]], range: NSRange(location: start, length: end - start))
                start = end
            }
            let line = CTLineCreateWithAttributedString(attributed)
            // Core Image's bitmap rows arrive top-first; Core Text positions
            // use a bottom-left origin. Reverse rows when placing glyphs.
            canvas.textPosition = CGPoint(x: row.isMultiple(of: 2) ? 0 : cellWidth * 0.5,
                                          y: CGFloat(rows - 1 - row) * cellHeight + baseline)
            CTLineDraw(line, canvas)
        }
        guard let bitmap = canvas.makeImage() else { return nil }
        guard glow else { return bitmap }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        // Two scales of phosphor bloom: a tight bright halo and a wider soft
        // spill. CIBloom retains the sharp glyph cores rather than blurring text.
        let glowing = CIImage(cgImage: bitmap).clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: cellWidth * 0.06])
            .applyingFilter("CIBloom", parameters: [kCIInputRadiusKey: cellWidth * 0.55, kCIInputIntensityKey: 0.65])
            .applyingFilter("CIBloom", parameters: [kCIInputRadiusKey: cellWidth * 2.1, kCIInputIntensityKey: 0.7])
            .cropped(to: bounds)
        return context.createCGImage(glowing, from: bounds, format: .RGBA8, colorSpace: colorSpace)
    }
}
