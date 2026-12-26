import CoreImage
import Vision

/// Keeps the room from becoming a wall of characters behind the portrait.
/// Vision runs locally, at a lower rate than text rendering. If unavailable,
/// the renderer falls back to the full camera frame without blocking the UI.
final class SubjectIsolation {
    private let request: VNGeneratePersonSegmentationRequest = {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .balanced
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        return request
    }()
    private var mask: CIImage?
    private var lastUpdate = -Double.infinity
    private var frameSize = CGSize.zero

    func apply(to input: CIImage, time: Double) -> CIImage {
        if input.extent.size != frameSize {
            mask = nil
            lastUpdate = -Double.infinity
            frameSize = input.extent.size
        }
        if time - lastUpdate >= 0.1 {
            lastUpdate = time
            do {
                try VNImageRequestHandler(ciImage: input, options: [:]).perform([request])
                if let result = request.results?.first {
                    mask = CIImage(cvPixelBuffer: result.pixelBuffer)
                } else {
                    mask = nil
                }
            } catch {
                // Avoid expensive repeated attempts if Vision can't run here.
                mask = nil
                lastUpdate = time + 2
            }
        }
        guard let mask else { return input }
        let fitted = mask.transformed(by: CGAffineTransform(
            scaleX: input.extent.width / mask.extent.width,
            y: input.extent.height / mask.extent.height))
            .transformed(by: CGAffineTransform(translationX: input.extent.minX, y: input.extent.minY))
            .applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 1.3, kCIInputBrightnessKey: -0.08])
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 1.5])
        let black = CIImage(color: CIColor(red: 0, green: 0, blue: 0)).cropped(to: input.extent)
        return input.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: black,
            kCIInputMaskImageKey: fitted
        ]).cropped(to: input.extent)
    }
}
