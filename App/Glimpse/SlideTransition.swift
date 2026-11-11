import SwiftUI

/// How one slide gives way to the next.
enum SlideTransition: String, CaseIterable, Identifiable {
    case none
    case fade
    case slide
    case zoom
    case blur
    /// Cross-fade, with each image slowly zooming in while it is shown.
    case kenBurns
    /// A different effect for every slide.
    case random

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return "None"
        case .fade: return "Fade"
        case .slide: return "Slide"
        case .zoom: return "Zoom"
        case .blur: return "Blur"
        case .kenBurns: return "Ken Burns"
        case .random: return "Random"
        }
    }

    /// The effects `random` picks from.
    static let randomChoices: [SlideTransition] = [.fade, .slide, .zoom, .blur]

    /// The effect to use for the next change: itself, or a pick for `random`.
    func resolved() -> SlideTransition {
        self == .random ? (Self.randomChoices.randomElement() ?? .fade) : self
    }

    var transition: AnyTransition {
        switch self {
        case .none:
            return .identity
        case .fade, .kenBurns, .random:
            return .opacity
        case .slide:
            return .asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading))
        case .zoom:
            return .asymmetric(
                insertion: .scale(scale: 1.25).combined(with: .opacity),
                removal: .scale(scale: 0.8).combined(with: .opacity)
            )
        case .blur:
            return .modifier(
                active: BlurFade(radius: 40, opacity: 0),
                identity: BlurFade(radius: 0, opacity: 1)
            )
        }
    }

    /// Nil changes slides instantly.
    var animation: Animation? {
        switch self {
        case .none: return nil
        case .slide: return .easeInOut(duration: 0.7)
        case .kenBurns: return .easeInOut(duration: 1.2)
        default: return .easeInOut(duration: 0.8)
        }
    }
}

private struct BlurFade: ViewModifier {
    let radius: CGFloat
    let opacity: Double

    func body(content: Content) -> some View {
        content
            .blur(radius: radius)
            .opacity(opacity)
    }
}
