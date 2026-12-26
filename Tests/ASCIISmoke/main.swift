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
print("ASCII smoke test passed: glyphs, orientation, dimensions, and opacity.")
