import AppKit
import SwiftUI

// MARK: - Brand Asset Loader (Wordmark & R08 Seal from Bundle)

private enum BrandAssets {
    static func image(_ name: String) -> NSImage? {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("brand/\(name).png") else {
            return nil
        }
        return NSImage(contentsOf: url)
    }
}

// MARK: - Theme Palette (Exact Light & macOS Dark values from .pen)

private struct Palette {
    let isDark: Bool

    var bg: Color { isDark ? Color(red: 0.125, green: 0.125, blue: 0.133) : .white }                 // #202022 / #FFFFFF
    var railBg: Color { isDark ? Color(red: 0.098, green: 0.098, blue: 0.106) : Color(red: 0.961, green: 0.961, blue: 0.961) } // #19191B / #F5F5F5
    var ink: Color { isDark ? Color(red: 0.957, green: 0.957, blue: 0.961) : Color(red: 0.125, green: 0.125, blue: 0.125) }    // #F4F4F5 / #202020
    var secondary: Color { isDark ? Color(red: 0.58, green: 0.58, blue: 0.60) : Color(red: 0.447, green: 0.447, blue: 0.447) } // #727272
    var subtle: Color { isDark ? Color(red: 0.48, green: 0.48, blue: 0.50) : Color(red: 0.388, green: 0.388, blue: 0.388) }    // #636363
    var muted: Color { isDark ? Color(red: 0.44, green: 0.44, blue: 0.46) : Color(red: 0.502, green: 0.502, blue: 0.502) }     // #808080
    var hairline: Color { isDark ? Color(red: 0.19, green: 0.19, blue: 0.21) : Color(red: 0.918, green: 0.918, blue: 0.918) }  // #EAEAEA
    var strongHairline: Color { isDark ? Color(red: 0.22, green: 0.22, blue: 0.24) : Color(red: 0.863, green: 0.863, blue: 0.863) } // #DCDCDC
    var pillBg: Color { isDark ? Color(red: 0.18, green: 0.18, blue: 0.196) : Color(red: 0.941, green: 0.941, blue: 0.945) }   // #F0F0F1
    var highlightBg: Color { isDark ? Color(white: 1.0, opacity: 0.11) : Color(red: 0.937, green: 0.937, blue: 0.941) }        // #EFEFF0
    var railActiveBg: Color { isDark ? Color(red: 0.957, green: 0.957, blue: 0.961) : Color(red: 0.125, green: 0.125, blue: 0.125) }
    var railActiveIcon: Color { isDark ? Color(red: 0.10, green: 0.10, blue: 0.11) : .white }
    var railInactiveIcon: Color { isDark ? Color(red: 0.52, green: 0.52, blue: 0.55) : Color(red: 0.475, green: 0.475, blue: 0.475) }
    var red: Color { Color(red: 0.988, green: 0.129, blue: 0.110) } // #FC211C

    static func inter(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .light, .ultraLight, .thin: name = "Inter-Light"
        case .medium: name = "Inter-Medium"
        case .semibold: name = "Inter-SemiBold"
        case .bold, .heavy, .black: name = "Inter-Bold"
        default: name = "Inter-Regular"
        }
        return .custom(name, size: size)
    }

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

// MARK: - Wordmark (Real SVG-rendered PNG from design/brand/Untype-Wordmark.svg)

private struct UntypeWordmarkView: View {
    let p: Palette

    var body: some View {
        if let img = BrandAssets.image(p.isDark ? "Untype-Wordmark-Dark" : "Untype-Wordmark-Light") {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(height: 22)
        } else {
            HStack(spacing: 1.5) {
                Text("un")
                    .font(Palette.inter(17, weight: .medium))
                    .tracking(-0.7)
                    .foregroundColor(p.ink)
                Rectangle().fill(p.red).frame(width: 10, height: 1.6).offset(y: 1)
                Text("type")
                    .font(Palette.inter(17, weight: .medium))
                    .tracking(-0.7)
                    .foregroundColor(p.ink)
            }
        }
    }
}

// MARK: - Dictate Bars Icon (bottom-aligned bars matching tray & XY2x2)

private struct DictateBarsGlyph: View {
    let color: Color
    let isRecording: Bool

    var body: some View {
        let heights: [CGFloat] = isRecording ? [5, 11, 7, 10] : [3.8, 8.8, 12.2, 6.2]
        HStack(alignment: .bottom, spacing: 1.7) {
            ForEach(0..<4, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1.0)
                    .fill(color)
                    .frame(width: 2.1, height: heights[i])
            }
        }
        .frame(width: 14, height: 12.2, alignment: .bottom)
    }
}

// MARK: - Sculpted Graphite Keycap (Exact GLSL shader render)

private struct SculptedKeycapView: View {
    let cap: ShortcutKeyCap
    let width: CGFloat
    let height: CGFloat
    let position: CGFloat
    let compact: Bool

    var body: some View {
        if compact {
            let img = KeycapShaderRenderer.image(width: width, height: height, radius: 5.5, roll: 3.2, position: position)
            ZStack {
                Image(nsImage: img)
                    .resizable()
                    .frame(width: width, height: height)
                    .shadow(color: .black.opacity(0.28), radius: 2.5, x: 0, y: 1.8)
                Text(cap.compactLabel)
                    .font(Palette.inter(10.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.94))
            }
            .frame(width: width, height: height)
        } else {
            let img = KeycapShaderRenderer.image(width: width, height: height, radius: 12.0, roll: 9.2, position: position)
            ZStack {
                Image(nsImage: img)
                    .resizable()
                    .frame(width: width, height: height)
                    .shadow(color: .black.opacity(0.26), radius: 11, x: 0, y: 8)
                    .shadow(color: .black.opacity(0.18), radius: 3.5, x: 0, y: 2.5)

                // Corner grip 3-2-1 dots
                VStack(alignment: .trailing, spacing: 2.2) {
                    HStack(spacing: 2.2) {
                        Circle().fill(Color.white.opacity(0.24)).frame(width: 2.0, height: 2.0)
                        Circle().fill(Color.white.opacity(0.24)).frame(width: 2.0, height: 2.0)
                        Circle().fill(Color.white.opacity(0.24)).frame(width: 2.0, height: 2.0)
                    }
                    HStack(spacing: 2.2) {
                        Circle().fill(Color.white.opacity(0.20)).frame(width: 2.0, height: 2.0)
                        Circle().fill(Color.white.opacity(0.20)).frame(width: 2.0, height: 2.0)
                    }
                    HStack(spacing: 2.2) {
                        Circle().fill(Color.white.opacity(0.16)).frame(width: 2.0, height: 2.0)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.top, 14)
                .padding(.trailing, 14)

                // Legend
                VStack(alignment: .leading) {
                    Text(cap.symbol)
                        .font(Palette.inter(14, weight: .regular))
                        .foregroundColor(.white.opacity(0.92))
                    Spacer()
                    Text(cap.label)
                        .font(Palette.inter(12.2, weight: .regular))
                        .tracking(-0.2)
                        .foregroundColor(.white.opacity(0.88))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.top, 14)
                .padding(.bottom, 13.5)
                .padding(.horizontal, 14.5)
            }
            .frame(width: width, height: height)
        }
    }
}

// MARK: - Analog Voice Dial 07 (Exact proportions from TmNHM.png)

private struct VoiceDial07: View {
    let level: CGFloat
    let peak: CGFloat
    let p: Palette

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 230, size.height / 142)
            context.translateBy(x: size.width / 2, y: size.height / 2 + 56 * scale)
            context.scaleBy(x: scale, y: scale)

