import SwiftUI
import AppKit

/// PrismUI V3 midnight obsidian + subtle spectral background wash & brushed-silver controls (matching LenSMC).
enum PlomaPalette {
    static let obsidian = Color(red: 0.0353, green: 0.0353, blue: 0.0353)     // #090909
    static let surface = Color(red: 0.0784, green: 0.0784, blue: 0.0863)      // #141416
    static let surface2 = Color(red: 0.1020, green: 0.1020, blue: 0.1176)     // #1A1A1E
    static let border = Color.white.opacity(0.09)
    static let borderBright = Color.white.opacity(0.17)

    static let textPrimary = Color(red: 0.949, green: 0.949, blue: 0.941)     // #F2F2F0
    static let textSecondary = Color(red: 0.635, green: 0.635, blue: 0.660)   // #A2A2A8
    static let textMuted = Color(red: 0.440, green: 0.440, blue: 0.470)       // #707078

    // Subtle Pearl Opal background-only tints (#D9E6FF -> #E5DCFF -> #F5E6DC)
    static let prismCyan = Color(red: 0.851, green: 0.902, blue: 1.000)       // #D9E6FF
    static let prismMist = Color(red: 0.898, green: 0.863, blue: 1.000)       // #E5DCFF
    static let prismPeach = Color(red: 0.961, green: 0.902, blue: 0.863)      // #F5E6DC

    // Brushed Silver Chrome tokens
    static let silver = Color(red: 0.831, green: 0.839, blue: 0.867)          // #D4D6DD
    static let chrome = Color(red: 0.541, green: 0.557, blue: 0.616)          // #8A8E9D
    static let platinum = Color(red: 0.957, green: 0.965, blue: 0.980)        // #F4F6FA
    static let emerald = Color(red: 0.224, green: 0.851, blue: 0.541)         // #39D98A
    static let amber = Color(red: 0.980, green: 0.729, blue: 0.278)           // #FABA47
    static let rose = Color(red: 0.984, green: 0.400, blue: 0.545)            // #FB668B
    static let sky = Color(red: 0.345, green: 0.733, blue: 0.992)             // #58BBFD
}

struct PrismV3Background: View {
    var cornerRadius: CGFloat = 20
    var showBorder: Bool = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            shape.fill(PlomaPalette.obsidian.opacity(cornerRadius > 0 ? 0.97 : 1.0))

            RadialGradient(
                colors: [PlomaPalette.prismCyan.opacity(0.068), Color.clear],
                center: .bottomLeading,
                startRadius: 8,
                endRadius: cornerRadius > 0 ? 240 : 520
            )
            .clipShape(shape)

            RadialGradient(
                colors: [PlomaPalette.prismMist.opacity(0.052), Color.clear],
                center: .bottom,
                startRadius: 6,
                endRadius: cornerRadius > 0 ? 190 : 380
            )
            .clipShape(shape)

            RadialGradient(
                colors: [PlomaPalette.prismPeach.opacity(0.058), Color.clear],
                center: .bottomTrailing,
                startRadius: 8,
                endRadius: cornerRadius > 0 ? 240 : 520
            )
            .clipShape(shape)

            if showBorder && cornerRadius > 0 {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color(red: 0.880, green: 0.920, blue: 1.0).opacity(0.18),
                            Color(red: 0.880, green: 0.920, blue: 1.0).opacity(0.06)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            }
        }
    }
}

struct PlomaBentoCard<Content: View>: View {
    let accentGlow: Color?
    let padding: CGFloat
    @ViewBuilder let content: () -> Content

    init(accentGlow: Color? = nil, padding: CGFloat = 14, @ViewBuilder content: @escaping () -> Content) {
        self.accentGlow = accentGlow
        self.padding = padding
        self.content = content
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(PlomaPalette.surface)
                .overlay {
                    if let glow = accentGlow {
                        RadialGradient(
                            colors: [glow.opacity(0.12), Color.clear],
                            center: .topTrailing,
                            startRadius: 6,
                            endRadius: 210
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    (accentGlow ?? Color.white).opacity(accentGlow != nil ? 0.22 : 0.10),
                                    Color.white.opacity(0.05)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )

            content()
                .padding(padding)
        }
    }
}

struct PlomaPillToggle: View {
    let isOn: Bool
    var tint: Color = PlomaPalette.silver
    var disabled: Bool = false
    let action: (Bool) -> Void

