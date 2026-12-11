import AppKit
import SwiftUI

/// Observes the middle mouse button inside a row without intercepting its normal SwiftUI buttons.
struct MiddleClickArea: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> MonitorView { MonitorView() }
    func updateNSView(_ view: MonitorView, context: Context) { view.action = action }
    static func dismantleNSView(_ view: MonitorView, coordinator: ()) { view.stopMonitoring() }

    final class MonitorView: NSView {
        var action: (() -> Void)?
        private var monitor: Any?
        private var pressedInside = false

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopMonitoring()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.otherMouseDown, .otherMouseUp]) { [weak self] event in
                guard let self, event.buttonNumber == 2 else { return event }
                let inside = event.window === self.window && !self.isHiddenOrHasHiddenAncestor &&
                    self.visibleRect.contains(self.convert(event.locationInWindow, from: nil))
                if event.type == .otherMouseDown {
                    self.pressedInside = inside
                    return event
                }
                let clicked = self.pressedInside && inside
                self.pressedInside = false
                guard clicked else { return event }
                self.action?()
                return nil
            }
        }

        func stopMonitoring() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            pressedInside = false
        }
    }
}