            func point(_ r: CGFloat, _ angle: CGFloat) -> CGPoint {
                let a = angle * .pi / 180
                return CGPoint(x: r * sin(a), y: -r * cos(a))
            }
            func mark(_ from: CGFloat, _ to: CGFloat, _ a: CGFloat, _ width: CGFloat, _ ink: Color) {
                var line = Path()
                line.move(to: point(from, a))
                line.addLine(to: point(to, a))
                context.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            func dot(_ pt: CGPoint, _ r: CGFloat, _ ink: Color) {
                context.fill(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: 2 * r, height: 2 * r)), with: .color(ink))
            }

            let clamped = min(1, max(0, level))
            let angle = 132 * clamped - 66
            let majorTickColor = p.isDark ? Color(white: 0.92) : Color(white: 0.14)
            let minorTickColor = p.isDark ? Color(white: 0.48) : Color(white: 0.62)
            let inactiveBarColor = p.isDark ? Color(white: 0.24) : Color(white: 0.91)
            let activeBarColor = p.isDark ? Color.white : Color(white: 0.08)

            // 27 outer ticks
            for i in 0..<27 {
                let major = i % 5 == 3
                let color = i >= 22 ? p.red : (major ? majorTickColor : minorTickColor)
                mark(108, major ? 115 : 111, -66 + 132 * CGFloat(i) / 26, major ? 1.25 : 0.85, color)
            }
            // 33 radial segments
            for i in 0..<33 {
                let a = CGFloat(i * 4 - 64)
                let ink: Color = a > angle ? inactiveBarColor : (i >= 28 ? p.red : activeBarColor)
                mark(72, 99, a, 2.95, ink)
            }
            // Peak dot
            let peakAngle = 132 * min(1, max(clamped, peak)) - 66
            dot(point(64, peakAngle), 2.1, activeBarColor)

            // Needle with red tip
            context.addFilter(.shadow(color: .black.opacity(p.isDark ? 0.55 : 0.22), radius: 1.5, x: 0.8, y: 1.5))
            mark(-3, 112, angle, 1.55, activeBarColor)
            mark(112, 119, angle, 1.85, p.red)
            dot(.zero, 4.6, activeBarColor)
            dot(.zero, 1.8, p.bg)
        }
    }
}

// MARK: - Setup Limb 09 (First Launch A-Z Scale)

private struct SetupLimb09: View {
    let p: Palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
    // Exact keyframe table from design/shaders/untype-limb-09.glsl:
    // spells UNTYPE · VOICE · HELLO · SPEAK · TEXT · TYPE
    private static let frames: [(t: Double, prev: Double, next: Double)] = [
        (0.000, 4, 20), (0.272, 20, 13), (0.514, 13, 19), (0.822, 19, 24), (1.085, 24, 15), (1.333, 15, 4),
        (2.073, 4, 21), (2.327, 21, 14), (2.584, 14, 8),  (2.893, 8, 2),   (3.139, 2, 4),
        (3.835, 4, 7),  (4.141, 7, 4),   (4.381, 4, 11),  (4.658, 11, 11), (4.958, 11, 14),
        (5.624, 14, 18),(5.911, 18, 15), (6.204, 15, 4),  (6.439, 4, 0),   (6.734, 0, 10),
        (7.448, 10, 19),(7.684, 19, 4),  (7.987, 4, 23),  (8.261, 23, 19),
        (8.932, 19, 19),(9.239, 19, 24), (9.503, 24, 15), (9.750, 15, 4)
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 1.55 : timeline.date.timeIntervalSinceReferenceDate
            let clock = t.truncatingRemainder(dividingBy: 10.490)
            let kf = Self.frames.last(where: { clock >= $0.t }) ?? Self.frames[0]
            let age = clock - kf.t
            let rawJump = (kf.next - kf.prev + 13.0).truncatingRemainder(dividingBy: 26.0)
            let jump = (rawJump < 0 ? rawJump + 26.0 : rawJump) - 13.0
            let dur = 0.085 + 0.009 * abs(jump)
            let u = min(1.0, max(0.0, age / dur))
            let smoothU = u * u * (3.0 - 2.0 * u)
            let v = kf.prev + jump * smoothU
            let kick = exp(-age * 11.0) * (sin(36.0 * age) * (0.055 * jump + 0.18) + 0.065 * sin(72.0 * age))
            let swing = kick + 0.016 * sin(28.0 * t) * exp(-age * 5.0)

            Canvas { context, size in
                let scale = size.width / 246.0
                let cx = size.width / 2
                let cy = size.height / 2 + 181.0 * scale

                func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
                    let c = min(1.0, max(0.0, (x - e0) / (e1 - e0)))
                    return c * c * (3.0 - 2.0 * c)
                }

                // Subtle arc at r = 193
                var arc = Path()
                arc.addArc(
                    center: CGPoint(x: cx, y: cy),
                    radius: 193.0 * scale,
                    startAngle: .degrees(-121),
                    endAngle: .degrees(-59),
                    clockwise: false
                )
                context.stroke(arc, with: .color(p.hairline), lineWidth: 1.0)

                let baseIdx = Int(floor(v))
                for offsetInt in -7...7 {
                    let idx = baseIdx + offsetInt
                    let delta = Double(idx) - v
                    let absDelta = abs(delta)
                    let fade = 1.0 - smoothstep(4.15, 6.15, absDelta)
                    if fade <= 0.01 { continue }

                    let focus = exp(-(delta * delta) / 0.4624)
                    let deg = delta * 4.5
                    let rad = deg * .pi / 180.0
                    let sinA = CGFloat(sin(rad))
                    let cosA = CGFloat(cos(rad))

                    // Major tick (r: 200 -> 210 + 6*focus)
                    let r1 = 200.0 * scale
                    let r2 = (210.0 + 6.0 * focus) * scale
                    var tick = Path()
                    tick.move(to: CGPoint(x: cx + r1 * sinA, y: cy - r1 * cosA))
                    tick.addLine(to: CGPoint(x: cx + r2 * sinA, y: cy - r2 * cosA))
                    let tickColor = focus > 0.55 ? p.red.opacity(fade) : p.ink.opacity(fade * (0.45 + 0.55 * focus))
                    context.stroke(tick, with: .color(tickColor), style: StrokeStyle(lineWidth: (0.9 + 0.9 * focus) * scale, lineCap: .round))

                    // Half-step minor tick
                    let subDelta = delta + 0.5
                    let subFade = 1.0 - smoothstep(4.15, 6.15, abs(subDelta))
                    if subFade > 0.01 {
                        let sRad = (subDelta * 4.5) * .pi / 180.0
                        let sSin = CGFloat(sin(sRad)), sCos = CGFloat(cos(sRad))
                        var sTick = Path()
                        sTick.move(to: CGPoint(x: cx + 200.0 * scale * sSin, y: cy - 200.0 * scale * sCos))
                        sTick.addLine(to: CGPoint(x: cx + 205.0 * scale * sSin, y: cy - 205.0 * scale * sCos))
                        context.stroke(sTick, with: .color(p.muted.opacity(subFade * 0.7)), lineWidth: 0.85 * scale)
                    }

                    // Letter at r = 231, size scales 14 -> 20 with focus
                    let letterIndex = ((idx % 26) + 26) % 26
                    let ch = String(Self.alphabet[letterIndex])
                    let pt = CGPoint(x: cx + 231.0 * scale * sinA, y: cy - 231.0 * scale * cosA)
                    let fontSize = (13.5 + 6.0 * focus) * scale
                    let letterColor = focus > 0.55 ? p.red.opacity(fade) : p.ink.opacity(fade * (0.65 + 0.35 * focus))
                    let txt = Text(ch).font(Palette.inter(fontSize, weight: focus > 0.55 ? .medium : .regular)).foregroundColor(letterColor)
                    context.draw(txt, at: pt)
                }

                // Red needle from r = 122 to r = 194 with elastic swing
                let pivotY = cy - 122.0 * scale
                let tipY = cy - 194.0 * scale
                let tipX = cx + CGFloat(swing * 72.0 * 0.115) * scale
                var needle = Path()
                needle.move(to: CGPoint(x: cx, y: pivotY))
                needle.addLine(to: CGPoint(x: tipX, y: tipY))
                context.stroke(needle, with: .color(p.red), style: StrokeStyle(lineWidth: 2.0 * scale, lineCap: .round))

                // Pivot dot at r = 122
                let pr = 3.8 * scale
                context.fill(Path(ellipseIn: CGRect(x: cx - pr, y: pivotY - pr, width: pr * 2, height: pr * 2)), with: .color(p.ink))
            }
        }
        .frame(height: 170)
    }
}

