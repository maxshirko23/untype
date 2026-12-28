import AppKit
import SwiftUI

final class FloatingHUDController {
    private var panel: NSPanel?
    private var hostingView: NSHostingView<AnyView>?

    @MainActor
    func bind(to state: AppState) {
        let contentView = FloatingHUDView(state: state)
        let hosting = NSHostingView(rootView: AnyView(contentView))
        hosting.frame = NSRect(x: 0, y: 0, width: 40, height: 40)

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 40, height: 40),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.contentView = hosting

        self.hostingView = hosting
        self.panel = panel
    }

    @MainActor
    func show() {
        guard let panel = panel else { return }
        positionBottomCenter(panel)
        panel.alphaValue = 1.0
        panel.orderFrontRegardless()
    }

    @MainActor
    func hide() {
        guard let panel = panel else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.16
            panel.animator().alphaValue = 0.0
        }, completionHandler: {
            panel.orderOut(nil)
        })
    }

    private func positionBottomCenter(_ panel: NSPanel) {
        let mouseLoc = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) }) ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return }

        let size: CGFloat = 40
        let x = frame.midX - size / 2
        let y = frame.minY + 22
        panel.setFrame(NSRect(x: x, y: y, width: size, height: size), display: true)
    }
}

struct FloatingHUDView: View {
    @ObservedObject var state: AppState

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: state.phase == .idle)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                switch state.phase {
                case .idle:
                    EmptyView()

                case .recording:
                    // Exact Floating Dot from Caret board: white ring, dark stroke, RED pulsing core inside
                    let voice = CGFloat(state.smoothedLevel)
                    let coreSize = 7.0 + voice * 4.5

                    Circle()
                        .fill(Color.white)
                        .frame(width: 22, height: 22)
                        .overlay(
                            Circle()
                                .stroke(Color(white: 0.12), lineWidth: 1.8)
                        )
                        .shadow(color: .black.opacity(0.22), radius: 6, x: 0, y: 2)

                    Circle()
                        .fill(Color(red: 0.988, green: 0.129, blue: 0.110))
                        .frame(width: coreSize, height: coreSize)

                case .transcribing:
                    let angle = (t * 280.0).truncatingRemainder(dividingBy: 360.0)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 22, height: 22)
                        .overlay(
                            Circle()
                                .stroke(Color(white: 0.80), lineWidth: 1.8)
                        )
                        .overlay(
                            Circle()
                                .trim(from: 0.0, to: 0.34)
                                .stroke(Color(white: 0.15), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                                .rotationEffect(.degrees(angle))
                        )
                        .shadow(color: .black.opacity(0.20), radius: 6, x: 0, y: 2)

                    Circle()
                        .fill(Color(white: 0.52))
                        .frame(width: 5.5, height: 5.5)

                case .done:
                    Circle()
                        .fill(Color(white: 0.08))
                        .frame(width: 22, height: 22)
                        .shadow(color: .black.opacity(0.24), radius: 6, x: 0, y: 2)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 6, height: 6)

                case .error:
                    Circle()
                        .fill(Color(red: 0.988, green: 0.129, blue: 0.110))
                        .frame(width: 22, height: 22)
                        .shadow(color: .black.opacity(0.24), radius: 6, x: 0, y: 2)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 6, height: 6)
                }
            }
            .frame(width: 40, height: 40)
            .transition(.scale(scale: 0.65).combined(with: .opacity))
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: state.phase)
        }
    }
}
