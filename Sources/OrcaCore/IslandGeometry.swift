import Foundation
import CoreGraphics

public struct IslandGeometry {
    public let frame: CGRect
    public let centerWidth: CGFloat
    public let headerHeight: CGFloat
    public let attached: Bool

    public init(screen: CGRect, visible: CGRect, notch: CGRect?, expanded: Bool) {
        attached = notch != nil
        centerWidth = notch?.width ?? 32
        headerHeight = notch?.height ?? 32
        let center = notch?.midX ?? visible.midX
        let top = notch?.maxY ?? (visible.maxY - 8)
        let width = expanded ? max(440, centerWidth + 116) : centerWidth + 116
        let height = expanded ? min(530, screen.height - 60) : headerHeight
        frame = CGRect(x: center - width / 2, y: top - height, width: width, height: height)
    }
}