// MARK: - Author Seal R08 (Real SVG-rendered PNG from design/brand/Max-Shirko-R08.svg)

private struct AuthorSealR08: View {
    let p: Palette

    var body: some View {
        if let img = BrandAssets.image(p.isDark ? "Max-Shirko-R08-Dark" : "Max-Shirko-R08-Light") {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .frame(width: 24, height: 24)
        } else {
            Circle().fill(p.ink).frame(width: 24, height: 24)
        }
    }
}

// MARK: - Tactile Button Styles (Physical press & spring return)

private struct TactilePillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.86 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

private struct TactileKeycapStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? 2.8 : 0)
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.spring(response: 0.18, dampingFraction: 0.64), value: configuration.isPressed)
    }
}

// MARK: - Main MenuBarView (Exact 320 x 410 Caret Edition)

struct MenuBarView: View {
    @ObservedObject var state: AppState
    @ObservedObject var updater: UpdateChecker
    @Environment(\.colorScheme) private var colorScheme

    let onToggleRecording: () -> Void
    let onCancelRecording: () -> Void
    let onOpenAccessibility: () -> Void
    let onRequestMicrophone: () -> Void
    let onOpenMissingPermission: () -> Void
    let onBeginShortcutCapture: () -> Void
    let onRetryShortcutCapture: () -> Void
    let onCancelShortcutCapture: () -> Void
    let onSaveShortcut: () -> Void
    let onToggleLaunchAtLogin: () -> Void
    let onQuit: () -> Void

    private var p: Palette { Palette(isDark: colorScheme == .dark) }

    private var needsSetup: Bool {
        !state.hasAccessibility || !state.hasMicrophone
    }

    private var isModalRailDimmed: Bool {
        needsSetup || state.activeScreen == .shortcut
    }

    var body: some View {
        HStack(spacing: 0) {
            navigationRail
            editorArea
        }
        .frame(width: 320, height: 410)
        .background(p.bg)
        .onAppear {
            state.refreshMics()
        }
    }

    // MARK: - Left Navigation Rail (Exact 51.2pt, subtle inner edge shadow)

