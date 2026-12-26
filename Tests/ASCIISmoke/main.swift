import Foundation
import CoreImage
import CoreText

let context = CIContext()
let effect = ASCIIEffect()
let bounds = CGRect(x: 0, y: 0, width: 640, height: 480)
let black = CIImage(color: CIColor(red: 0, green: 0, blue: 0)).cropped(to: bounds)
let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1))
    .cropped(to: CGRect(x: 0, y: 240, width: 640, height: 240))
let input = white.composited(over: black)
guard let output = effect.render(input, context: context) else { fatalError("ASCII rendering failed") }
precondition(output.width == 640 && output.height == 480)
// Inspect the displayed CGImage's top-first bitmap directly. Re-rendering it
// through Core Image would reintroduce a coordinate conversion into the test.
guard let data = output.dataProvider?.data else { fatalError("Missing ASCII pixels") }
let pixels = Array(UnsafeBufferPointer(start: CFDataGetBytePtr(data), count: CFDataGetLength(data)))
let rowBytes = output.bytesPerRow
// The source's upper half is white, so the displayed upper half must have glyphs.
func averageGreen(y: Int) -> Double {
    var sum = 0
    for row in y..<(y + 120) {
        for column in 0..<640 { sum += Int(pixels[row * rowBytes + column * 4 + 1]) }
    }
    return Double(sum) / Double(120 * 640)
}
precondition(averageGreen(y: 30) > averageGreen(y: 300) + 10, "The displayed upper half must stay upright")
precondition(stride(from: 3, to: pixels.count, by: 4).allSatisfy { pixels[$0] == 255 })
let colors = Set(stride(from: 0, to: pixels.count, by: 4).map { pixels[$0 + 1] })
precondition(colors.count > 2, "Glyphs must have antialiased edges")
for size in [CGSize(width: 1280, height: 720), CGSize(width: 360, height: 240)] {
    let input = black.clampedToExtent().cropped(to: CGRect(origin: .zero, size: size))
    let frame = effect.render(input, context: context)
    precondition(frame?.width == Int(size.width) && frame?.height == Int(size.height))
}
// Bloom must spread light outside the unglowing character strokes.
guard let unlit = ASCIIEffect().render(input, context: context, glow: false),
      let unlitData = unlit.dataProvider?.data else { fatalError("Missing unlit frame") }
let unlitPixels = Array(UnsafeBufferPointer(start: CFDataGetBytePtr(unlitData), count: CFDataGetLength(unlitData)))
func litPixelCount(_ bytes: [UInt8], rowBytes: Int) -> Int {
    var count = 0
    for y in 0..<480 {
        for x in 0..<640 where bytes[y * rowBytes + x * 4 + 1] > 45 { count += 1 }
    }
    return count
}
precondition(litPixelCount(pixels, rowBytes: rowBytes) > litPixelCount(unlitPixels, rowBytes: unlit.bytesPerRow),
             "Glow must create a visible halo, not just rename the effect")

// The reference's heat palette has green midtones, yellow light, and pink
// hot spots; pink deliberately has less green than yellow.
var shading = black
for (index, level) in [0.08, 0.3, 0.65, 0.9].enumerated() {
    let strip = CIImage(color: CIColor(red: level, green: level, blue: level))
        .cropped(to: CGRect(x: index * 160, y: 0, width: 160, height: 480))
    shading = strip.composited(over: shading)
}
guard let shaded = ASCIIEffect().render(shading, context: context, glow: false),
      let shadedData = shaded.dataProvider?.data else { fatalError("Missing shaded frame") }
let shadedPixels = Array(UnsafeBufferPointer(start: CFDataGetBytePtr(shadedData), count: CFDataGetLength(shadedData)))
let tones: [[Double]] = (0..<4).map { strip in
    var sums = [0, 0, 0]
    for y in 40..<440 {
        for x in (strip * 160 + 20)..<(strip * 160 + 140) {
            for channel in 0..<3 { sums[channel] += Int(shadedPixels[y * shaded.bytesPerRow + x * 4 + channel]) }
        }
    }
    return sums.map { Double($0) / (400 * 120) }
}
precondition(tones[1][1] > tones[1][0] * 1.1, "Midtones must be green")
precondition(tones[2][0] > tones[1][0] + 5 && tones[2][1] > tones[2][0] * 0.9, "Highlights must be yellow")
precondition(tones[3][0] > tones[3][1] * 1.1 && tones[3][2] > tones[3][1] * 1.05, "Hot spots must be pink")
// Every scheme must render a distinct image while preserving dimensions and
// opacity. Use a range of input tones to exercise each gradient, not just white.
var schemes = Set<Data>()
for scheme in ASCIIColorScheme.allCases {
    precondition(ASCIIColorScheme(rawValue: scheme.rawValue) == scheme, "Scheme IDs must round-trip for saved preferences")
    precondition(scheme.colors.count == 48)
    precondition(scheme.colors.allSatisfy { color in
        (color.components ?? []).allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1 }
    })
    guard let frame = ASCIIEffect(colorScheme: scheme).render(shading, context: context),
          let data = frame.dataProvider?.data else { fatalError("Failed to render \(scheme.title)") }
    precondition(frame.width == 640 && frame.height == 480)
    let bytes = Array(UnsafeBufferPointer(start: CFDataGetBytePtr(data), count: CFDataGetLength(data)))
    precondition(stride(from: 3, to: bytes.count, by: 4).allSatisfy { bytes[$0] == 255 })
    schemes.insert(Data(bytes))
}
precondition(schemes.count == ASCIIColorScheme.allCases.count, "Color schemes must look different")
precondition(ASCIIColorScheme.allCases.last?.next == .reference, "Cycling must wrap back to Reference")

