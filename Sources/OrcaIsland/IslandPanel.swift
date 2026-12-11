import AppKit
import SwiftUI
import Combine
import Carbon.HIToolbox
import OrcaCore

/// A panel that can take keyboard focus without activating the app, so the arrow keys work while another app stays in front.
private final class KeyPanel: NSPanel { override var canBecomeKey: Bool { true } }

/// A click on an inactive Island is intentional, not merely a request to focus the app.
private final class IslandHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor final class IslandPanel: NSObject {
    private let panel = KeyPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let store: Store
    private var cancellable: AnyCancellable?
    private var observers: [NSObjectProtocol] = []
    private var expanded = false
    private var selected: Feed?
    private var clickMonitor: Any?
    private var keyMonitor: Any?

    init(store: Store) {
        self.store = store
        super.init()
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        cancellable = store.$notch.combineLatest(store.$screenName).combineLatest(store.$barScale).combineLatest(store.$barWidth).combineLatest(store.$barHeight).sink { [weak self] _ in
            Task { @MainActor in self?.layout() }
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.layout() }
        })
        // The panel never takes focus, so a click anywhere else only reaches us as a global event: fold the island.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            let location = NSEvent.mouseLocation
            Task { @MainActor in
                guard let self, self.expanded, !self.panel.frame.contains(location) else { return }
                self.collapse()
            }
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.expanded, self.store.keyboardActive, self.panel.isKeyWindow,
                  let key = Keyboard.Key(keyCode: event.keyCode) else { return event }
            if self.store.closeRequest != nil {
                if key == .escape { self.store.cancelClose(); return nil }
                return event
            }
            self.handle(key)
            return nil
        }
        // shortcut: fixed ⌘⇧O (kVK_ANSI_O, command+shift); make it a setting if it clashes with another app.
        Hotkey.register(keyCode: 31, modifiers: Int(cmdKey | shiftKey)) { [weak self] in self?.toggleFromKeyboard() }
        layout()
    }

    private func collapse() {
        store.cancelClose()
        expanded = false
        store.keyboardActive = false
        layout()
    }

    private func toggleFromKeyboard() {
        guard store.notch, panel.isVisible else { return }
        if expanded && store.keyboardActive { return collapse() }
        store.cancelClose()
        store.keyboard = Keyboard.opening(counts: store.keyCounts)
        store.keyboardActive = true
        selected = store.keyboard.feed
        expanded = true
        layout()
    }

    private func handle(_ key: Keyboard.Key) {
        var keyboard = store.keyboard
        let action = keyboard.press(key, counts: store.keyCounts)
        store.keyboard = keyboard
        switch action {
        case .collapse: collapse()
        case .open: store.perform(action); collapse()
        case .dismiss: store.perform(action)
        case .none: break
        }
        if expanded && selected != keyboard.feed { selected = keyboard.feed; layout() }
    }

    private func layout() {
        if !store.notch { expanded = false; store.cancelClose() }
        let screens = NSScreen.screens
        let preferred = ScreenChoice.index(of: screens.map { ScreenInfo(name: $0.localizedName, hasNotch: $0.safeAreaInsets.top > 0) }, chosen: store.screenName).map { screens[$0] }
        guard store.notch, let screen = preferred else {
            panel.orderOut(nil)
            return
        }
        var notch: CGRect?
        if screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            notch = CGRect(x: left.maxX, y: screen.frame.maxY - screen.safeAreaInsets.top,
                           width: right.minX - left.maxX, height: screen.safeAreaInsets.top)
        }
        let geometry = IslandGeometry(screen: screen.frame, visible: screen.visibleFrame, notch: notch, expanded: expanded, chips: Feed.allCases.count, scale: store.barScale, widthFactor: store.barWidth, heightFactor: store.barHeight)
        let view = IslandView(store: store, expanded: expanded, feed: selected, geometry: geometry) { [weak self] feed in
            guard let self else { return }
            // A chip opens what was notified for it; clicking it again folds. nil = the whole list (right wing).
            if self.expanded && self.selected == feed { return self.collapse() }
            self.store.cancelClose()
            self.expanded = true
            self.selected = feed
            // A chip click also hands the keyboard over: arrows then walk that feed.
            self.store.keyboardActive = feed != nil
            if let feed { self.store.keyboard = Keyboard(feed: feed) }
            self.layout()
        }
        let hosting = IslandHostingView(rootView: view)
        hosting.safeAreaRegions = []
        panel.contentView = hosting
        panel.setFrame(geometry.frame, display: true)
        panel.orderFrontRegardless()
        if expanded && store.keyboardActive { panel.makeKey() }
    }
}