    private var navigationRail: some View {
        VStack(spacing: 11.2) {
            railButton(
                id: "rail-dictate",
                isActive: !needsSetup && (state.phase.isRecording || state.activeScreen == .ready || state.activeScreen == .shortcut),
                action: {
                    if !needsSetup {
                        if state.activeScreen == .shortcut { onCancelShortcutCapture() }
                        navigate(to: .ready)
                    }
                }
            ) { isActive in
                DictateBarsGlyph(
                    color: state.phase.isRecording ? p.red : (isActive ? p.railActiveIcon : p.railInactiveIcon),
                    isRecording: state.phase.isRecording
                )
            }

            railButton(
                id: "rail-history",
                isActive: !needsSetup && !state.phase.isRecording && state.activeScreen == .history,
                action: {
                    if !needsSetup && !state.phase.isRecording {
                        if state.activeScreen == .shortcut { onCancelShortcutCapture() }
                        navigate(to: .history)
                    }
                }
            ) { isActive in
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(isActive ? p.railActiveIcon : p.railInactiveIcon)
                    .offset(x: -0.5)
            }

            railButton(
                id: "rail-dict",
                isActive: !needsSetup && !state.phase.isRecording && state.activeScreen == .dictionary,
                action: {
                    if !needsSetup && !state.phase.isRecording {
                        if state.activeScreen == .shortcut { onCancelShortcutCapture() }
                        navigate(to: .dictionary)
                    }
                }
            ) { isActive in
                Image(systemName: "character.book.closed")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundColor(isActive ? p.railActiveIcon : p.railInactiveIcon)
            }

            Spacer()

            railButton(
                id: "rail-settings",
                isActive: !needsSetup && !state.phase.isRecording && isSettingsGroup,
                action: {
                    if !needsSetup && !state.phase.isRecording {
                        if state.activeScreen == .shortcut { onCancelShortcutCapture() }
                        navigate(to: .settings)
                    }
                }
            ) { isActive in
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundColor(isActive ? p.railActiveIcon : p.railInactiveIcon)
            }
        }
        .padding(.top, 16.8)
        .padding(.bottom, 22.4)
        .frame(width: 51.2)
        .frame(maxHeight: .infinity)
        .background(
            ZStack(alignment: .trailing) {
                p.railBg
                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(p.isDark ? 0.18 : 0.032)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 14)
            }
        )
        .opacity(isModalRailDimmed ? 0.28 : 1.0)
        .allowsHitTesting(!isModalRailDimmed)
    }

    private var isSettingsGroup: Bool {
        switch state.activeScreen {
        case .settings, .languages, .addLanguages, .about: return true
        default: return false
        }
    }

    private func navigate(to screen: MenuScreen) {
        state.hoveredID = nil
        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
            state.activeScreen = screen
        }
    }

    private func railButton<Content: View>(
        id: String,
        isActive: Bool,
        action: @escaping () -> Void,
        @ViewBuilder content: (Bool) -> Content
    ) -> some View {
        let isHovered = state.hoveredID == id
        return Button(action: action) {
            ZStack {
                Circle()
                    .fill(isActive ? p.railActiveBg : (isHovered ? p.pillBg : Color.clear))
                    .frame(width: 32, height: 32)
                content(isActive)
            }
            .scaleEffect(isHovered && !isActive ? 1.06 : 1.0)
            .frame(width: 36, height: 36)
            .contentShape(Rectangle())
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isHovered)
            .animation(.spring(response: 0.24, dampingFraction: 0.82), value: isActive)
        }
        .buttonStyle(TactilePillStyle())
        .onHover { inside in
            state.hoveredID = inside ? id : (state.hoveredID == id ? nil : state.hoveredID)
        }
    }

    // MARK: - Right Editor Area (Exact padding [0, 19.2, 19.2, 19.2])

    private var screenTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(x: 8)),
            removal: .opacity.combined(with: .offset(x: -4))
        )
    }

    @ViewBuilder
    private var editorArea: some View {
        ZStack(alignment: .topLeading) {
            if needsSetup {
                setupScreen.transition(screenTransition)
            } else if state.phase.isRecording {
                listeningScreen.transition(screenTransition)
            } else {
                switch state.activeScreen {
                case .ready: readyScreen.transition(screenTransition)
                case .history: historyScreen.transition(screenTransition)
                case .dictionary: dictionaryScreen.transition(screenTransition)
                case .settings: settingsScreen.transition(screenTransition)
                case .shortcut: shortcutScreen.transition(screenTransition)
                case .languages: languagesScreen.transition(screenTransition)
                case .addLanguages: addLanguagesScreen.transition(screenTransition)
                case .about: aboutScreen.transition(screenTransition)
                }
            }
        }
        .animation(.spring(response: 0.26, dampingFraction: 0.86), value: state.activeScreen)
        .animation(.spring(response: 0.26, dampingFraction: 0.86), value: state.phase.isRecording)
        .padding(.horizontal, 19.2)
        .padding(.bottom, 19.2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Keycap Row Helper (Exact 230.4pt total width)

    private func keycapRow(for binding: ShortcutBinding) -> some View {
        let caps = binding.keyCaps
        return HStack(spacing: 7.2) {
            if caps.count == 1 {
                SculptedKeycapView(cap: caps[0], width: 230.4, height: 86.4, position: 0, compact: false)
            } else if caps.count == 2 {
                SculptedKeycapView(cap: caps[0], width: 122.4, height: 86.4, position: -0.5, compact: false)
                SculptedKeycapView(cap: caps[1], width: 100.8, height: 86.4, position: 0.5, compact: false)
            } else {
                let each = (230.4 - 7.2 * CGFloat(caps.count - 1)) / CGFloat(caps.count)
                ForEach(Array(caps.enumerated()), id: \.element.id) { idx, cap in
                    SculptedKeycapView(cap: cap, width: each, height: 86.4, position: idx == 0 ? -0.5 : 0.5, compact: false)
                }
            }
        }
    }

    private func compactKeycaps(for binding: ShortcutBinding) -> some View {
        HStack(spacing: 4.5) {
            ForEach(binding.keyCaps) { cap in
                let w: CGFloat = cap.compactLabel.count > 2 ? 36 : 24
                SculptedKeycapView(cap: cap, width: w, height: 22, position: 0, compact: true)
            }
        }
    }

    // MARK: - 1. Ready Screen (XY2x2 / hPmUA)

    private var readyScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                UntypeWordmarkView(p: p)
                Spacer()
                micMenu
            }
            .frame(height: 65.6)

            Button(action: onToggleRecording) {
                keycapRow(for: state.shortcut)
                    .scaleEffect(state.hoveredID == "ready-keys" ? 1.015 : 1.0)
                    .animation(.spring(response: 0.22, dampingFraction: 0.72), value: state.hoveredID == "ready-keys")
            }
            .buttonStyle(TactileKeycapStyle())
            .onHover { inside in
                state.hoveredID = inside ? "ready-keys" : (state.hoveredID == "ready-keys" ? nil : state.hoveredID)
            }

            HStack {
                Text(L10n.holdOrTap)
                    .font(Palette.inter(11.2, weight: .regular))
                    .tracking(-0.31)
                    .foregroundColor(p.subtle)
                Spacer()
                Button(action: onBeginShortcutCapture) {
                    let h = state.hoveredID == "ready-change"
                    HStack(spacing: 3.5) {
                        Text(L10n.change)
                            .font(Palette.inter(11.6, weight: .medium))
                            .tracking(-0.31)
                            .foregroundColor(p.ink)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(p.ink)
                            .offset(x: h ? 2 : 0)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 6).fill(h ? p.pillBg : Color.clear))
                    .animation(.easeOut(duration: 0.14), value: h)
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    state.hoveredID = inside ? "ready-change" : (state.hoveredID == "ready-change" ? nil : state.hoveredID)
                }
            }
            .padding(.top, 28.8)

            if let upd = updater.availableUpdate {
                Button(action: { Task { await updater.downloadAndOpenUpdate() } }) {
                    HStack(spacing: 6) {
                        Circle().fill(p.red).frame(width: 6, height: 6)
                        Text(updater.isDownloading ? L10n.downloadingUpdate : L10n.updateAvailable(upd.version))
                            .font(Palette.inter(11.2, weight: .medium))
                            .foregroundColor(p.ink)
                        Spacer()
                        Text(L10n.downloadUpdate)
                            .font(Palette.inter(11.2, weight: .medium))
                            .foregroundColor(p.red)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(p.pillBg))
                    .contentShape(Rectangle())
                }
                .buttonStyle(TactilePillStyle())
                .padding(.top, 10)
            }

            Spacer(minLength: 8)

            VStack(alignment: .leading, spacing: 9.6) {
                Button(action: { navigate(to: .history) }) {
                    HStack(alignment: .firstTextBaseline, spacing: 5.6) {
                        Text(L10n.history)
                            .font(Palette.inter(12.8, weight: .medium))
                            .tracking(-0.35)
                            .foregroundColor(p.ink)
                        Text("\(state.history.count)")
                            .font(Palette.mono(10.8, weight: .regular))
                            .foregroundColor(p.secondary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(p.ink)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if state.history.isEmpty {
                    Text(L10n.noDictationsYet)
                        .font(Palette.inter(11.6, weight: .regular))
                        .tracking(-0.32)
                        .foregroundColor(p.muted)
                        .padding(.vertical, 4)
                } else {
                    VStack(alignment: .leading, spacing: 7.5) {
                        ForEach(state.history.prefix(3)) { item in
                            Button(action: {
                                PasteManager.copyOnly(item.text)
                                state.copiedHistoryID = item.id
                                state.activeScreen = .history
                            }) {
                                HStack(spacing: 8) {
                                    Text(item.text)
                                        .font(Palette.inter(11.6, weight: .regular))
                                        .tracking(-0.32)
                                        .foregroundColor(p.subtle)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Spacer(minLength: 4)
                                    Text(Self.formatTime(item.date))
                                        .font(Palette.mono(9.6, weight: .regular))
                                        .tracking(-0.24)
                                        .foregroundColor(p.muted)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.bottom, 16)

            Button(action: onToggleRecording) {
                let h = state.hoveredID == "btn-dictate"
                HStack(spacing: 7) {
                    if state.phase.isBusy {
                        ProgressView().controlSize(.small)
                        Text(L10n.transcribing)
                            .font(Palette.inter(13, weight: .medium))
                            .tracking(-0.32)
                            .foregroundColor(p.ink)
                    } else {
                        Image(systemName: "mic")
                            .font(.system(size: 13.5, weight: .regular))
                            .foregroundColor(p.ink)
                        Text(state.engineReady ? L10n.dictate : L10n.loadingEngine)
                            .font(Palette.inter(13, weight: .medium))
                            .tracking(-0.32)
                            .foregroundColor(p.ink)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 43.2)
                .background(Capsule().fill(h ? p.hairline : p.pillBg))
                .animation(.easeOut(duration: 0.14), value: h)
            }
            .buttonStyle(TactilePillStyle())
            .onHover { inside in
                state.hoveredID = inside ? "btn-dictate" : (state.hoveredID == "btn-dictate" ? nil : state.hoveredID)
            }
            .disabled(!state.engineReady || state.phase.isBusy)
        }
    }

    private var micMenu: some View {
        Menu {
            Button(action: { state.selectedMicUID = "system" }) {
                HStack {
                    Text("System Default")
                    if state.selectedMicUID == "system" { Image(systemName: "checkmark") }
                }
            }
            Divider()
            ForEach(state.availableMics) { mic in
                Button(action: { state.selectedMicUID = mic.uid }) {
                    HStack {
                        Text(mic.name)
                        if state.selectedMicUID == mic.uid { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "mic")
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundColor(p.subtle)
                Text(state.activeMicShortName)
                    .font(Palette.inter(11.2, weight: .regular))
                    .tracking(-0.32)
                    .foregroundColor(p.subtle)
                    .lineLimit(1)
                    .frame(maxWidth: 92, alignment: .trailing)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundColor(p.subtle)
            }
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    // MARK: - 2. Listening Screen (TmNHM / beH4E)

    private var listeningScreen: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            let elapsed = max(0, timeline.date.timeIntervalSince(state.recordingStartedAt ?? timeline.date))
            let mins = Int(elapsed) / 60
            let secs = Int(elapsed) % 60
            let hundredths = Int((elapsed - floor(elapsed)) * 100)

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(L10n.listening)
                        .font(Palette.inter(16.8, weight: .medium))
                        .tracking(-0.47)
                        .foregroundColor(p.ink)
                    Spacer()
                    micMenu
                        .disabled(true)
                        .opacity(0.6)
                }
                .frame(height: 65.6)

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(String(format: "%02d:%02d", mins, secs))
                        .font(Palette.inter(52, weight: .light))
                        .monospacedDigit()
                        .tracking(-3.2)
                        .foregroundColor(p.ink)
                    Text(String(format: ".%02d", hundredths))
                        .font(Palette.inter(28, weight: .light))
                        .monospacedDigit()
                        .tracking(-0.8)
                        .foregroundColor(p.muted)
                }

                Spacer(minLength: 6)

                VoiceDial07(
                    level: CGFloat(state.smoothedLevel),
                    peak: state.dialPeak,
                    p: p
                )
                .frame(maxWidth: .infinity)
                .frame(height: 156)

                Spacer(minLength: 10)

                HStack {
                    Button(action: onToggleRecording) {
                        HStack(spacing: 7) {
                            RoundedRectangle(cornerRadius: 1.8)
                                .fill(p.red)
                                .frame(width: 8, height: 8)
                            Text(L10n.stopAndPaste)
                                .font(Palette.inter(13, weight: .medium))
                                .tracking(-0.32)
                                .foregroundColor(p.ink)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 8)

                    Button(action: onCancelRecording) {
                        Text("Esc")
                            .font(Palette.mono(10.8, weight: .regular))
                            .tracking(-0.2)
                            .foregroundColor(p.subtle)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .frame(height: 43.2)
                .background(Capsule().fill(p.pillBg))
            }
        }
    }

    // MARK: - 3. History Screen (Zero extra buttons: tap row to copy & expand/collapse)

    private var historyScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 7.2) {
                Text(L10n.history)
                    .font(Palette.inter(16.8, weight: .medium))
                    .tracking(-0.47)
                    .foregroundColor(p.ink)
                Text("\(state.history.count)")
                    .font(Palette.mono(11.2, weight: .regular))
                    .tracking(-0.24)
                    .foregroundColor(p.secondary)
                Spacer()
            }
            .frame(height: 65.6)

            if state.history.isEmpty {
                Spacer()
                VStack(spacing: 5) {
                    Text(L10n.noDictationsYet)
                        .font(Palette.inter(13, weight: .medium))
                        .foregroundColor(p.ink)
                    Text(L10n.historyHint)
                        .font(Palette.inter(11.5, weight: .regular))
                        .foregroundColor(p.secondary)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(state.history) { entry in
                            historyRow(entry)
                        }
                    }
                    .padding(.bottom, 12)
                }
            }

            Rectangle()
                .fill(p.strongHairline)
                .frame(height: 0.8)

            HStack {
                Text(L10n.savedCount(state.history.count))
                    .font(Palette.inter(11.2, weight: .regular))
                    .tracking(-0.31)
                    .foregroundColor(p.secondary)
                Spacer()
                if !state.history.isEmpty {
                    Button(action: { state.clearHistory() }) {
                        Text(L10n.clearAll)
                            .font(Palette.inter(11.2, weight: .medium))
                            .tracking(-0.31)
                            .foregroundColor(p.ink)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 14.4)
        }
    }

    private func historyRow(_ entry: DictationEntry) -> some View {
        let isExpanded = state.expandedHistoryID == entry.id
        let isCopied = state.copiedHistoryID == entry.id
        let hid = "hist-\(entry.id.uuidString)"
        let isHovered = state.hoveredID == hid

        return Button(action: {
            PasteManager.copyOnly(entry.text)
            withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                state.copiedHistoryID = entry.id
                if entry.text.count > 65 {
                    state.expandedHistoryID = isExpanded ? nil : entry.id
                }
            }
        }) {
            VStack(alignment: .leading, spacing: 4.5) {
                HStack(spacing: 8) {
                    Text(Self.formatTime(entry.date))
                        .font(Palette.mono(10.8, weight: .regular))
                        .tracking(-0.24)
                        .foregroundColor(p.ink)
                    Text(L10n.wordsCount(entry.wordCount))
                        .font(Palette.mono(10.8, weight: .regular))
                        .tracking(-0.24)
                        .foregroundColor(p.muted)
                    Spacer()
                    if isCopied {
                        HStack(spacing: 3) {
                            Text(L10n.copied)
                                .font(Palette.inter(11, weight: .medium))
                                .tracking(-0.25)
                                .foregroundColor(p.ink)
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(p.ink)
                        }
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    }
                }

                Text(entry.text)
                    .font(Palette.inter(12.2, weight: .regular))
                    .tracking(-0.32)
                    .foregroundColor(p.ink)
                    .lineSpacing(2.5)
                    .lineLimit(isExpanded ? nil : (isCopied ? 3 : 1))
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, isCopied ? 5 : 0)
                    .padding(.vertical, isCopied ? 3 : 0)
                    .background(isCopied ? RoundedRectangle(cornerRadius: 4).fill(p.highlightBg) : nil)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(isHovered && !isCopied ? p.pillBg.opacity(0.65) : Color.clear))
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.14), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { inside in
            state.hoveredID = inside ? hid : (state.hoveredID == hid ? nil : state.hoveredID)
        }
    }

    // MARK: - 4. Dictionary Screen (rNig6 / BWB0B)

    private var dictionaryScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 7.2) {
                Text("Dictionary")
                    .font(Palette.inter(16.8, weight: .medium))
                    .tracking(-0.47)
                    .foregroundColor(p.ink)
                Text("\(state.dictionary.count)")
                    .font(Palette.mono(11.2, weight: .regular))
                    .tracking(-0.24)
                    .foregroundColor(p.secondary)
                Spacer()
            }
            .frame(height: 65.6)

            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 0.8)
                    .fill(p.red)
                    .frame(width: 2.4, height: 24.8)
                TextField("Add word…", text: $state.newWordDraft)
                    .textFieldStyle(.plain)
                    .font(Palette.inter(24, weight: .regular))
                    .tracking(-1.0)
                    .foregroundColor(p.ink)
                    .onSubmit { addWord() }
                Button(action: addWord) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundColor(p.ink)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
            }
            .frame(height: 44)
            .padding(.bottom, 6)

            Rectangle()
                .fill(p.strongHairline)
                .frame(height: 0.8)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(state.dictionary, id: \.self) { word in
                        HStack {
                            Text(word)
                                .font(Palette.inter(16, weight: .regular))
                                .tracking(-0.48)
                                .foregroundColor(p.ink)
                            Spacer()
                            Button(action: {
                                state.dictionary.removeAll { $0 == word }
                            }) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 11, weight: .regular))
                                    .foregroundColor(p.muted)
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(height: 28)
                    }
                }
                .padding(.top, 14)
            }
        }
    }

    private func addWord() {
        let trimmed = state.newWordDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !state.dictionary.contains(trimmed) {
            state.dictionary.insert(trimmed, at: 0)
        }
        state.newWordDraft = ""
    }

    // MARK: - 5. Settings Screen (JEyEL / f71kCz)

    private var settingsScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(L10n.settings)
                    .font(Palette.inter(16.8, weight: .medium))
                    .tracking(-0.47)
                    .foregroundColor(p.ink)
                Spacer()
            }
            .frame(height: 65.6)

            Button(action: onBeginShortcutCapture) {
                HStack {
                    VStack(alignment: .leading, spacing: 2.5) {
                        Text(L10n.shortcut)
                            .font(Palette.inter(12.8, weight: .regular))
                            .tracking(-0.36)
                            .foregroundColor(p.ink)
                        Text(L10n.holdOrTap)
                            .font(Palette.inter(11.0, weight: .regular))
                            .tracking(-0.31)
                            .foregroundColor(p.secondary)
                    }
                    Spacer()
                    compactKeycaps(for: state.shortcut)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(p.secondary)
                        .padding(.leading, 4)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 43.2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            hairline

            Button(action: { navigate(to: .languages) }) {
                HStack {
                    Text(L10n.languages)
                        .font(Palette.inter(12.8, weight: .regular))
                        .tracking(-0.36)
                        .foregroundColor(p.ink)
                    Spacer()
                    Text(state.currentLanguageLabel)
                        .font(Palette.inter(11.8, weight: .regular))
                        .tracking(-0.32)
                        .foregroundColor(p.ink)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(p.secondary)
                        .padding(.leading, 3)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            hairline

            HStack {
                Text(L10n.launchAtLogin)
                    .font(Palette.inter(12.8, weight: .regular))
                    .tracking(-0.36)
                    .foregroundColor(p.ink)
                Spacer()
                Button(action: onToggleLaunchAtLogin) {
                    ZStack(alignment: state.launchAtLogin ? .trailing : .leading) {
                        Capsule()
                            .fill(state.launchAtLogin ? p.ink : p.hairline)
                            .frame(width: 26, height: 15.2)
                        Circle()
                            .fill(state.launchAtLogin ? p.bg : Color.white)
                            .frame(width: 12, height: 12)
                            .padding(1.6)
                    }
                    .animation(.spring(response: 0.22, dampingFraction: 0.78), value: state.launchAtLogin)
                }
                .buttonStyle(.plain)
            }
            .frame(height: 34)

            hairline

            Button(action: {
                if updater.availableUpdate != nil {
                    Task { await updater.downloadAndOpenUpdate() }
                } else {
                    Task { await updater.checkNow(silent: false) }
                }
            }) {
                HStack {
                    Text(L10n.updates)
                        .font(Palette.inter(12.8, weight: .regular))
                        .tracking(-0.36)
                        .foregroundColor(p.ink)
                    Spacer()
                    if let upd = updater.availableUpdate {
                        Text(updater.isDownloading ? L10n.downloadingUpdate : "v\(upd.version) · \(L10n.downloadUpdate)")
                            .font(Palette.inter(11.5, weight: .medium))
                            .foregroundColor(p.red)
                    } else if updater.isChecking {
                        ProgressView().controlSize(.mini)
                    } else {
                        Text(updater.statusNote ?? "v\(updater.currentVersion)")
                            .font(Palette.inter(11.5, weight: .regular))
                            .foregroundColor(p.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            hairline

            Button(action: { navigate(to: .about) }) {
                HStack {
                    Text(L10n.about)
                        .font(Palette.inter(12.8, weight: .regular))
                        .tracking(-0.36)
                        .foregroundColor(p.ink)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(p.secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()

            Text("Permissions")
                .font(Palette.inter(11.2, weight: .regular))
                .tracking(-0.31)
                .foregroundColor(p.secondary)
                .padding(.bottom, 4)

            HStack {
                Text("Microphone")
                    .font(Palette.inter(12.8, weight: .regular))
                    .tracking(-0.36)
                    .foregroundColor(p.ink)
                Spacer()
                permissionBadge(ok: state.hasMicrophone, action: onRequestMicrophone)
            }
            .frame(height: 34)

            hairline

            HStack {
                Text("Accessibility")
                    .font(Palette.inter(12.8, weight: .regular))
                    .tracking(-0.36)
                    .foregroundColor(p.ink)
                Spacer()
                permissionBadge(ok: state.hasAccessibility, action: onOpenAccessibility)
            }
            .frame(height: 34)
            .padding(.bottom, 14)

            Button(action: onQuit) {
                HStack(spacing: 6) {
                    Text("Quit Untype")
                        .font(Palette.inter(13, weight: .medium))
                        .tracking(-0.32)
                        .foregroundColor(p.ink)
                    Text("⌘Q")
                        .font(Palette.inter(13, weight: .medium))
                        .foregroundColor(p.muted)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 43.2)
                .background(Capsule().fill(p.pillBg))
            }
            .buttonStyle(.plain)
        }
    }

    private func permissionBadge(ok: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if ok {
                HStack(spacing: 4) {
                    Text("On")
                        .font(Palette.inter(11.5, weight: .regular))
                        .foregroundColor(p.secondary)
                    Image(systemName: "checkmark")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(p.secondary)
                }
            } else {
                HStack(spacing: 4) {
                    Circle().fill(p.red).frame(width: 5, height: 5)
                    Text("Off")
                        .font(Palette.inter(11.5, weight: .medium))
                        .foregroundColor(p.red)
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - 6. Languages Screen (N8UZta / Ygpnz)

    private var languagesScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            subpageHeader("Languages", back: .settings)

            VStack(spacing: 0) {
                ForEach(Array(AppState.installedLanguages.enumerated()), id: \.element.code) { idx, item in
                    if idx > 0 { hairline }
                    Button(action: { state.language = item.code }) {
                        HStack {
                            Text(item.label)
                                .font(Palette.inter(13.2, weight: .regular))
                                .tracking(-0.34)
                                .foregroundColor(p.ink)
                            Spacer()
                            if state.language == item.code {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(p.ink)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 41)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            Button(action: {
                state.languageSearchQuery = ""
                state.languageNotice = nil
                state.activeScreen = .addLanguages
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(p.ink)
                    Text("Add languages")
                        .font(Palette.inter(13, weight: .medium))
                        .tracking(-0.32)
                        .foregroundColor(p.ink)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 43.2)
                .background(Capsule().fill(p.pillBg))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 7. Add Languages Screen (v5MjG / M52Al)

    private var addLanguagesScreen: some View {
        let query = state.languageSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = query.isEmpty
            ? AppState.catalogLanguages
            : AppState.catalogLanguages.filter {
                $0.nativeName.lowercased().contains(query) || $0.englishName.lowercased().contains(query)
            }

        return VStack(alignment: .leading, spacing: 0) {
            subpageHeader("Add languages", back: .languages)

            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(p.secondary)
                TextField("Search 75 languages", text: $state.languageSearchQuery)
                    .textFieldStyle(.plain)
                    .font(Palette.inter(12.2, weight: .regular))
                    .foregroundColor(p.ink)
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(p.pillBg))
            .padding(.bottom, 10)

            if let notice = state.languageNotice {
                Text(notice)
                    .font(Palette.inter(11, weight: .regular))
                    .foregroundColor(p.secondary)
                    .padding(.bottom, 8)
            }

            if filtered.isEmpty {
                Spacer()
                Text("No matching languages")
                    .font(Palette.inter(12.2, weight: .regular))
                    .foregroundColor(p.secondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { idx, lang in
                            if idx > 0 { hairline }
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(lang.nativeName)
                                        .font(Palette.inter(13, weight: .medium))
                                        .tracking(-0.32)
                                        .foregroundColor(p.ink)
                                    Text("\(lang.englishName) · \(lang.sizeMB) MB")
                                        .font(Palette.inter(11, weight: .regular))
                                        .foregroundColor(p.secondary)
                                }
                                Spacer()
                                Button(action: {
                                    state.languageNotice = "Additional TinyASR packs will download directly in the public DMG build."
                                }) {
                                    Image(systemName: "arrow.down.to.line")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundColor(p.ink)
                                        .frame(width: 28, height: 28)
                                        .background(Circle().fill(p.pillBg))
                                }
                                .buttonStyle(.plain)
                            }
                            .frame(height: 48)
                        }
                    }
                }
            }

            Text("Saved on this Mac for offline use.")
                .font(Palette.inter(11, weight: .regular))
                .foregroundColor(p.secondary)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
        }
    }

    // MARK: - 8. About Screen (DEf5u / v7lHsy with real Max-Shirko-R08 seal)

    private var aboutScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            subpageHeader("About", back: .settings)

            hairline

            Button(action: {
                if let url = URL(string: "https://github.com/maxshirko23/untype") {
                    NSWorkspace.shared.open(url)
                }
            }) {
                HStack {
                    Text(L10n.sourceOnGitHub)
                        .font(Palette.inter(12.8, weight: .regular))
                        .tracking(-0.35)
                        .foregroundColor(p.ink)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(p.ink)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            hairline

            Button(action: {
                if let url = URL(string: "https://www.gnu.org/licenses/gpl-3.0.html") {
                    NSWorkspace.shared.open(url)
                }
            }) {
                HStack {
                    Text("License")
                        .font(Palette.inter(12.8, weight: .regular))
                        .tracking(-0.35)
                        .foregroundColor(p.ink)
                    Spacer()
                    Text("Open source · GPL-3.0")
                        .font(Palette.inter(11.8, weight: .regular))
                        .tracking(-0.3)
                        .foregroundColor(p.secondary)
                }
                .frame(height: 40)
            }
            .buttonStyle(.plain)

            hairline

            Spacer()

            Button(action: {
                if let url = URL(string: "https://maxshirko.com") {
                    NSWorkspace.shared.open(url)
                }
            }) {
                HStack {
                    Text("maxshirko.com")
                        .font(Palette.inter(12.2, weight: .regular))
                        .tracking(-0.3)
                        .foregroundColor(p.secondary)
                    Spacer()
                    AuthorSealR08(p: p)
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 9. Shortcut Recorder Screen (HUBf3 / G21uWB / CHcFn)

    private var shortcutScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Shortcut")
                    .font(Palette.inter(16.8, weight: .medium))
                    .tracking(-0.47)
                    .foregroundColor(p.ink)
                Spacer()
                Button(action: onCancelShortcutCapture) {
                    Text("Cancel")
                        .font(Palette.inter(11.8, weight: .regular))
                        .tracking(-0.3)
                        .foregroundColor(p.secondary)
                }
                .buttonStyle(.plain)
            }
            .frame(height: 65.6)

            switch state.shortcutCapture {
            case .waiting:
                HStack(spacing: 6) {
                    Rectangle().fill(p.red).frame(width: 1.8, height: 18)
                    Text("Press a shortcut…")
                        .font(Palette.inter(14, weight: .regular))
                        .tracking(-0.35)
                        .foregroundColor(p.secondary)
                    Spacer()
                    Image(systemName: "keyboard")
                        .font(.system(size: 13))
                        .foregroundColor(p.muted)
                }
                .padding(.horizontal, 14)
                .frame(height: 62)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(p.pillBg.opacity(0.6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(p.hairline, lineWidth: 1)
                        )
                )

                Spacer()

                Text("Choose one key or a combination. Hold for short phrases, tap for long dictations.")
                    .font(Palette.inter(11.2, weight: .regular))
                    .tracking(-0.28)
                    .foregroundColor(p.secondary)
                    .padding(.bottom, 16)

            case .conflict(let bad, let reason):
                keycapRow(for: bad)

                HStack {
                    Text("Shortcut in use")
                        .font(Palette.inter(11.8, weight: .medium))
                        .tracking(-0.3)
                        .foregroundColor(p.red)
                    Spacer()
                    Button(action: onRetryShortcutCapture) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 10))
                            Text("Try again")
                                .font(Palette.inter(11.6, weight: .regular))
                        }
                        .foregroundColor(p.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 18)

                Spacer()

                Text(reason)
                    .font(Palette.inter(11.2, weight: .regular))
                    .tracking(-0.28)
                    .foregroundColor(p.secondary)
                    .padding(.bottom, 16)

            case .confirm(let nextBinding):
                keycapRow(for: nextBinding)

                HStack {
                    Text("New shortcut")
                        .font(Palette.inter(11.8, weight: .medium))
                        .tracking(-0.3)
                        .foregroundColor(p.ink)
                    Spacer()
                    Button(action: onRetryShortcutCapture) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 10))
                            Text("Change")
                                .font(Palette.inter(11.6, weight: .regular))
                        }
                        .foregroundColor(p.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 18)

                Spacer()

                Text("Hold \(nextBinding.displayName) for quick phrases, or tap once to start and stop.")
                    .font(Palette.inter(11.2, weight: .regular))
                    .tracking(-0.28)
                    .foregroundColor(p.secondary)
                    .padding(.bottom, 16)
            }

            HStack {
                Text("Current shortcut")
                    .font(Palette.inter(11.2, weight: .regular))
                    .tracking(-0.3)
                    .foregroundColor(p.secondary)
                Spacer()
                compactKeycaps(for: state.shortcut)
            }
            .padding(.bottom, 14)

            let canSave: Bool = {
                if case .confirm = state.shortcutCapture { return true }
                return false
            }()

            Button(action: onSaveShortcut) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(L10n.saveShortcut)
                        .font(Palette.inter(13, weight: .medium))
                        .tracking(-0.32)
                }
                .foregroundColor(canSave ? p.ink : p.muted)
                .frame(maxWidth: .infinity)
                .frame(height: 43.2)
                .background(Capsule().fill(p.pillBg))
            }
            .buttonStyle(TactilePillStyle())
            .disabled(!canSave)
        }
        .onDisappear {
            onCancelShortcutCapture()
        }
    }

    // MARK: - 10. Setup Screen (O3TPTy / FJVwp)

    private var setupScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                UntypeWordmarkView(p: p)
                Spacer()
            }
            .frame(height: 65.6)

            Spacer(minLength: 4)

            SetupLimb09(p: p)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, -19.2)

            Spacer(minLength: 10)

            HStack {
                Image(systemName: "mic")
                    .font(.system(size: 13))
                    .foregroundColor(p.secondary)
                    .frame(width: 20)
                Text("Microphone")
                    .font(Palette.inter(12.8, weight: .regular))
                    .tracking(-0.35)
                    .foregroundColor(p.ink)
                Spacer()
                permissionBadge(ok: state.hasMicrophone, action: onRequestMicrophone)
            }
            .frame(height: 36.8)

            hairline

            HStack {
                Image(systemName: "accessibility")
                    .font(.system(size: 13))
                    .foregroundColor(p.secondary)
                    .frame(width: 20)
                Text("Accessibility")
                    .font(Palette.inter(12.8, weight: .regular))
                    .tracking(-0.35)
                    .foregroundColor(p.ink)
                Spacer()
                permissionBadge(ok: state.hasAccessibility, action: onOpenAccessibility)
            }
            .frame(height: 36.8)
            .padding(.bottom, 16)

            Button(action: onOpenMissingPermission) {
                HStack(spacing: 6) {
                    Text("Open System Settings")
                        .font(Palette.inter(13, weight: .medium))
                        .tracking(-0.32)
                        .foregroundColor(p.ink)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(p.ink)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 43.2)
                .background(Capsule().fill(p.pillBg))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Helpers

    private func subpageHeader(_ title: String, back: MenuScreen) -> some View {
        let hid = "back-\(title)"
        let h = state.hoveredID == hid
        return HStack(spacing: 8) {
            Button(action: { navigate(to: back) }) {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(p.ink)
                        .offset(x: h ? -2 : 0)
                    Text(title)
                        .font(Palette.inter(16.8, weight: .medium))
                        .tracking(-0.47)
                        .foregroundColor(p.ink)
                }
                .frame(height: 36)
                .contentShape(Rectangle())
                .animation(.easeOut(duration: 0.14), value: h)
            }
            .buttonStyle(.plain)
            .onHover { inside in
                state.hoveredID = inside ? hid : (state.hoveredID == hid ? nil : state.hoveredID)
            }
            Spacer()
        }
        .frame(height: 65.6)
    }

    private var hairline: some View {
        Rectangle()
            .fill(p.hairline)
            .frame(height: 0.8)
    }

    private static func formatTime(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }
}
