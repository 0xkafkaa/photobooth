import AVFoundation
import CoreImage
import CoreText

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
                let image = effect.apply(to: mirrored, time: time - (startTime ?? time))
                rendered = context.createCGImage(image, from: bounds)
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

/// Simulates the tape signal at low resolution, rather than putting grain over
/// a sharp HD picture. Built-in Core Image filters remain GPU-backed.
final class VHSEffect {
    private let scanlines: CIImage = {
        let pixels = Data([0, 0, 0, 52, 0, 0, 0, 0, 0, 0, 0, 12])
        return CIImage(bitmapData: pixels, bytesPerRow: 4,
                       size: CGSize(width: 1, height: 3), format: .RGBA8,
                       colorSpace: CGColorSpaceCreateDeviceRGB())
            .applyingFilter("CIAffineTile")
    }()
    private var cachedOSD: (second: Int, size: CGSize, image: CIImage)?

    func apply(to input: CIImage, time: Double, showOSD: Bool = true) -> CIImage {
        let original = input.extent
        let downscale = min(1, 640 / original.width)
        let bounds = CGRect(x: 0, y: 0, width: (original.width * downscale).rounded(),
                            height: (original.height * downscale).rounded())
        let small = input.transformed(by: CGAffineTransform(translationX: -original.minX, y: -original.minY))
            .transformed(by: CGAffineTransform(scaleX: bounds.width / original.width, y: bounds.height / original.height))
            .cropped(to: bounds)

        // VHS retains more luminance detail than color detail. Smear chroma
        // horizontally, then lay it over the sharper luminance signal.
        let luma = small.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
        let chroma = small.clampedToExtent()
            .applyingFilter("CIMotionBlur", parameters: [kCIInputRadiusKey: 5.5, kCIInputAngleKey: 0])
            .transformed(by: CGAffineTransform(translationX: 3.5 + sin(time * 2.1), y: 0))
        let colored = chroma.applyingFilter("CIColorBlendMode", parameters: [kCIInputBackgroundImageKey: luma])
            .applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 1.18,
                kCIInputContrastKey: 1.12,
                kCIInputBrightnessKey: 0.015
            ])
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0.98, y: 0.015, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 0.94, z: 0, w: 0),
                "inputBVector": CIVector(x: 0.025, y: 0, z: 0.88, w: 0),
                "inputBiasVector": CIVector(x: 0.035, y: 0.025, z: 0.045, w: 0)
            ])
            .clampedToExtent()

        // Uneven horizontal sync: adjacent bands wander independently.
        var image = colored.cropped(to: bounds)
        let stripHeight = bounds.height / 18
        for row in 0..<18 {
            let strip = CGRect(x: 0, y: CGFloat(row) * stripHeight,
                               width: bounds.width, height: stripHeight + 1).intersection(bounds)
            let shift = sin(time * 11 + Double(row) * 0.73) * 0.9
                + sin(time * 3.7 + Double(row) * 1.9) * 0.6
            image = colored.transformed(by: CGAffineTransform(translationX: shift, y: 0))
                .cropped(to: strip).composited(over: image)
        }

        let noise = CIFilter(name: "CIRandomGenerator")!.outputImage!
            .transformed(by: CGAffineTransform(scaleX: 2.5, y: 0.6))
            .transformed(by: CGAffineTransform(translationX: time * 713, y: time * 419))
        image = grain(noise, opacity: 0.18).cropped(to: bounds).composited(over: image)

        // The bottom of a VHS frame carries the head-switching disturbance.
        let bottom = CGRect(x: 0, y: 0, width: bounds.width, height: 9)
        let torn = image.clampedToExtent()
            .transformed(by: CGAffineTransform(translationX: 11 + sin(time * 23) * 9, y: 0))
            .cropped(to: bottom)
        image = torn.composited(over: image)
        image = grain(noise, opacity: 0.55).cropped(to: bottom).composited(over: image)

        // A short, rolling tracking fault every few seconds, not a constant
        // full-frame glitch that would hide the face.
        let phase = time.truncatingRemainder(dividingBy: 6)
        if phase > 3.8 && phase < 4.65 {
            let progress = (phase - 3.8) / 0.85
            let band = CGRect(x: 0, y: bounds.height * (1 - progress),
                              width: bounds.width, height: 12).intersection(bounds)
            let tracking = image.clampedToExtent()
                .transformed(by: CGAffineTransform(translationX: -22 + sin(time * 48) * 9, y: 0))
                .cropped(to: band)
            image = tracking.composited(over: image)
            image = grain(noise, opacity: 0.4).cropped(to: band).composited(over: image)
        }

        // Camcorder text is part of the picture, so it gets the same analog
        // scanlines and final softness. This is a display counter, not recording.
        if showOSD, let overlay = osd(size: bounds.size, second: max(0, Int(time))) {
            image = overlay.composited(over: image)
        }
        image = scanlines.cropped(to: bounds).composited(over: image)
            .applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: 0.65, kCIInputRadiusKey: bounds.width * 0.6])
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 0.32])
            .cropped(to: bounds)
        return image.transformed(by: CGAffineTransform(scaleX: original.width / bounds.width, y: original.height / bounds.height))
            .transformed(by: CGAffineTransform(translationX: original.minX, y: original.minY))
            .cropped(to: original)
    }

    private func grain(_ noise: CIImage, opacity: CGFloat) -> CIImage {
        noise.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 0.299, y: 0.587, z: 0.114, w: 0),
            "inputGVector": CIVector(x: 0.299, y: 0.587, z: 0.114, w: 0),
            "inputBVector": CIVector(x: 0.299, y: 0.587, z: 0.114, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: opacity)
        ])
    }

    private func osd(size: CGSize, second: Int) -> CIImage? {
        if let cached = cachedOSD, cached.second == second, cached.size == size { return cached.image }
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let font = CTFontCreateWithName("Menlo-Bold" as CFString, 20, nil)
        func draw(_ text: String, x: CGFloat, y: CGFloat) {
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.94, alpha: 1),
                NSAttributedString.Key(kCTKernAttributeName as String): 1.2
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
            context.setShadow(offset: CGSize(width: 1.5, height: -1.5), blur: 0, color: CGColor(gray: 0, alpha: 0.9))
            context.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(line, context)
        }
        // Center-safe margins keep the OSD visible in the default window crop.
        draw("PLAY ▶", x: 38, y: size.height - 46)
        draw("SP", x: 38, y: 30)
        let counter = String(format: "%02d:%02d:%02d", (second / 3600) % 100, (second / 60) % 60, second % 60)
        draw(counter, x: size.width - 158, y: 30)
        guard let bitmap = context.makeImage() else { return nil }
        let image = CIImage(cgImage: bitmap)
        cachedOSD = (second, size, image)
        return image
    }
}
