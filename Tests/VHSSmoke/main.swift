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
// Verify tape processing itself, independently of the changing OSD counter.
let tapeOnly = pixels(effect.apply(to: input, time: 0, showOSD: false))
let tapeLater = pixels(effect.apply(to: input, time: 0.1, showOSD: false))
precondition(tapeOnly != clean && tapeOnly != tapeLater, "Tape artifacts must animate without the OSD")
_ = pixels(effect.apply(to: input, time: 4.2)) // Exercise the rolling tracking fault.

for size in [CGSize(width: 1280, height: 720), CGSize(width: 360, height: 240)] {
    let rectangle = CGRect(origin: .zero, size: size)
    let frame = effect.apply(to: CIImage(color: CIColor(red: 0.6, green: 0.4, blue: 0.3)).cropped(to: rectangle), time: 1)
    precondition(frame.extent == rectangle)
    precondition(context.createCGImage(frame, from: rectangle) != nil)
}
print("VHS smoke test passed: tape artifacts, OSD, tracking, frame sizes, opacity, and animation.")
