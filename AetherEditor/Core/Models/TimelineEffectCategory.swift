import Foundation

enum TimelineEffectCategory: String, CaseIterable, Identifiable, Hashable {
    case blurAndSharpen = "Blur & Sharpen"
    case channel = "Channel"
    case colorCorrection = "Color Correction"
    case distort = "Distort"
    case generate = "Generate"
    case keying = "Keying"
    case matte = "Matte"
    case noiseAndGrain = "Noise & Grain"
    case perspective = "Perspective"
    case simulation = "Simulation"
    case stylize = "Stylize"
    case time = "Time"
    case transition = "Transition"
    case utility = "Utility"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .blurAndSharpen: return "drop.halffull"
        case .channel: return "circle.lefthalf.filled"
        case .colorCorrection: return "slider.horizontal.3"
        case .distort: return "waveform.path"
        case .generate: return "sparkles.rectangle.stack"
        case .keying: return "person.crop.rectangle"
        case .matte: return "square.dashed"
        case .noiseAndGrain: return "circle.dotted"
        case .perspective: return "cube.transparent"
        case .simulation: return "water.waves"
        case .stylize: return "sparkles"
        case .time: return "clock"
        case .transition: return "arrow.left.arrow.right"
        case .utility: return "wrench.and.screwdriver"
        }
    }
    var description: String {
        switch self {
        case .blurAndSharpen: return "Soften, sharpen and control image focus."
        case .channel: return "Process individual colour channels and alpha."
        case .colorCorrection: return "Correct exposure, colour balance, hue and saturation."
        case .distort: return "Warp, displace and transform image geometry."
        case .generate: return "Generate gradients, patterns and synthetic imagery."
        case .keying: return "Isolate subjects and remove keyed backgrounds."
        case .matte: return "Create, expand and refine alpha or luminance mattes."
        case .noiseAndGrain: return "Add, remove and control image noise and grain."
        case .perspective: return "Adjust perspective, projection and 3D-like geometry."
        case .simulation: return "Create procedural physical and particle simulations."
        case .stylize: return "Apply graphic treatments, glows and edge styling."
        case .time: return "Process neighbouring frames and temporal motion."
        case .transition: return "Blend between visual states over time."
        case .utility: return "Expression controls and general-purpose processing."
        }
    }
}
enum TimelineEffectCatalog {
    static var availableCategories: [TimelineEffectCategory] {
        TimelineEffectCategory.allCases.filter { category in TimelineEffectKind.allCases.contains { $0.categoryGroup == category } }
    }
    static func effects(in category: TimelineEffectCategory) -> [TimelineEffectKind] {
        TimelineEffectKind.allCases.filter { $0.categoryGroup == category }
    }
}
