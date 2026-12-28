import Foundation
import CoreImage

// Exercise the real filter graph without requesting camera or reference access.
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
precondition(first != clean, "Camcorder treatment must change the image")
precondition(first != second, "Grain must animate")
precondition(stride(from: 3, to: first.count, by: 4).allSatisfy { first[$0] == 255 }, "Video must remain opaque")

// Noise is colored, not a grayscale grain layer. The dark test also guards
// against reintroducing bright PLAY text, static bars, or lifted gray blacks.
let dark = CIImage(color: CIColor(red: 0.08, green: 0.08, blue: 0.08)).cropped(to: bounds)
let darkPixels = pixels(VHSEffect().apply(to: dark, time: 4.2))
let redBlueDifferences = Set(stride(from: 0, to: darkPixels.count, by: 4).map {
    Int(darkPixels[$0]) - Int(darkPixels[$0 + 2])
})
precondition(redBlueDifferences.count > 4, "Low-light grain must contain independent color variation")
precondition(stride(from: 0, to: darkPixels.count, by: 4).allSatisfy {
    darkPixels[$0] < 120 && darkPixels[$0 + 1] < 120 && darkPixels[$0 + 2] < 120
}, "Dark frames must not gain bright overlays or tracking bars")

// No pixel stretching: the 16:9 camera is center-cropped to 4:3.
for rectangle in [CGRect(x: 0, y: 0, width: 1280, height: 720),
                  CGRect(x: 40, y: 20, width: 360, height: 640),
                  CGRect(x: 0, y: 0, width: 1920, height: 1440)] {
    let source = input.clampedToExtent().cropped(to: rectangle)
    let framed = VHSEffect.framedInput(source)
    precondition(framed.extent.origin == .zero)
    precondition(abs(framed.extent.width / framed.extent.height - 4.0 / 3.0) < 0.001)
    precondition(framed.extent.width <= rectangle.width && framed.extent.height <= rectangle.height)
    let rendered = VHSEffect().apply(to: source, time: 1)
    precondition(rendered.extent == rectangle)
    precondition(context.createCGImage(rendered, from: rectangle) != nil)
}

// A fresh temporal frame may blend with its immediate predecessor, but a
// return from another mode must not retain an old exposure trail.
let temporal = VHSEffect()
_ = pixels(temporal.apply(to: input, time: 0))
_ = pixels(temporal.apply(to: dark, time: 1.0 / 30))
let resumed = pixels(temporal.apply(to: dark, time: 10))
let fresh = pixels(VHSEffect().apply(to: dark, time: 10))
precondition(resumed == fresh, "Pauses must reset the short exposure trail")
print("VHS smoke test passed: camcorder grade, animated color grain, black levels, 4:3 crop, opacity, and temporal reset.")
