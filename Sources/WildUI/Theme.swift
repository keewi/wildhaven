import AppKit
import SwiftUI
import WildArt
import WildCore

// The HUD is painted to match the map: warm cream panels, warm dark-brown ink, and the same thin dark
// outline plus soft down-left drop shadow that the characters get (see docs/ART_DIRECTION.md).

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

enum Theme {
    static let cream = Color(hex: 0xF4EBDD)
    static let creamLit = Color(hex: 0xFBF5EA)
    static let creamDeep = Color(hex: 0xE9DBC4)
    static let well = Color(hex: 0xE4D4BA)
    static let ink = Color(hex: 0x3B2A1E)
    static let inkSoft = Color(hex: 0x7D6650)
    static let inkFaint = Color(hex: 0xA8927A)
    static let outline = Color(hex: 0x1A1410)
    static let leaf = Color(hex: 0x6E9150)
    static let leafDark = Color(hex: 0x4E6D3A)
    static let leafLight = Color(hex: 0xD3E3B3)
    static let sun = Color(hex: 0xD99A3F)
    static let sunLight = Color(hex: 0xF6DDA8)
    static let clay = Color(hex: 0xB9482F)
    static let sky = Color(hex: 0x5F8FA3)

    /// Colour for a 0...1 "how good is this" value: clay → sun → leaf.
    static func meter(_ v: Double) -> Color {
        if v < 0.3 { return clay }
        if v < 0.6 { return sun }
        return leaf
    }

    static func message(_ kind: GameMessage.Kind) -> Color {
        switch kind {
        case .info: return sky
        case .good: return leaf
        case .warning: return sun
        case .bad: return clay
        }
    }

    static func terrain(_ t: Terrain) -> Color {
        switch t {
        case .grass: return Color(hex: 0xA9C48A)
        case .savanna: return Color(hex: 0xC9B46E)
        case .dirt: return Color(hex: 0xA9825C)
        case .sand: return Color(hex: 0xE2CDA3)
        case .rock: return Color(hex: 0xA39C90)
        case .snow: return Color(hex: 0xDCE5EC)
        case .water: return Color(hex: 0x8FBACB)
        case .path: return Color(hex: 0xDCC49A)
        }
    }
}

// MARK: - Painted panel

struct PaintedPanel: ViewModifier {
    var radius: CGFloat = 14
    var opacity: Double = 0.95

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    // Lit from the top right, like everything on the map.
                    .fill(LinearGradient(colors: [Theme.creamLit.opacity(opacity), Theme.cream.opacity(opacity),
                                                  Theme.creamDeep.opacity(opacity)],
                                         startPoint: .topTrailing, endPoint: .bottomLeading))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.outline.opacity(0.8), lineWidth: 0.9)
            )
            .overlay(
                // Warm rim light along the top edge.
                RoundedRectangle(cornerRadius: radius - 1.5, style: .continuous)
                    .trim(from: 0.55, to: 0.95)
                    .stroke(Color.white.opacity(0.55), lineWidth: 1)
                    .padding(1.5)
                    .allowsHitTesting(false)
            )
            .compositingGroup()
            .shadow(color: Theme.outline.opacity(0.34), radius: 3, x: -3, y: 3)
    }
}

extension View {
    func paintedPanel(radius: CGFloat = 14, opacity: Double = 0.95) -> some View {
        modifier(PaintedPanel(radius: radius, opacity: opacity))
    }

    /// Default HUD typography.
    func hudText(_ size: CGFloat = 12, weight: Font.Weight = .regular) -> some View {
        font(.system(size: size, weight: weight, design: .rounded)).foregroundStyle(Theme.ink)
    }
}

/// A recessed area inside a panel (for lists and charts).
struct Well<Content: View>: View {
    var padding: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.well.opacity(0.55)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Theme.outline.opacity(0.12), lineWidth: 0.75))
    }
}

// MARK: - Buttons

struct HUDButtonStyle: ButtonStyle {
    enum Kind { case plain, chip, primary, danger, ghost }
    var kind: Kind = .chip
    var active: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        HUDButtonBody(configuration: configuration, kind: kind, active: active)
    }
}

