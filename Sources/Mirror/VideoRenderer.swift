import AVFoundation
import CoreImage

enum CameraEffect {
    case clean, vhs, ascii, cartoon
}

/// Filtering stays off the UI thread, with at most one frame awaiting display.
final class VideoRenderer: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let queue = DispatchQueue(label: "Mirror.video", qos: .userInitiated)
    var onFrame: ((CGImage) -> Void)?
    // Access only on `queue` after capture has started.
    var mode: CameraEffect = .ascii
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let presentationSlot = DispatchSemaphore(value: 1)
    private var lastFrameTime = -Double.infinity
    private var startTime: Double?
    private let effect = VHSEffect()
    private let cartoon = CartoonEffect()
    private let ascii = ASCIIEffect()
    private let subject = SubjectIsolation()
    private let portrait = PortraitFramer()
    private var viewport = CGSize(width: 960, height: 600)
    private var backingScale: CGFloat = 2

    func setViewport(size: CGSize, scale: CGFloat) {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0,
              scale.isFinite, scale > 0 else { return }
        viewport = size
        backingScale = scale
    }

    func setPortraitEnabled(_ enabled: Bool) {
        portrait.setEnabled(enabled)
    }

    func setCharacterStyle(_ style: CharacterStyle) {
        ascii.setCharacterStyle(style)
    }

    // Called on `queue`, just like all other renderer mutations.
    func setColorScheme(_ scheme: ASCIIColorScheme) {
        ascii.setColorScheme(scheme)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        // Tolerate nominal 30 fps timestamp rounding without halving frame rate.
        guard time.isFinite, time - lastFrameTime >= (1.0 / 30.0) - 0.001,
              presentationSlot.wait(timeout: .now()) == .success else { return }
        lastFrameTime = time
        if startTime == nil { startTime = time }

        autoreleasepool {
            guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
                presentationSlot.signal()
                return
            }
            let input = CIImage(cvPixelBuffer: buffer)
            let bounds = input.extent
            let mirrored = input.transformed(by: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: bounds.width, ty: 0))
            let rendered: CGImage?
            switch mode {
            case .ascii:
                let elapsed = time - (startTime ?? time)
                let crop = portrait.crop(for: mirrored, viewport: viewport, time: elapsed)
                let isolated = subject.apply(to: mirrored, time: elapsed)
                let size = PortraitFramer.outputSize(viewport: viewport, backingScale: backingScale)
                let scaleY = size.height / crop.height
                let framed = isolated.cropped(to: crop)
                    .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
                    .applyingFilter("CILanczosScaleTransform", parameters: [
                        kCIInputScaleKey: scaleY,
                        kCIInputAspectRatioKey: (size.width / crop.width) / scaleY
                    ])
                    .cropped(to: CGRect(origin: .zero, size: size))
                rendered = ascii.render(framed, context: context, displaySize: viewport)
            case .cartoon:
                rendered = context.createCGImage(cartoon.apply(to: mirrored), from: bounds)
            case .vhs:
                let framed = VHSEffect.framedInput(mirrored)
                let image = effect.apply(to: framed, time: time - (startTime ?? time))
                rendered = context.createCGImage(image, from: image.extent)
            case .clean:
                rendered = context.createCGImage(mirrored, from: bounds)
            }
            guard let frame = rendered else {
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
