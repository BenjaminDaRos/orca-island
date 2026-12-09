import AppKit
import SwiftUI
import Combine
import OrcaCore

@MainActor final class IslandPanel: NSObject {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let store: Store
    private var cancellable: AnyCancellable?
    private var observers: [NSObjectProtocol] = []
    private var expanded = false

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
        cancellable = store.$notch.sink { [weak self] _ in
            Task { @MainActor in self?.layout() }
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.layout() }
        })
        layout()
    }

    private func layout() {
        guard store.notch, let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }),
              let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else {
            panel.orderOut(nil)
            return
        }
        let notchWidth = right.minX - left.maxX
        let top = screen.safeAreaInsets.top
        let width = expanded ? max(440, notchWidth + 116) : notchWidth + 116
        let height = expanded ? min(530, screen.frame.height - 60) : top
        let rect = NSRect(x: (left.maxX + right.minX - width) / 2, y: screen.frame.maxY - height, width: width, height: height)
        let view = IslandView(store: store, expanded: expanded, notchWidth: notchWidth, top: top) { [weak self] in
            guard let self else { return }
            self.expanded.toggle()
            self.layout()
        }
        let hosting = NSHostingView(rootView: view)
        hosting.safeAreaRegions = []
        panel.contentView = hosting
        panel.setFrame(rect, display: true)
        panel.orderFrontRegardless()
    }
}

private struct IslandView: View {
    @ObservedObject var store: Store
    let expanded: Bool
    let notchWidth: CGFloat
    let top: CGFloat
    let toggle: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 0) {
                    indicators([.needsInput, .needsApproval, .attention, .error])
                        .frame(height: top)
                        .background(.black, in: .rect(bottomLeadingRadius: expanded ? 0 : 16))
                    Spacer().frame(width: notchWidth)
                    indicators([.working, .completed, .idle, .unknown])
                        .frame(height: top)
                        .background(.black, in: .rect(bottomTrailingRadius: expanded ? 0 : 16))
                }
                .frame(height: top)
                .frame(maxWidth: .infinity)
                .background(alignment: .center) {
                    if expanded { Color.black }
                }
                .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(expanded ? "Replier Orca Island" : "Déployer Orca Island")
            if expanded {
                AgentList(store: store)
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
    func indicators(_ states: [AgentState]) -> some View {
        let matching = store.agents.filter { states.contains($0.state) }
        let priority: [AgentState] = [.needsApproval, .needsInput, .attention, .error, .completed, .working, .idle, .unknown]
        let color = priority.first(where: { state in matching.contains(where: { $0.state == state }) })?.color ?? .gray
        return HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text("\(matching.count)").font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.white)
            if matching.contains(where: { store.unread[$0.id] != nil }) {
                Circle().fill(.white).frame(width: 3, height: 3)
            }
        }.frame(width: 58)
        .accessibilityLabel("\(matching.count) agents")
    }
}