let switchable = ASCIIEffect()
let before = switchable.render(shading, context: context, glow: false)!
switchable.setColorScheme(.ocean)
_ = switchable.render(shading, context: context, glow: false)
switchable.setColorScheme(.reference)
let restored = switchable.render(shading, context: context, glow: false)!
precondition((before.dataProvider!.data! as Data) == (restored.dataProvider!.data! as Data),
             "Returning to Reference must preserve the approved look")
// Empty/removed background stays pure black, even with bloom enabled.
for glow in [false, true] {
    let empty = ASCIIEffect().render(black, context: context, glow: glow)!
    let data = empty.dataProvider!.data!
    let bytes = Array(UnsafeBufferPointer(start: CFDataGetBytePtr(data), count: CFDataGetLength(data)))
    for y in 0..<480 {
        for x in 0..<640 {
            let offset = y * empty.bytesPerRow + x * 4
            precondition(bytes[offset] == 0 && bytes[offset + 1] == 0 && bytes[offset + 2] == 0,
                         "The background must be pure black")
        }
    }
}
let smallColumns = ASCIIEffect.columnCount(imageWidth: 1280, displayWidth: 360)
let largeColumns = ASCIIEffect.columnCount(imageWidth: 1280, displayWidth: 960)
precondition(smallColumns == 40 && largeColumns > smallColumns, "Smaller windows need fewer, larger characters")
precondition(ASCIIEffect.columnCount(imageWidth: 720, displayWidth: 360) == smallColumns,
             "Retina scale must not double the number of characters")
let smallGrid = ASCIIEffect().render(shading, context: context, displaySize: CGSize(width: 360, height: 240))!
let largeGrid = ASCIIEffect().render(shading, context: context, displaySize: CGSize(width: 960, height: 640))!
precondition(smallGrid.width == largeGrid.width && smallGrid.height == largeGrid.height)
precondition((smallGrid.dataProvider!.data! as Data) != (largeGrid.dataProvider!.data! as Data), "Resize must actually change the rendered grid")
// Chinese glyphs must exist in the actual selected font and fill a uniform
// full-width grid, rather than relying on proportional fallback positioning.
let style = CharacterStyle.chinese
precondition(style.ramp.allSatisfy { String($0).utf16.count == 1 }, "UTF-16 attribute ranges must match cells")
let font = style.font(cellWidth: 12)
let characters = Array(String(style.ramp).utf16)
var glyphs = [CGGlyph](repeating: 0, count: characters.count)
precondition(CTFontGetGlyphsForCharacters(font, characters, &glyphs, characters.count), "Chinese font must support the complete ramp")
precondition(glyphs.allSatisfy { $0 != 0 }, "Never draw missing-glyph boxes")
let attributes: [NSAttributedString.Key: Any] = [
    NSAttributedString.Key(kCTFontAttributeName as String): font,
    NSAttributedString.Key(kCTKernAttributeName as String): style.kerning(cellWidth: 12)
]
let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(repeating: "森", count: 40), attributes: attributes))
let advance = CTLineGetTypographicBounds(line, nil, nil, nil)
precondition(abs(advance - 40 * 12) < 12, "Full-width glyphs must not drift across the row")
precondition(ASCIIEffect.columnCount(imageWidth: 1280, displayWidth: 360, style: .chinese) < smallColumns,
             "Intricate Chinese strokes need slightly larger cells")
let chinese = ASCIIEffect(characterStyle: .chinese)
let chineseFrame = chinese.render(shading, context: context)!
precondition(chineseFrame.width == 640 && chineseFrame.height == 480)
let matchingSymbols = ASCIIEffect().render(shading, context: context)!
precondition((chineseFrame.dataProvider!.data! as Data) != (matchingSymbols.dataProvider!.data! as Data))
let chineseBlack = chinese.render(black, context: context)!
let blackData = chineseBlack.dataProvider!.data!
let blackBytes = Array(UnsafeBufferPointer(start: CFDataGetBytePtr(blackData), count: CFDataGetLength(blackData)))
precondition(blackBytes.enumerated().allSatisfy { $0.offset % 4 == 3 ? $0.element == 255 : $0.element == 0 },
             "Full-width spaces must leave the background black")
let reversible = ASCIIEffect()
let symbols = reversible.render(shading, context: context, glow: false)!
reversible.setCharacterStyle(.chinese)
_ = reversible.render(shading, context: context, glow: false)
reversible.setCharacterStyle(.symbols)
let symbolsAgain = reversible.render(shading, context: context, glow: false)!
precondition((symbols.dataProvider!.data! as Data) == (symbolsAgain.dataProvider!.data! as Data), "Switching back must preserve the original look")
print("ASCII smoke test passed: existing effects, Chinese glyph coverage, full-width layout, black background, and style switching.")
