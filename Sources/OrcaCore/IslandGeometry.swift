import Foundation
import CoreGraphics

public struct IslandGeometry {
    public let frame: CGRect
    public let centerWidth: CGFloat
    public let headerHeight: CGFloat
    /// Width of each side of the bar around the notch: one chip per category on the left, mirrored on the right.
    public let wing: CGFloat

    public init(screen: CGRect, visible: CGRect, notch: CGRect?, expanded: Bool, chips: Int = 1) {
        wing = max(86, CGFloat(chips) * 60 + 4)
        centerWidth = notch?.width ?? 32
        headerHeight = notch?.height ?? max(32, screen.maxY - visible.maxY)
        let center = notch?.midX ?? screen.midX
        let top = screen.maxY
        let width = expanded ? max(440, centerWidth + 2 * wing) : centerWidth + 2 * wing
        let height = expanded ? min(530, screen.height - 60) : headerHeight
        frame = CGRect(x: center - width / 2, y: top - height, width: width, height: height)
    }
}

public struct ScreenInfo: Equatable, Sendable {
    public let name: String
    public let hasNotch: Bool
    public init(name: String, hasNotch: Bool) { self.name = name; self.hasNotch = hasNotch }
}

public enum ScreenChoice {
    /// The screen the island sits on: the one chosen by name, else (automatic, or the chosen screen is unplugged) the one with a notch, else the first.
    public static func index(of screens: [ScreenInfo], chosen: String) -> Int? {
        screens.firstIndex { !chosen.isEmpty && $0.name == chosen } ?? screens.firstIndex(where: \.hasNotch) ?? (screens.isEmpty ? nil : 0)
    }
}
