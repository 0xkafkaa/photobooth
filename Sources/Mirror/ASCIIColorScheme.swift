import CoreGraphics

/// Every scheme uses the same lighting values and geometry; only emitted ink
/// colors change. Reference preserves the original user-approved heat ramp.
enum ASCIIColorScheme: String, CaseIterable {
    case reference, aurora, ocean, sunset, synthwave, amber, monochrome

    var title: String {
        switch self {
        case .reference: return "Reference — Green / Yellow / Pink"
        case .aurora: return "Aurora — Teal / Mint / Lime"
        case .ocean: return "Ocean — Blue / Cyan / Ice"
        case .sunset: return "Sunset — Rose / Coral / Gold"
        case .synthwave: return "Synthwave — Violet / Magenta / Cyan"
        case .amber: return "Amber — Warm Phosphor"
        case .monochrome: return "Monochrome — Silver / White"
        }
    }

    var next: Self {
        let schemes = Self.allCases
        let index = schemes.firstIndex(of: self) ?? 0
        return schemes[(index + 1) % schemes.count]
    }

    var colors: [CGColor] {
        let stops: [(Double, UInt32)]
        switch self {
        case .reference:
            // Exact RGB values and stop positions from the approved effect.
            let original: [(Double, [Double])] = [
                (0, [0.10, 0.23, 0.21]), (0.20, [0.22, 0.48, 0.35]),
                (0.43, [0.49, 0.73, 0.32]), (0.65, [0.84, 0.91, 0.38]),
                (0.80, [1.0, 0.88, 0.50]), (1, [0.96, 0.38, 0.70])
            ]
            return interpolate(original)
        case .aurora:
            stops = [(0, 0x183B53), (0.25, 0x257C88), (0.5, 0x42D6A4), (0.75, 0xB7F079), (1, 0xF2FFE1)]
        case .ocean:
            stops = [(0, 0x152B5C), (0.25, 0x2356AC), (0.5, 0x278BDB), (0.75, 0x54DCEB), (1, 0xCEF9FF)]
        case .sunset:
            stops = [(0, 0x48223C), (0.25, 0x923860), (0.5, 0xE76163), (0.75, 0xFFAB60), (1, 0xFFE9A4)]
        case .synthwave:
            stops = [(0, 0x28225C), (0.25, 0x6442BE), (0.5, 0xCB49CA), (0.75, 0xFF7BD9), (1, 0xB4F5FF)]
        case .amber:
            stops = [(0, 0x3D2310), (0.25, 0x91551C), (0.5, 0xDE992D), (0.75, 0xFFD370), (1, 0xFFF3CC)]
        case .monochrome:
            stops = [(0, 0x23272B), (0.25, 0x616B72), (0.5, 0xA6B1B7), (0.75, 0xE0E7EA), (1, 0xFFFFFF)]
        }
        return interpolate(stops.map { position, hex in
            (position, [Double((hex >> 16) & 255) / 255,
                        Double((hex >> 8) & 255) / 255,
                        Double(hex & 255) / 255])
        })
    }

    private func interpolate(_ stops: [(Double, [Double])]) -> [CGColor] {
        (0..<48).map { level in
            let value = Double(level) / 47
            let upper = stops.firstIndex(where: { $0.0 >= value }) ?? (stops.count - 1)
            let lower = max(0, upper - 1)
            let t = (value - stops[lower].0) / max(0.001, stops[upper].0 - stops[lower].0)
            let rgb = (0..<3).map { stops[lower].1[$0] * (1 - t) + stops[upper].1[$0] * t }
            return CGColor(red: rgb[0], green: rgb[1], blue: rgb[2], alpha: 1)
        }
    }
}
