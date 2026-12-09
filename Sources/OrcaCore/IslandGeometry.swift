import Foundation
import CoreGraphics

public struct IslandGeometry {
    public let frame: CGRect
    public let centerWidth: CGFloat
    public let headerHeight: CGFloat

    public init(screen: CGRect, visible: CGRect, notch: CGRect?, expanded: Bool) {
        centerWidth = notch?.width ?? 32
        headerHeight = notch?.height ?? max(24, screen.maxY - visible.maxY)
        let center = notch?.midX ?? screen.midX
        let top = screen.maxY
        let width = expanded ? max(440, centerWidth + 116) : centerWidth + 116
        let height = expanded ? min(530, screen.height - 60) : headerHeight
        frame = CGRect(x: center - width / 2, y: top - height, width: width, height: height)
    }
}
