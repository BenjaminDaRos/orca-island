import AppKit
import SwiftUI
import OrcaCore

/// Marks the bounds of a row or its cross. A single monitor resolves clicks for all visible rows,
/// so overlapping/stale hosting views cannot each independently dispatch a destructive action.
struct CloseClickArea: NSViewRepresentable {
    let agentID: String
    let kind: ClosePointer.Kind
    let enabled: Bool
    let action: () -> Void

    func makeNSView(context: Context) -> Region { Region() }
    func updateNSView(_ view: Region, context: Context) {
        view.target = ClosePointer.Target(agentID: agentID, kind: kind)
        view.action = action
        view.enabled = enabled
    }
    static func dismantleNSView(_ view: Region, coordinator: ()) {
        CloseClickMonitor.shared.remove(view)
    }

    final class Region: NSView {
        var target: ClosePointer.Target?
        var action: (() -> Void)?
        var enabled = false
        var isViewport = false
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            CloseClickMonitor.shared.remove(self)
            if window != nil { CloseClickMonitor.shared.add(self) }
        }
        func contains(_ event: NSEvent) -> Bool {
            enabled && event.window === window && window?.isVisible == true && !isHiddenOrHasHiddenAncestor &&
                visibleRect.contains(convert(event.locationInWindow, from: nil))
        }
    }
}

/// Clip hit regions to the actual scroll viewport even when SwiftUI keeps offscreen rows hosted.
struct CloseViewport: NSViewRepresentable {
    func makeNSView(context: Context) -> CloseClickArea.Region {
        let view = CloseClickArea.Region()
        view.isViewport = true
        view.enabled = true
        return view
    }
    func updateNSView(_ view: CloseClickArea.Region, context: Context) {}
    static func dismantleNSView(_ view: CloseClickArea.Region, coordinator: ()) {
        CloseClickMonitor.shared.remove(view)
    }
}

@MainActor final class CloseClickMonitor {
    static let shared = CloseClickMonitor()
    private let regions = NSHashTable<CloseClickArea.Region>.weakObjects()
    private var monitor: Any?
    private var press = ClosePointer()
    var isCapturing: Bool { press.isCapturing && NSEvent.pressedMouseButtons & 0b101 != 0 }
    private weak var pressedWindow: NSWindow?

    func add(_ view: CloseClickArea.Region) {
        regions.add(view)
        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .otherMouseDown, .otherMouseUp]) { [weak self] event in
                guard let self else { return event }
                return self.handle(event)
            }
        }
    }
    func remove(_ view: CloseClickArea.Region) {
        regions.remove(view)
        if regions.allObjects.isEmpty {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            press = ClosePointer()
            pressedWindow = nil
        }
    }
    private func handle(_ event: NSEvent) -> NSEvent? {
        let kind: ClosePointer.Kind
        switch event.buttonNumber {
        case 0: kind = .cross
        case 2: kind = .row
        default: return event
        }
        let active = regions.allObjects.filter { $0.contains(event) }
        let inViewport = active.filter(\.isViewport).count == 1
        let hits = inViewport ? active.filter { $0.target?.kind == kind } : []
        let targets = hits.compactMap(\.target)
        if event.type == .leftMouseDown || event.type == .otherMouseDown {
            pressedWindow = event.window
            // Swallow only close-control presses; ordinary left clicks remain SwiftUI actions.
            return press.begin(kind: kind, candidates: targets, allowTarget: event.clickCount <= 1) ? nil : event
        }
        let sameWindow = pressedWindow === event.window
        let result = press.end(kind: kind, candidates: sameWindow ? targets : [])
        if result.consumed { pressedWindow = nil }
        if let target = result.target, hits.count == 1, hits[0].target == target {
            hits[0].action?()
        }
        return result.consumed ? nil : event
    }
}
