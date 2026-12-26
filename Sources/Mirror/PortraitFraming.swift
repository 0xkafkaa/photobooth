import CoreImage
import Vision

/// Pure geometry, independent of Vision, so crop bounds and smoothing can be
/// tested without a camera. Faces use Vision's normalized bottom-left origin.
struct PortraitComposition {
    private var lastFace: CGRect?
    private var lastSeen = -Double.infinity
    private var lastTime: Double?
    private var current: CGRect?
    private var sourceBounds = CGRect.zero

    static func fullFrame(in bounds: CGRect, viewport: CGSize) -> CGRect {
        let aspect = viewport.width / max(1, viewport.height)
        let height = min(bounds.height, bounds.width / max(0.01, aspect))
        let width = height * aspect
        return CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
    }

    mutating func crop(in bounds: CGRect, viewport: CGSize, face: CGRect?, time: Double) -> CGRect {
        if sourceBounds != bounds {
            self = PortraitComposition()
            sourceBounds = bounds
        }
        let full = Self.fullFrame(in: bounds, viewport: viewport)
        if let face, !face.isEmpty {
            lastFace = face
            lastSeen = time
        }
        var target = full
        // Brief missed detections shouldn't make the framing zoom out and in.
        if time - lastSeen < 1.5, let face = lastFace {
            let faceHeight = face.height * bounds.height
            let aspect = full.width / full.height
            let widthSafeHeight = face.width * bounds.width * 1.7 / aspect
            let height = min(full.height, max(bounds.height / 2.5, max(faceHeight * 2.3, widthSafeHeight)))
            target = Self.constrained(center: CGPoint(x: bounds.minX + face.midX * bounds.width,
                                                      y: bounds.minY + face.midY * bounds.height - faceHeight * 0.3),
                                      height: height, in: bounds, aspect: full.width / full.height)
        }
        let previous = current ?? full
        let dt = min(0.1, max(0, time - (lastTime ?? time)))
        let alpha = 1 - exp(-dt / 0.55)
        let height = previous.height + (target.height - previous.height) * alpha
        // Small head movements stay within a dead zone instead of making the
        // portrait constantly chase the face.
        let dx = target.midX - previous.midX
        let dy = target.midY - previous.midY
        let center = CGPoint(x: previous.midX + (abs(dx) > bounds.width * 0.012 ? dx * alpha : 0),
                             y: previous.midY + (abs(dy) > bounds.height * 0.012 ? dy * alpha : 0))
        let crop = Self.constrained(center: center, height: min(height, full.height),
                                    in: bounds, aspect: full.width / full.height)
        current = crop
        lastTime = time
        return crop
    }

    private static func constrained(center: CGPoint, height: CGFloat, in bounds: CGRect, aspect: CGFloat) -> CGRect {
        let width = height * aspect
        let x = min(max(center.x - width / 2, bounds.minX), bounds.maxX - width)
        let y = min(max(center.y - height / 2, bounds.minY), bounds.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

/// Face rectangles are detected locally at 5 Hz. The crop interpolates at the
/// video frame rate, using the original mirrored image before segmentation.
final class PortraitFramer {
    private let request = VNDetectFaceRectanglesRequest()
    private var lastDetection = -Double.infinity
    private var face: CGRect?
    private var composition = PortraitComposition()
    private var sourceSize = CGSize.zero
    private var enabled = true

    func setEnabled(_ enabled: Bool) {
        guard self.enabled != enabled else { return }
        self.enabled = enabled
        composition = PortraitComposition()
        face = nil
        lastDetection = -Double.infinity
    }

    func crop(for image: CIImage, viewport: CGSize, time: Double) -> CGRect {
        if image.extent.size != sourceSize {
            sourceSize = image.extent.size
            face = nil
            lastDetection = -Double.infinity
        }
        guard enabled else { return PortraitComposition.fullFrame(in: image.extent, viewport: viewport) }
        if time - lastDetection >= 0.2 {
            lastDetection = time
            do {
                try VNImageRequestHandler(ciImage: image, options: [:]).perform([request])
                face = request.results?.max { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height }?.boundingBox
            } catch {
                face = nil
                lastDetection = time + 1
            }
        }
        return composition.crop(in: image.extent, viewport: viewport, face: face, time: time)
    }

    static func outputSize(viewport: CGSize, backingScale: CGFloat) -> CGSize {
        // Retina text without rendering huge fullscreen bitmaps unnecessarily.
        let scale = min(max(1, backingScale), 1280 / max(viewport.width, viewport.height))
        return CGSize(width: max(1, (viewport.width * scale).rounded()),
                      height: max(1, (viewport.height * scale).rounded()))
    }
}
