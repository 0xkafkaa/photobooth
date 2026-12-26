import CoreText

/// These are visual density ramps, not words or generated Chinese sentences.
/// All entries are single BMP scalars, matching Core Text's UTF-16 ranges.
enum CharacterStyle: String, CaseIterable {
    case symbols, chinese

    var title: String {
        switch self {
        case .symbols: return "Symbols — 0 / $"
        case .chinese: return "Chinese — 一 / 木 / 森"
        }
    }

    var ramp: [Character] {
        switch self {
        case .symbols: return Array("  .:1100000$$$$")
        // Ideographic spaces have the same advance as the Chinese characters.
        case .chinese: return Array("　　一二十工王木林森")
        }
    }

    var cellPoints: CGFloat { self == .chinese ? 12 : 9 }
    var rowAspect: CGFloat { self == .chinese ? 1.22 : 1.42 }
    var next: Self { self == .symbols ? .chinese : .symbols }

    func font(cellWidth: CGFloat) -> CTFont {
        switch self {
        case .symbols:
            return CTFontCreateWithName("Menlo-Regular" as CFString, cellWidth * 0.76 / 0.60205, nil)
        case .chinese:
            let font = CTFontCreateWithName("PingFangSC-Regular" as CFString, cellWidth * 0.88, nil)
            // Ask Core Text for a CJK fallback if the named font isn't present.
            return CTFontCreateForString(font, "一木森" as CFString, CFRange(location: 0, length: 3))
        }
    }

    func kerning(cellWidth: CGFloat) -> CGFloat {
        cellWidth * (self == .chinese ? 0.12 : 0.24)
    }
}
