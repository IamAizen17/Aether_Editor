import Foundation

enum TimelineEffectCategory: String, CaseIterable, Identifiable, Hashable {
    case blurAndSharpen = "Blur & Sharpen"
    case colorAndLight = "Color & Light"
    case distortion = "Distortion"
    case stylize = "Stylize"
    case keying = "Keying"
    case temporal = "Temporal"
    case utility = "Utility"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .blurAndSharpen: return "drop.halffull"
        case .colorCorrection: return "sun.max"
        case .distortion: return "waveform.path"
        case .stylize: return "sparkles"
        case .keying: return "person.crop.rectangle"
        case .temporal: return "clock.arrow.circlepath"
        case .utility: return "wrench.and.screwdriver"
        }
    }

    var description: String {
        switch self {
        case .blurAndSharpen: return "Focus, soften and sharpen image detail."
        case .colorCorrection: return "Adjust tone, colour, exposure and light."
        case .distortion: return "Warp pixels and transform image geometry."
        case .stylize: return "Create graphic and artistic treatments."
        case .keying: return "Isolate subjects and remove backgrounds."
        case .temporal: return "Process multiple frames for retiming and motion effects."
        case .utility: return "General-purpose image processing tools."
        }
    }
}

enum TimelineEffectCatalog {
    static var availableCategories: [TimelineEffectCategory] {
        TimelineEffectCategory.allCases.filter { category in
            TimelineEffectKind.allCases.contains { $0.categoryGroup == category }
        }
    }

    static func effects(in category: TimelineEffectCategory) -> [TimelineEffectKind] {
        TimelineEffectKind.allCases.filter { $0.categoryGroup == category }
    }
}
