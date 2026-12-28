import Foundation
import CoreImage

let context = CIContext()
let effect = CartoonEffect()
let bounds = CGRect(x: 0, y: 0, width: 640, height: 480)
let gradient = CIFilter(name: "CILinearGradient", parameters: [
    "inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": CIVector(x: 640, y: 0),
    "inputColor0": CIColor(red: 0.3, green: 0.45, blue: 0.65),
    "inputColor1": CIColor(red: 0.95, green: 0.8, blue: 0.55)
])!.outputImage!.cropped(to: bounds)
func pixels(_ input: CIImage) -> [UInt8] {
    var result = [UInt8](repeating: 0, count: 640 * 480 * 4)
    result.withUnsafeMutableBytes {
        context.render(input, toBitmap: $0.baseAddress!, rowBytes: 640 * 4,
                       bounds: bounds, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
    }
    return result
}
let output = effect.apply(to: gradient)
precondition(output.extent == bounds)
precondition(context.createCGImage(output, from: bounds) != nil)
let clean = pixels(gradient)
let cartoon = pixels(output)
precondition(cartoon != clean, "Cartoon must change the input")
precondition(stride(from: 3, to: cartoon.count, by: 4).allSatisfy { cartoon[$0] == 255 })
let originalLevels = Set((20..<620).map { clean[(240 * 640 + $0) * 4] }).count
let flatLevels = Set((20..<620).map { cartoon[(240 * 640 + $0) * 4] }).count
precondition(flatLevels < originalLevels / 2, "Smooth gradients must turn into flatter color bands")

let background = CIImage(color: CIColor(red: 0.85, green: 0.75, blue: 0.6)).cropped(to: bounds)
let rectangle = CIImage(color: CIColor(red: 0.15, green: 0.35, blue: 0.6))
    .cropped(to: CGRect(x: 320, y: 0, width: 320, height: 480)).composited(over: background)
let outlined = pixels(effect.apply(to: rectangle))
func brightness(x: Int) -> Double {
    let offset = (240 * 640 + x) * 4
    return (Double(outlined[offset]) + Double(outlined[offset + 1]) + Double(outlined[offset + 2])) / 3
}
let edge = (315...325).map { brightness(x: $0) }.min()!
precondition(edge < min(brightness(x: 100), brightness(x: 500)) * 0.7, "Strong contours must get dark ink (edge=\(edge), left=\(brightness(x: 100)), right=\(brightness(x: 500)))")
for rectangle in [CGRect(x: 0, y: 0, width: 1280, height: 720), CGRect(x: 40, y: 20, width: 360, height: 240)] {
    let input = gradient.clampedToExtent().cropped(to: rectangle)
    let result = effect.apply(to: input)
    precondition(result.extent == rectangle)
    precondition(context.createCGImage(result, from: rectangle) != nil)
}
print("Cartoon smoke test passed: flat colors, dark outlines, opacity, frame sizes, and nonzero origins.")
