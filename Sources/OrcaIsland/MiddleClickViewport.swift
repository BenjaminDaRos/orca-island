import AppKit
import SwiftUI
import OrcaCore

/// SwiftUI owns the hit testing for the two ordinary buttons. These preferences only describe
/// the locations of rows, in the scroll viewport's coordinate space, for the middle button.
struct AgentRowFrames: PreferenceKey {
    static let defaultValue: [MiddleClickRow] = []
    static func reduce(value: inout [MiddleClickRow], nextValue: () -> [MiddleClickRow]) {
        value.append(contentsOf: nextValue())
    }
}

enum AgentScrollSpace {
    static let name = "orca-agent-scroll-viewport"
}

/// A single passive coordinate reference per scroll view. It is explicitly excluded from SwiftUI
/// hit testing and never sees or intercepts left/right mouse events.
struct MiddleClickViewport: NSViewRepresentable {
    let rows: [MiddleClickRow]
    let enabled: Bool
    let action: (String) -> Void

    func makeNSView(context: Context) -> View { View() }
    func updateNSView(_ view: View, context: Context) {
        view.rows = rows
        view.enabled = enabled
        view.action = action
    }
    static func dismantleNSView(_ view: View, coordinator: ()) {
        view.stop()
    }

    final class View: NSView {
        var rows: [MiddleClickRow] = []
        var enabled = false
        var action: ((String) -> Void)?
        private var monitor: Any?
        private var press = MiddleClickPress()

        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            // Other mouse buttons only; the main click path is completely native SwiftUI.
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.otherMouseDown, .otherMouseUp]) { [weak self] event in
                guard let self else { return event }
                self.handle(event)
                // Middle-button observation is passive as well.
                return event
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            press = MiddleClickPress()
        }

        private func handle(_ event: NSEvent) {
            guard event.buttonNumber == 2, event.window === window else { return }
            let point = convert(event.locationInWindow, from: nil)
            let candidates = enabled && !isHiddenOrHasHiddenAncestor && window?.isVisible == true
                ? MiddleClickLayout.targets(at: point, viewport: bounds.intersection(visibleRect), rows: rows)
                : []
            if event.type == .otherMouseDown {
                press.begin(candidates: candidates, allowTarget: event.clickCount <= 1)
            } else {
                if let target = press.end(candidates: candidates) {
                    // Do not mutate a hosting view while AppKit is still dispatching the event.
                    let action = action
                    Task { @MainActor in action?(target) }
                }
            }
        }
    }
}
