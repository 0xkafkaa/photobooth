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
var pixels = [UInt8](repeating: 0, count: 640 * 480 * 4)
pixels.withUnsafeMutableBytes {
    context.render(CIImage(cgImage: output), toBitmap: $0.baseAddress!, rowBytes: 640 * 4,
                   bounds: bounds, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
}
// Check spatial orientation, not just that some characters appeared.
func averageGreen(y: Int) -> Double {
    var sum = 0
    for row in y..<(y + 120) {
        for column in 0..<640 { sum += Int(pixels[(row * 640 + column) * 4 + 1]) }
    }
    return Double(sum) / Double(120 * 640)
}
precondition(averageGreen(y: 300) > averageGreen(y: 30) + 10, "ASCII must preserve vertical orientation")
precondition(stride(from: 3, to: pixels.count, by: 4).allSatisfy { pixels[$0] == 255 })
let colors = Set(stride(from: 0, to: pixels.count, by: 4).map { pixels[$0 + 1] })
precondition(colors.count > 2, "Glyphs must have antialiased edges")
for size in [CGSize(width: 1280, height: 720), CGSize(width: 360, height: 240)] {
    let input = black.clampedToExtent().cropped(to: CGRect(origin: .zero, size: size))
    let frame = effect.render(input, context: context)
    precondition(frame?.width == Int(size.width) && frame?.height == Int(size.height))
}
print("ASCII smoke test passed: glyphs, orientation, dimensions, and opacity.")
