import CoreImage

/// A local cel-shading filter, not a generative character redraw. Smooth the
/// camera's lighting into color bands and ink only the stronger contours.
struct CartoonEffect {
    func apply(to input: CIImage) -> CIImage {
        let original = input.extent
        let scale = min(1, 960 / original.width)
        let bounds = CGRect(x: 0, y: 0, width: original.width * scale, height: original.height * scale)
        let small = input.transformed(by: CGAffineTransform(translationX: -original.minX, y: -original.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let smooth = small.clampedToExtent()
            .applyingFilter("CINoiseReduction", parameters: ["inputNoiseLevel": 0.08, "inputSharpness": 0.25])
            .applyingFilter("CIMedianFilter")
            .applyingFilter("CINoiseReduction", parameters: ["inputNoiseLevel": 0.06, "inputSharpness": 0.15])
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 0.7])

        let colors = smooth.applyingFilter("CIColorControls", parameters: [
            kCIInputSaturationKey: 1.15,
            kCIInputContrastKey: 1.04,
            kCIInputBrightnessKey: 0.015
        ])
            .applyingFilter("CIColorPosterize", parameters: ["inputLevels": 6])

        // Work from smoothed luminance so pores, camera grain, and tiny color
        // changes don't become distracting scribbles across the face.
        // CILineOverlay emits black ink with a transparent background. Alpha
        // compositing keeps flat areas untouched instead of tinting the frame.
        let ink = smooth.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
            .applyingFilter("CILineOverlay", parameters: [
                "inputNRNoiseLevel": 0.03,
                "inputNRSharpness": 0.3,
                "inputEdgeIntensity": 1.5,
                "inputThreshold": 0.07,
                "inputContrast": 50
            ])

        return ink.composited(over: colors)
            .cropped(to: bounds)
            .transformed(by: CGAffineTransform(scaleX: 1 / scale, y: 1 / scale))
            .transformed(by: CGAffineTransform(translationX: original.minX, y: original.minY))
            .cropped(to: original)
    }
}
