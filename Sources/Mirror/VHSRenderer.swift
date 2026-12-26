import AVFoundation
import CoreImage

/// Capture and filtering run off the UI thread. Only one frame may be pending
/// presentation, so a busy UI drops frames instead of accumulating latency.
final class VHSRenderer: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let queue = DispatchQueue(label: "Mirror.video", qos: .userInitiated)
    var onFrame: ((CGImage) -> Void)?
    // Access only on `queue` after capture has started.
    var isEnabled = true
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let presentationSlot = DispatchSemaphore(value: 1)
    private var lastFrameTime = -Double.infinity
    private let effect = VHSEffect()

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        // Allow timestamp rounding at nominal 30 fps without dropping every
        // other frame; higher-rate cameras still get throttled.
        guard time.isFinite, time - lastFrameTime >= (1.0 / 30.0) - 0.001,
              presentationSlot.wait(timeout: .now()) == .success else { return }
        lastFrameTime = time

        autoreleasepool {
            guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
                presentationSlot.signal()
                return
            }
            let input = CIImage(cvPixelBuffer: buffer)
            let bounds = input.extent
            // Explicit mirroring works consistently for built-in and USB cameras.
            let mirrored = input.transformed(by: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: bounds.width, ty: 0))
            let image = isEnabled ? effect.apply(to: mirrored, time: time) : mirrored
            guard let frame = context.createCGImage(image, from: bounds) else {
                presentationSlot.signal()
                return
            }
            DispatchQueue.main.async { [weak self, presentationSlot] in
                defer { presentationSlot.signal() }
                self?.onFrame?(frame)
            }
        }
    }
}

/// Built-in Core Image filters keep the effect GPU-backed without custom shaders.
struct VHSEffect {
    private let scanlines: CIImage = {
        let pixels = Data([
            0, 0, 0, 32,
            0, 0, 0, 6,
            0, 0, 0, 0,
            0, 0, 0, 0
        ])
        return CIImage(bitmapData: pixels, bytesPerRow: 4,
                       size: CGSize(width: 1, height: 4), format: .RGBA8,
                       colorSpace: CGColorSpaceCreateDeviceRGB())
            .applyingFilter("CIAffineTile")
    }()

    func apply(to input: CIImage, time: Double) -> CIImage {
        let bounds = input.extent
        let scale = bounds.width / 960
        let softened = input.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 0.65 * scale])
            .applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 0.72,
                kCIInputContrastKey: 1.08,
                kCIInputBrightnessKey: 0.025
            ])
        let bleed = (2.2 + sin(time * 1.7) * 0.65) * scale
        func channel(_ vector: CIVector, shift: CGFloat) -> CIImage {
            softened.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: vector.x, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: vector.y, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: vector.z, w: 0)
            ]).transformed(by: CGAffineTransform(translationX: shift, y: 0))
        }
        let red = channel(CIVector(x: 1, y: 0, z: 0), shift: bleed)
        let green = channel(CIVector(x: 0, y: 1, z: 0), shift: 0)
        let blue = channel(CIVector(x: 0, y: 0, z: 1), shift: -bleed)
        var image = red.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: green])
            .applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: blue])
            .cropped(to: bounds)

        // Translate the noise texture each frame for animated analog grain.
        if let noise = CIFilter(name: "CIRandomGenerator")?.outputImage {
            let grain = noise.transformed(by: CGAffineTransform(
                translationX: CGFloat((time * 913).truncatingRemainder(dividingBy: 4096)),
                y: CGFloat((time * 577).truncatingRemainder(dividingBy: 4096))))
                .cropped(to: bounds)
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 0.299, y: 0.587, z: 0.114, w: 0),
                    "inputGVector": CIVector(x: 0.299, y: 0.587, z: 0.114, w: 0),
                    "inputBVector": CIVector(x: 0.299, y: 0.587, z: 0.114, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                    "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0.11)
                ])
            image = grain.composited(over: image)
        }
        return scanlines.cropped(to: bounds).composited(over: image)
            .applyingFilter("CIVignette", parameters: [
                kCIInputIntensityKey: 0.45,
                kCIInputRadiusKey: bounds.width * 0.65
            ])
            .cropped(to: bounds)
    }
}