private struct HUDButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: HUDButtonStyle.Kind
    let active: Bool
    @State private var hovered = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(foreground)
            .padding(.horizontal, kind == .plain || kind == .ghost ? 6 : 10)
            .padding(.vertical, kind == .plain || kind == .ghost ? 4 : 5)
            .background(background)
            .overlay(border)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(enabled ? 1 : 0.45)
            .onHover { hovered = $0 }
            .onChange(of: configuration.isPressed) { _, pressed in if !pressed { UISound.click?() } }
            .animation(.easeOut(duration: 0.12), value: hovered)
    }

    private var foreground: Color {
        switch kind {
        case .primary: return Theme.creamLit
        case .danger: return hovered ? Theme.creamLit : Theme.clay
        default: return active ? Theme.leafDark : Theme.ink
        }
    }

    @ViewBuilder private var background: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        switch kind {
        case .primary:
            shape.fill(LinearGradient(colors: [hovered ? Theme.leaf.opacity(0.9) : Theme.leaf, Theme.leafDark],
                                      startPoint: .topTrailing, endPoint: .bottomLeading))
        case .danger:
            shape.fill(hovered ? Theme.clay : Theme.clay.opacity(0.10))
        case .plain, .ghost:
            shape.fill(active ? Theme.leafLight.opacity(0.8) : (hovered ? Theme.well.opacity(0.8) : .clear))
        case .chip:
            shape.fill(active ? Theme.leafLight : (hovered ? Theme.creamLit : Theme.well.opacity(0.55)))
        }
    }

    @ViewBuilder private var border: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        switch kind {
        case .primary: shape.strokeBorder(Theme.outline.opacity(0.7), lineWidth: 0.8)
        case .danger: shape.strokeBorder(Theme.clay.opacity(0.6), lineWidth: 0.8)
        case .chip: shape.strokeBorder(active ? Theme.leafDark.opacity(0.8) : Theme.outline.opacity(hovered ? 0.35 : 0.18),
                                       lineWidth: active ? 1.2 : 0.75)
        case .plain, .ghost:
            shape.strokeBorder(active ? Theme.leafDark.opacity(0.6) : .clear, lineWidth: 1)
        }
    }
}

extension ButtonStyle where Self == HUDButtonStyle {
    static var hud: HUDButtonStyle { HUDButtonStyle() }
    static func hud(_ kind: HUDButtonStyle.Kind, active: Bool = false) -> HUDButtonStyle {
        HUDButtonStyle(kind: kind, active: active)
    }
}

// MARK: - Meters

/// A rounded 0...1 bar, coloured by how good the value is.
struct MeterBar: View {
    var value: Double
    var color: Color? = nil
    var height: CGFloat = 7

    var body: some View {
        GeometryReader { geo in
            let v = max(0, min(1, value.isFinite ? value : 0))
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.outline.opacity(0.10))
                Capsule()
                    .fill(LinearGradient(colors: [(color ?? Theme.meter(v)).opacity(0.85), color ?? Theme.meter(v)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: max(height, geo.size.width * v))
                    .opacity(v > 0.001 ? 1 : 0)
            }
            .overlay(Capsule().strokeBorder(Theme.outline.opacity(0.22), lineWidth: 0.6))
        }
        .frame(height: height)
    }
}

/// "Hunger ▬▬▬▬▬░░ 72%"
struct NeedRow: View {
    var label: String
    var value: Double
    var labelWidth: CGFloat = 78

    var body: some View {
        HStack(spacing: 8) {
            Text(label).hudText(11).foregroundStyle(Theme.inkSoft)
                .frame(width: labelWidth, alignment: .leading)
            MeterBar(value: value)
            Text("\(Fmt.percent(value))").hudText(10.5, weight: .medium).foregroundStyle(Theme.inkSoft)
                .monospacedDigit()
                .frame(width: 32, alignment: .trailing)
        }
    }
}

struct SectionLabel: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).hudText(10.5, weight: .bold).foregroundStyle(Theme.inkSoft)
            .textCase(nil)
            .padding(.top, 2)
    }
}

/// Label on the left, value on the right.
struct FactRow: View {
    var label: String
    var value: String
    var valueColor: Color = Theme.ink

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).hudText(11.5).foregroundStyle(Theme.inkSoft)
            Spacer(minLength: 8)
            Text(value).hudText(11.5, weight: .semibold).foregroundStyle(valueColor).multilineTextAlignment(.trailing)
        }
    }
}

// MARK: - Sprites and icons

/// A sprite from WildArt, scaled to fit.
struct SpriteThumb: View {
    var key: SpriteKey
    var size: CGFloat

    var body: some View {
        Image(nsImage: SpriteFactory.shared.nsImage(key))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }
}

/// A HUD icon. Uses the painted `UIIcon` sprite once WildArt provides real art, otherwise an SF Symbol.
struct HUDIcon: View {
    var icon: UIIcon
    var size: CGFloat = 16
    var tint: Color = Theme.ink

