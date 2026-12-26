import Foundation
import CoreImage

let bounds = CGRect(x: 0, y: 0, width: 1280, height: 720)
let viewport = CGSize(width: 960, height: 600)
let face = CGRect(x: 0.55, y: 0.48, width: 0.18, height: 0.26)
let full = PortraitComposition.fullFrame(in: bounds, viewport: viewport)
var composition = PortraitComposition()
var previous = composition.crop(in: bounds, viewport: viewport, face: face, time: 0)
precondition(previous == full, "Start unzoomed rather than snapping to a face")
for index in 1...90 {
    let crop = composition.crop(in: bounds, viewport: viewport, face: face, time: Double(index) / 30)
    precondition(bounds.insetBy(dx: -0.001, dy: -0.001).contains(crop))
    precondition(abs(crop.width / crop.height - 1.6) < 0.001)
    precondition(abs(crop.height - previous.height) < 25, "Zoom must ease between frames")
    previous = crop
}
let portrait = previous
precondition(portrait.height < full.height * 0.75, "Portrait should make the face noticeably larger")
precondition(portrait.height >= bounds.height / 2.5, "Avoid excessive digital zoom")
let facePixels = CGRect(x: face.minX * bounds.width, y: face.minY * bounds.height,
                        width: face.width * bounds.width, height: face.height * bounds.height)
precondition(portrait.contains(facePixels), "Keep the whole face in the crop")
precondition(facePixels.midY > portrait.midY, "Leave shoulder room below the face")
let missed = composition.crop(in: bounds, viewport: viewport, face: nil, time: 3.2)
precondition(abs(missed.height - portrait.height) < 1, "A missed detection must not zoom out")
for index in 97...240 {
    previous = composition.crop(in: bounds, viewport: viewport, face: nil, time: Double(index) / 30)
}
precondition(previous.height > full.height * 0.98, "Eventually ease back out when no face is found")

// Resizing must match the new aspect immediately, even during interpolation.
for size in [CGSize(width: 360, height: 720), CGSize(width: 1200, height: 300)] {
    let crop = composition.crop(in: bounds, viewport: size, face: face, time: 8.1)
    precondition(bounds.insetBy(dx: -0.001, dy: -0.001).contains(crop))
    precondition(abs(crop.width / crop.height - size.width / size.height) < 0.001)
}
for face in [CGRect(x: 0, y: 0, width: 0.2, height: 0.25),
             CGRect(x: 0.8, y: 0.75, width: 0.2, height: 0.25)] {
    var edge = PortraitComposition()
    for index in 0...120 {
        let crop = edge.crop(in: bounds, viewport: viewport, face: face, time: Double(index) / 30)
        precondition(bounds.insetBy(dx: -0.001, dy: -0.001).contains(crop), "Never sample beyond the camera frame")
    }
}
let retina = PortraitFramer.outputSize(viewport: CGSize(width: 360, height: 300), backingScale: 2)
precondition(retina == CGSize(width: 720, height: 600))
let fullscreen = PortraitFramer.outputSize(viewport: CGSize(width: 2560, height: 1440), backingScale: 2)
precondition(fullscreen.width <= 1280 && fullscreen.height <= 1280)
print("Portrait smoke test passed: crop, shoulder room, smoothing, face loss, resize, edges, and Retina sizing.")
