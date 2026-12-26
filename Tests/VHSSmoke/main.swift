import Foundation
import CoreImage

// Exercise the real filter graph without requesting camera access.
let bounds = CGRect(x: 0, y: 0, width: 640, height: 480)
let input = CIImage(color: CIColor(red: 0.6, green: 0.4, blue: 0.3)).cropped(to: bounds)
let effect = VHSEffect()
let context = CIContext()

func pixels(_ image: CIImage) -> [UInt8] {
    precondition(image.extent == bounds, "Effect must preserve frame dimensions")
    precondition(context.createCGImage(image, from: bounds) != nil, "Frame must render")
    var bytes = [UInt8](repeating: 0, count: 640 * 480 * 4)
    bytes.withUnsafeMutableBytes {
        context.render(image, toBitmap: $0.baseAddress!, rowBytes: 640 * 4,
                       bounds: bounds, format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
    }
    return bytes
}

let clean = pixels(input)
let first = pixels(effect.apply(to: input, time: 0))
let second = pixels(effect.apply(to: input, time: 1))
precondition(first != clean, "VHS must change the image")
precondition(first != second, "Grain must animate")
precondition(stride(from: 3, to: first.count, by: 4).allSatisfy { first[$0] == 255 },
             "Video must remain opaque inside the rounded window")
print("VHS smoke test passed: renders, preserves dimensions and opacity, and animates.")
