import CoreImage

/// Camcorder treatment tuned to the supplied clip: soft optics, colored sensor
/// noise, cool shadows, warm/clipped highlights, and restrained color bleed.
/// No footage, audio, text overlays, or simulated tape damage are embedded.
final class VHSEffect {
    private let noise = CIFilter(name: "CIRandomGenerator")!.outputImage!
    private var previousBase: CIImage?
    private var previousTime = -Double.infinity

    /// Center-crop to the reference's 4:3 composition without stretching faces.
    static func framedInput(_ input: CIImage) -> CIImage {
        let source = input.extent
        let width = min(source.width, source.height * 4 / 3)
        let height = width * 3 / 4
        let crop = CGRect(x: source.midX - width / 2, y: source.midY - height / 2,
                          width: width, height: height)
        return input.cropped(to: crop)
            .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
    }

    func apply(to input: CIImage, time: Double) -> CIImage {
        let original = input.extent
        let scale = min(1, 720 / original.width)
        let bounds = CGRect(x: 0, y: 0, width: (original.width * scale).rounded(), height: (original.height * scale).rounded())
        let small = input.transformed(by: CGAffineTransform(translationX: -original.minX, y: -original.minY))
            .transformed(by: CGAffineTransform(scaleX: bounds.width / original.width, y: bounds.height / original.height))
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 0.55])

        // Subpixel color fringing, not the obvious RGB tearing of a broken tape.
        func channel(_ vector: CIVector, shift: CGFloat) -> CIImage {
            small.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: vector.x, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: vector.y, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: vector.z, w: 0)
            ]).transformed(by: CGAffineTransform(translationX: shift, y: 0))
        }
        let red = channel(CIVector(x: 1, y: 0, z: 0), shift: 0.65)
        let green = channel(CIVector(x: 0, y: 1, z: 0), shift: 0)
        let blue = channel(CIVector(x: 0, y: 0, z: 1), shift: -0.65)
        let fringed = red.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: green])
            .applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: blue])
        let chroma = fringed.applyingFilter("CIMotionBlur", parameters: [kCIInputRadiusKey: 1.4, kCIInputAngleKey: 0])
        let luma = small.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
        let currentBase = chroma.applyingFilter("CIColorBlendMode", parameters: [kCIInputBackgroundImageKey: luma])
            .applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 1.12, kCIInputContrastKey: 1.035, kCIInputBrightnessKey: -0.004
            ])
            .applyingFilter("CIToneCurve", parameters: [
                "inputPoint0": CIVector(x: 0, y: 0),
                "inputPoint1": CIVector(x: 0.20, y: 0.18),
                "inputPoint2": CIVector(x: 0.50, y: 0.49),
                "inputPoint3": CIVector(x: 0.80, y: 0.84),
                "inputPoint4": CIVector(x: 1, y: 1)
            ])
            .applyingFilter("CIColorPolynomial", parameters: [
                "inputRedCoefficients": CIVector(x: 0.0002, y: 1.03, z: 0.03, w: 0),
                "inputGreenCoefficients": CIVector(x: 0.0006, y: 1, z: -0.015, w: 0),
                "inputBlueCoefficients": CIVector(x: 0.002, y: 1.04, z: -0.065, w: 0)
            ])
            .cropped(to: bounds)

        // One prior *unblended* frame gives a short exposure trail without an
        // ever-growing feedback graph. Reset across pauses/resolution changes.
        var image = currentBase
        if let previous = previousBase, previous.extent == bounds,
           time > previousTime, time - previousTime < 0.12 {
            image = previous.applyingFilter("CIDissolveTransition", parameters: [
                kCIInputTargetImageKey: currentBase, kCIInputTimeKey: 0.86
            ])
        }
        previousBase = currentBase
        previousTime = time

        image = image.clampedToExtent()
            .applyingFilter("CIBloom", parameters: [kCIInputRadiusKey: 5, kCIInputIntensityKey: 0.14])
            .applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: sin(time * 2.8) * 0.025])
            .cropped(to: bounds)
        let grain = noise.transformed(by: CGAffineTransform(
            translationX: (time * 937).truncatingRemainder(dividingBy: 4096),
            y: (time * 619).truncatingRemainder(dividingBy: 4096)))
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.75])
            .cropped(to: bounds)
        let noisy = grain.applyingFilter("CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: image])
        // Colored grain is more visible in shadows, as in the low-light shots.
        let strength = image.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: -0.24, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: -0.24, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: -0.24, w: 0),
                "inputBiasVector": CIVector(x: 0.36, y: 0.36, z: 0.36, w: 0)
            ])
        return noisy.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: image, kCIInputMaskImageKey: strength
            ])
            .applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: 0.18, kCIInputRadiusKey: bounds.width * 0.7])
            .cropped(to: bounds)
            .transformed(by: CGAffineTransform(scaleX: original.width / bounds.width, y: original.height / bounds.height))
            .transformed(by: CGAffineTransform(translationX: original.minX, y: original.minY))
            .cropped(to: original)
    }
}