private struct IslandView: View {
    @ObservedObject var store: Store
    let expanded: Bool
    let feed: Feed?
    let geometry: IslandGeometry
    let toggle: (Feed?) -> Void
    private var scale: CGFloat { store.barScale }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(Feed.allCases, id: \.self) { feed in
                        Button { toggle(feed) } label: { chip(feed).frame(height: geometry.headerHeight).contentShape(Rectangle()) }
                            .buttonStyle(.plain).accessibilityLabel(feed.rawValue)
                    }
                }.frame(width: geometry.wing)
                Button { toggle(nil) } label: { Color.clear.frame(width: geometry.centerWidth).contentShape(Rectangle()) }.buttonStyle(.plain)
                Button { toggle(nil) } label: { HStack(spacing: 12 * scale) {
                    indicators(UnreadEvents.ordinaryAgents(in: store.agents, unread: store.unread))
                    if store.pending > 0 { UnreadBadge(count: store.pending, scale: scale) }
                }.frame(width: geometry.wing).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("\(expanded ? "Replier" : "Déployer") Orca Island, \(store.pending) non lues")
            }
            .frame(height: geometry.headerHeight)
            .frame(maxWidth: .infinity)
            // Cover the display pixels exposed by the hardware notch’s rounded corners.
            .background(.black, in: .rect(bottomLeadingRadius: expanded ? 0 : 16,
                                          bottomTrailingRadius: expanded ? 0 : 16))
            if expanded {
                AgentList(store: store, feed: feed)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            if expanded {
                Color(red: 0.067, green: 0.067, blue: 0.067)
                    .clipShape(.rect(bottomLeadingRadius: 19, bottomTrailingRadius: 19))
            }
        }
        .preferredColorScheme(.dark)
    }
    private var agentSymbol: String {
        switch leadKind(of: store.agents) {
        case .claude: "asterisk"
        case .codex: "terminal.fill"
        default: "sparkles"
        }
    }
    /// One chip per category: what needs me there, so agents, Slack and GitHub stay apart in the bar.
    @ViewBuilder func chip(_ feed: Feed) -> some View {
        switch feed {
        case .agents: indicators(store.agents.filter { $0.state.needsPerson || $0.state == .error }, symbol: agentSymbol)
        case .slack: inboxChip(.slack, symbol: "number")
        case .github: inboxChip(.github, symbol: "arrow.triangle.pull")
        }
    }
    func inboxChip(_ feed: Feed, symbol: String) -> some View {
        let count = store.items(feed).count
        return HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 13 * scale)).foregroundStyle(count > 0 ? AgentState.attention.color : .gray)
            Text("\(count)").font(.system(size: 15 * scale, weight: .semibold, design: .monospaced)).foregroundStyle(.white)
        }.frame(width: geometry.chipWidth).accessibilityLabel("\(count) \(feed.rawValue)")
    }
    func indicators(_ matching: [Agent], symbol: String? = nil) -> some View {
        let priority: [AgentState] = [.needsApproval, .needsInput, .attention, .error, .completed, .working, .idle, .unknown]
        let color = priority.first(where: { state in matching.contains(where: { $0.state == state }) })?.color ?? .gray
        return HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 13 * scale)).foregroundStyle(color) }
            else { Circle().fill(color).frame(width: 10 * scale, height: 10 * scale) }
            Text("\(matching.count)").font(.system(size: 15 * scale, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
        }.frame(width: symbol == nil ? nil : geometry.chipWidth)
        .accessibilityLabel("\(matching.count) agents")
    }
}

/// Only the dot pulses: the number stays legible, including during the animation.
private struct UnreadBadge: View {
    let count: Int
    let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        HStack(spacing: 4 * scale) {
            Image(systemName: "circle.fill")
                .font(.system(size: 10 * scale))
                .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
            Text("\(count)").font(.system(size: 15 * scale, weight: .semibold, design: .monospaced))
        }
        .foregroundStyle(.orange)
        .accessibilityLabel("\(count) conversations non lues")
    }
}