    var body: some View {
        Button {
            guard !disabled else { return }
            action(!isOn)
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(
                        isOn
                            ? AnyShapeStyle(LinearGradient(colors: [PlomaPalette.chrome, tint], startPoint: .leading, endPoint: .trailing))
                            : AnyShapeStyle(Color.white.opacity(0.11))
                    )
                    .frame(width: 40, height: 22)
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(isOn ? tint.opacity(0.55) : Color.white.opacity(0.10), lineWidth: 0.8)
                    )

                Circle()
                    .fill(isOn ? PlomaPalette.obsidian : Color.white)
                    .frame(width: 16, height: 16)
                    .shadow(color: Color.black.opacity(0.35), radius: 2, y: 1)
                    .padding(3)
            }
            .contentShape(Capsule(style: .continuous))
            .animation(.spring(response: 0.22, dampingFraction: 0.82), value: isOn)
        }
        .buttonStyle(.plain)
        .contentShape(Capsule(style: .continuous))
        .opacity(disabled ? 0.38 : 1.0)
    }
}

struct PlomaSegmentedBar<Option: Hashable>: View {
    struct Item: Identifiable {
        let id: Option
        let title: String
        let icon: String?
        let disabled: Bool

        init(id: Option, title: String, icon: String? = nil, disabled: Bool = false) {
            self.id = id
            self.title = title
            self.icon = icon
            self.disabled = disabled
        }
    }

    let items: [Item]
    let selected: Option
    var tint: Color = PlomaPalette.silver
    var disabled: Bool = false
    let onSelect: (Option) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let isSelected = (item.id == selected)
                let isItemDisabled = disabled || item.disabled
                Button {
                    guard !isItemDisabled else { return }
                    onSelect(item.id)
                } label: {
                    HStack(spacing: 4) {
                        if let icon = item.icon {
                            Image(systemName: icon)
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        Text(item.title)
                            .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .foregroundColor(isSelected ? PlomaPalette.obsidian : PlomaPalette.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6.5)
                    .padding(.horizontal, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(
                                isSelected
                                    ? AnyShapeStyle(LinearGradient(colors: [Color.white, tint], startPoint: .topLeading, endPoint: .bottomTrailing))
                                    : AnyShapeStyle(Color.white.opacity(0.001))
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(isSelected ? Color.white.opacity(0.18) : Color.clear, lineWidth: 0.8)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .opacity(isItemDisabled ? 0.35 : 1.0)
                }
                .buttonStyle(.plain)
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
        }
        .padding(3.5)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(PlomaPalette.obsidian)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(PlomaPalette.border, lineWidth: 1)
                )
        )
        .opacity(disabled ? 0.5 : 1.0)
    }
}

struct PlomaStatusBadge: View {
    let icon: String?
    let text: String
    let color: Color
    var pulsingDot: Bool = false

    var body: some View {
        HStack(spacing: 5) {
            if pulsingDot {
                Circle()
                    .fill(color)
                    .frame(width: 6.5, height: 6.5)
                    .shadow(color: color.opacity(0.8), radius: 3)
            } else if let icon = icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(color)
            }
            Text(text)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(PlomaPalette.textPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(color.opacity(0.14))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(color.opacity(0.32), lineWidth: 0.8)
                )
        )
    }
}

struct SharpScalerIconView: View {
    var size: CGFloat = 36

    private static let cachedBundleIcon: NSImage? = {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns") {
            return NSImage(contentsOf: url)
        }
        return NSApp.applicationIconImage
    }()

    var body: some View {
        Group {
            if let img = Self.cachedBundleIcon {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size / 0.805, height: size / 0.805)
            } else {
                RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                    .fill(PlomaPalette.surface2)
                    .overlay(
                        Text("SS")
                            .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
                            .foregroundColor(PlomaPalette.platinum)
                    )
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.265, style: .continuous))
        .shadow(color: Color.black.opacity(0.35), radius: 4, y: 2)
    }
}
