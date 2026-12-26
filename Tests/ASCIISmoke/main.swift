import Foundation
import CoreImage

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
let cameraColumns = ASCIIEffect.columnCount(imageWidth: 1280)
precondition(cameraColumns == 128, "Restore the approved 128-column camera texture")
precondition(ASCIIEffect.columnCount(imageWidth: 640) == 91, "Preserve the previous lower-resolution fallback")
let fine = ASCIIEffect().render(shading, context: context, columns: cameraColumns)!
let coarse = ASCIIEffect().render(shading, context: context, columns: 40)!
precondition(fine.width == coarse.width && fine.height == coarse.height)
precondition((fine.dataProvider!.data! as Data) != (coarse.dataProvider!.data! as Data), "The fine grid must actually replace the coarse grid")
for width in [360, 720, 1280] {
    let scaled = shading.transformed(by: CGAffineTransform(scaleX: CGFloat(width) / 640, y: CGFloat(width) / 640))
    let frame = ASCIIEffect().render(scaled, context: context, columns: cameraColumns)
    precondition(frame != nil, "Keep the camera's fine grid even when the viewport raster changes")
}
print("ASCII smoke test passed: orientation, background, shading, glow, color schemes, and restored fine grid.")