    var body: some View {
        if SpriteArt.hasPaintedIcons {
            SpriteThumb(key: .icon(icon), size: size)
        } else {
            Image(systemName: SpriteArt.symbol(icon))
                .font(.system(size: size * 0.82, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
        }
    }
}

enum SpriteArt {
    /// The WildArt stub draws every sprite as a translucent pink blob. Until real icons land we use SF Symbols,
    /// so the HUD stays readable. Checked once by sampling the centre pixel of one icon.
    static let hasPaintedIcons: Bool = {
        let img = SpriteFactory.shared.sprite(.icon(.cash)).cgImage
        guard let data = img.dataProvider?.data, let ptr = CFDataGetBytePtr(data) else { return true }
        let bpr = img.bytesPerRow, bpp = img.bitsPerPixel / 8
        guard bpp >= 4 else { return true }
        let i = (img.height / 2) * bpr + (img.width / 2) * bpp
        let r = Int(ptr[i]), g = Int(ptr[i + 1]), b = Int(ptr[i + 2]), a = Int(ptr[i + 3])
        // Premultiplied systemPink at 60%: roughly (153, 33, 54, 153).
        let isPlaceholder = abs(a - 153) < 6 && r > 120 && g < 70 && b < 90
        return !isPlaceholder
    }()

    static func symbol(_ icon: UIIcon) -> String {
        switch icon {
        case .cash: return "banknote"
        case .rating: return "star.fill"
        case .guests: return "person.2.fill"
        case .calendar: return "calendar"
        case .animalHappiness: return "pawprint.fill"
        case .terrain: return "square.3.layers.3d.down.right"
        case .path: return "point.topleft.down.to.point.bottomright.curvepath"
        case .fence: return "square.dashed"
        case .scenery: return "tree.fill"
        case .buildings: return "storefront.fill"
        case .animals: return "pawprint.fill"
        case .staff: return "person.badge.key.fill"
        case .bulldoze: return "hammer.fill"
        case .select: return "cursorarrow"
        case .finances: return "chart.line.uptrend.xyaxis"
        case .goals: return "flag.fill"
        case .save: return "square.and.arrow.down"
        case .pause: return "pause.fill"
        case .play: return "play.fill"
        case .fast: return "forward.fill"
        case .fastest: return "forward.end.alt.fill"
        case .food: return "fork.knife"
        case .warning: return "exclamationmark.triangle.fill"
        }
    }
}

// MARK: - Scrolling

private struct StaticScrollKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// When true, scroll areas lay out as plain stacks. Used for offscreen snapshots (ImageRenderer can't draw
    /// AppKit-backed scroll views).
    var hudStaticScroll: Bool {
        get { self[StaticScrollKey.self] }
        set { self[StaticScrollKey.self] = newValue }
    }
}

/// A ScrollView that only scrolls when its content doesn't fit: it hugs short content and scrolls long content.
struct HUDScroll<Content: View>: View {
    var axis: Axis.Set = .vertical
    /// Optional cap on height.
    var maxHeight: CGFloat? = nil
    @ViewBuilder var content: Content
    @Environment(\.hudStaticScroll) private var isStatic
    @State private var contentSize: CGSize?

    var body: some View {
        if isStatic {
            // What a scroll view would show at its starting position.
            ClipToFit(axis: axis, maxHeight: maxHeight) { content }.clipped()
        } else {
            ScrollView(axis, showsIndicators: false) {
                content.background(GeometryReader { g in
                    Color.clear.preference(key: ContentSizeKey.self, value: g.size)
                })
            }
            .onPreferenceChange(ContentSizeKey.self) { contentSize = $0 }
            .frame(maxWidth: axis == .horizontal ? contentSize?.width : nil,
                   maxHeight: axis == .vertical ? Swift.min(contentSize?.height ?? .infinity, maxHeight ?? .infinity) : maxHeight)
        }
    }
}

private struct ContentSizeKey: PreferenceKey {
    static let defaultValue: CGSize? = nil
    static func reduce(value: inout CGSize?, nextValue: () -> CGSize?) { value = nextValue() ?? value }
}

/// Takes its child's ideal size along `axis`, but no more than proposed; the child keeps its ideal size,
/// pinned to the top leading corner (so wrapping it in `.clipped()` mimics an unscrolled scroll view).
struct ClipToFit: Layout {
    var axis: Axis.Set
    var maxHeight: CGFloat?

    private func ideal(_ s: LayoutSubview, _ proposal: ProposedViewSize) -> CGSize {
        s.sizeThatFits(axis == .vertical ? ProposedViewSize(width: proposal.width, height: nil)
                                         : ProposedViewSize(width: nil, height: proposal.height))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let s = subviews.first else { return .zero }
        var size = ideal(s, proposal)
        if axis == .vertical {
            size.height = Swift.min(size.height, proposal.height ?? .infinity, maxHeight ?? .infinity)
        } else {
            size.width = Swift.min(size.width, proposal.width ?? .infinity)
        }
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let s = subviews.first else { return }
        let size = ideal(s, proposal)
        s.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(size))
    }
}
