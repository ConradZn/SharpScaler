import SwiftUI

/// Full LenSMC-style PrismUI V3 Studio window for SharpScaler v2.0.
struct StudioView: View {
    @ObservedObject var bridge: ScalerBridge

    private var t: SharpL10n { bridge.l10n }

    private let nativePresets: [(String, Int, Int)] = [
        ("Auto", 0, 0),
        ("1920×1080", 1920, 1080),
        ("1920×1200", 1920, 1200),
        ("2560×1440", 2560, 1440),
        ("2560×1600", 2560, 1600)
    ]

    var body: some View {
        ZStack {
            PrismV3Background(cornerRadius: 0, showBorder: false)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 14) {
                    // Top Hero Header
                    HStack(spacing: 12) {
                        SharpScalerIconView(size: 46)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 7) {
                                Text("SharpScaler Studio")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(PlomaPalette.textPrimary)

                                Text("v2.2")
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .foregroundColor(PlomaPalette.platinum)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(PlomaPalette.silver.opacity(0.16), in: Capsule())
                            }

                            if let d = bridge.activeDisplay {
                                Text("\(d.name) · \(t.nativeLabel) \(d.nativeWidth)×\(d.nativeHeight) · ID \(d.vendorProductTag)")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundColor(PlomaPalette.textSecondary)
                            }
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 5) {
                            HStack(spacing: 6) {
                                Menu {
                                    ForEach(SharpLang.allCases) { lang in
                                        Button {
                                            bridge.language = lang
                                        } label: {
                                            HStack {
                                                Text(lang.displayName)
                                                if bridge.language == lang {
                                                    Image(systemName: "checkmark")
                                                }
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "globe")
                                            .font(.system(size: 10, weight: .semibold))
                                        Text(bridge.language.shortCode)
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    }
                                    .foregroundColor(PlomaPalette.platinum)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(PlomaPalette.surface, in: Capsule())
                                    .overlay(Capsule().strokeBorder(PlomaPalette.border, lineWidth: 1))
                                    .contentShape(Capsule())
                                }
                                .menuStyle(.borderlessButton)
                                .contentShape(Capsule())
                                .fixedSize()

                                if let d = bridge.activeDisplay {
                                    PlomaStatusBadge(
                                        icon: d.isHiDPIActive ? "sparkles" : nil,
                                        text: d.isHiDPIActive ? t.native2xHiDPI : t.direct1x,
                                        color: d.isHiDPIActive ? PlomaPalette.emerald : PlomaPalette.amber,
                                        pulsingDot: !d.isHiDPIActive
                                    )
                                }
                            }
                            HStack(spacing: 5) {
                                if let pct = bridge.igpuPercent {
                                    PlomaStatusBadge(
                                        icon: "gauge.medium",
                                        text: "iGPU \(pct)%" + (bridge.igpuVramMB.map { " · \($0)MB" } ?? ""),
                                        color: pct > 65 ? PlomaPalette.amber : PlomaPalette.sky
                                    )
                                }
                                PlomaStatusBadge(
                                    icon: "cpu",
                                    text: bridge.kext.connected ? "Kext \(bridge.kext.version)" : t.appOnly,
                                    color: bridge.kext.connected ? PlomaPalette.emerald : PlomaPalette.textMuted
                                )
                            }
                        }
                    }
                    .padding(.top, 4)

                    // CARD 1: Target UI Size + Native Render Output + Zero-Overhead Native HiDPI
                    if let d = bridge.activeDisplay {
                        PlomaBentoCard(accentGlow: d.isHiDPIActive ? PlomaPalette.emerald : PlomaPalette.prismCyan, padding: 15) {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Label(t.displayScalingTitle, systemImage: "display")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(PlomaPalette.textPrimary)

                                    Spacer()

                                    if bridge.displays.count > 1 {
                                        Picker("", selection: $bridge.selectedDisplayID) {
                                            ForEach(bridge.displays) { item in
                                                Text("\(item.name) (\(item.nativeWidth)×\(item.nativeHeight))")
                                                    .tag(item.displayID)
                                            }
                                        }
                                        .labelsHidden()
                                        .frame(width: 210)
                                    }
                                }

                                // Step 1: Native Panel Render Target
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(t.nativePanelHeader)
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundColor(PlomaPalette.textMuted)
                                        Spacer()
                                        Text("\(t.activePanelPrefix): \(bridge.effectiveNativeWidth)×\(bridge.effectiveNativeHeight)")
                                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                            .foregroundColor(PlomaPalette.sky)
                                    }

                                    PlomaSegmentedBar(
                                        items: nativePresets.map { preset in
                                            let tag = preset.1 == 0 ? "Auto (\(d.nativeWidth)×\(d.nativeHeight))" : preset.0
                                            return .init(id: "\(preset.1)x\(preset.2)", title: tag)
                                        },
                                        selected: "\(bridge.customNativeWidth)x\(bridge.customNativeHeight)",
                                        tint: PlomaPalette.silver
                                    ) { key in
                                        if let match = nativePresets.first(where: { "\($0.1)x\($0.2)" == key }) {
                                            bridge.setNativeOutput(match.1, match.2)
                                        }
                                    }
                                }

                                // Step 2: Target Larger UI Resolution
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(t.targetUiHeader)
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundColor(PlomaPalette.textMuted)
                                        Spacer()
                                        Text(t.singlePassTag)
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundColor(PlomaPalette.emerald)
                                    }

                                    LazyVGrid(
                                        columns: [
                                            GridItem(.flexible(), spacing: 8),
                                            GridItem(.flexible(), spacing: 8),
                                            GridItem(.flexible(), spacing: 8)
                                        ],
                                        spacing: 8
                                    ) {
                                        ForEach(d.options) { opt in
                                            let isActive = (d.activeWidth == opt.width && d.activeHeight == opt.height)
                                            studioResolutionTile(opt: opt, isActive: isActive) {
                                                bridge.selectResolution(opt)
                                            }
                                        }
                                    }
                                }

                                // Native HiDPI Override Installer Bar (universal for all Intel / AMD / Apple Macs)
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(d.hasAnyHiDPI
                                             ? t.hidpiActiveTitle
                                             : (d.overrideInstalled ? t.hidpiRebootTitle : t.hidpiUnlockTitle))
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundColor(d.hasAnyHiDPI ? PlomaPalette.emerald : PlomaPalette.textPrimary)

                                        Text(t.hidpiOverrideDesc(d.vendorProductTag))
                                            .font(.system(size: 10.5))
                                            .foregroundColor(PlomaPalette.textSecondary)
                                    }

                                    Spacer(minLength: 8)

                                    if d.overrideInstalled {
                                        Button {
                                            bridge.restoreOriginalDisplay()
                                        } label: {
                                            Text(t.restoreBtn)
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundColor(PlomaPalette.textSecondary)
                                                .padding(.horizontal, 11)
                                                .padding(.vertical, 7)
                                                .background(PlomaPalette.obsidian, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(PlomaPalette.border, lineWidth: 1))
                                                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                        .disabled(bridge.isBusy)
                                    }

                                    Button {
                                        bridge.installNativeHiDPI()
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: d.overrideInstalled ? "arrow.triangle.2.circlepath" : "sparkles")
                                                .font(.system(size: 11, weight: .semibold))
                                            Text(d.overrideInstalled ? t.updateHiDPIBtn : t.installHiDPIBtn)
                                                .font(.system(size: 11.5, weight: .semibold))
                                        }
                                        .foregroundColor(PlomaPalette.obsidian)
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 7.5)
                                        .background(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .fill(LinearGradient(colors: [Color.white, PlomaPalette.silver], startPoint: .topLeading, endPoint: .bottomTrailing))
                                        )
                                        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                    .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    .disabled(bridge.isBusy)
                                }
                                .padding(10)
                                .background(PlomaPalette.obsidian.opacity(0.75), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PlomaPalette.border, lineWidth: 1))
                            }
                        }
                    }

                    // CARD 2: Hardware Intel Pipe Scaler (SharpScaler.kext) + Text Smoothing
                    PlomaBentoCard(accentGlow: bridge.kext.connected ? PlomaPalette.sky : nil, padding: 15) {
                        VStack(alignment: .leading, spacing: 11) {
                            HStack {
                                Label(t.pipeScalerTitle, systemImage: "cpu")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(PlomaPalette.textPrimary)
                                Spacer()
                                Text(bridge.kext.connected ? t.kextConnectedSub : t.kextOptionalSub)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundColor(bridge.kext.connected ? PlomaPalette.emerald : PlomaPalette.textMuted)
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                Text(t.filterKernelHeader)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(PlomaPalette.textMuted)

                                PlomaSegmentedBar(
                                    items: [
                                        .init(id: FilterChoice.medium, title: "Medium 7×5"),
                                        .init(id: FilterChoice.edge, title: "Edge Enhance"),
                                        .init(id: FilterChoice.hqEdge, title: "HQ 7×5"),
                                        .init(id: FilterChoice.bilinear, title: "Bilinear"),
                                        .init(id: FilterChoice.nearest, title: "Nearest (ICL)", disabled: !bridge.kext.supportsNearestCoef)
                                    ],
                                    selected: bridge.activeFilterChoice,
                                    tint: PlomaPalette.silver,
                                    disabled: !bridge.kext.connected
                                ) { choice in
                                    bridge.setFilter(choice)
                                }
                            }

                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(t.geometryHeader)
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(PlomaPalette.textMuted)

                                    PlomaSegmentedBar(
                                        items: [
                                            .init(id: 0, title: t.fullscreenLabel),
                                            .init(id: 1, title: "1:1 Center", disabled: !bridge.kext.supportsGeometry),
                                            .init(id: 2, title: "Integer k×", disabled: !bridge.kext.supportsGeometry)
                                        ],
                                        selected: bridge.kext.activeGeom,
                                        tint: PlomaPalette.silver,
                                        disabled: !bridge.kext.connected
                                    ) { geom in
                                        bridge.setGeometry(geom)
                                    }
                                }

                                VStack(alignment: .leading, spacing: 5) {
                                    Text(t.textSmoothingHeader)
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(PlomaPalette.textMuted)

                                    PlomaSegmentedBar(
                                        items: [
                                            .init(id: 0, title: t.smoothOff),
                                            .init(id: 1, title: t.smoothLight),
                                            .init(id: 2, title: t.smoothMed),
                                            .init(id: 3, title: t.smoothStrong)
                                        ],
                                        selected: bridge.fontSmoothing,
                                        tint: PlomaPalette.silver
                                    ) { lvl in
                                        bridge.setFontSmoothing(lvl)
                                    }
                                }
                            }
                        }
                    }

                    // CARD 3: System & Live Telemetry
                    PlomaBentoCard(padding: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t.smartBoostTitle)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(PlomaPalette.textPrimary)
                                    Text(t.smartBoostDesc)
                                        .font(.system(size: 10.5))
                                        .foregroundColor(PlomaPalette.textSecondary)
                                }
                                Spacer()
                                PlomaPillToggle(isOn: bridge.smartRetinaBoost, tint: PlomaPalette.emerald) { on in
                                    bridge.setSmartRetinaBoost(on)
                                }
                            }

                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t.launchAtLoginTitle)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(PlomaPalette.textPrimary)
                                    Text(t.launchAtLoginDesc)
                                        .font(.system(size: 10.5))
                                        .foregroundColor(PlomaPalette.textSecondary)
                                }
                                Spacer()
                                PlomaPillToggle(isOn: bridge.launchAtLogin) { on in
                                    bridge.setLaunchAtLogin(on)
                                }
                            }

                            // Feedback strip
                            HStack(spacing: 7) {
                                Image(systemName: bridge.feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundColor(bridge.feedbackIsError ? PlomaPalette.amber : PlomaPalette.emerald)
                                Text(bridge.feedbackText)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(PlomaPalette.textPrimary)
                                    .lineLimit(2)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(PlomaPalette.obsidian, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(PlomaPalette.border, lineWidth: 1))

                            // Hardware telemetry readout
                            VStack(alignment: .leading, spacing: 3) {
                                if let d = bridge.activeDisplay {
                                    telemetryRow("DISPLAY", "\(d.name) (\(d.vendorProductTag)) · Active \(d.activeWidth)×\(d.activeHeight) @ \(String(format: "%.0fx", d.scaleFactor)) (\(d.activePixelWidth)×\(d.activePixelHeight))")
                                }
                                telemetryRow("PIPE_SRCSZ", bridge.kext.pipeSrcSz)
                                telemetryRow("PS_1A", bridge.kext.ps1a)
                                telemetryRow("HW CAPS", bridge.kext.capabilities)
                            }
                            .padding(9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlomaPalette.obsidian.opacity(0.85), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(PlomaPalette.border, lineWidth: 1))
                        }
                    }
                }
                .padding(18)
            }
        }
        .frame(minWidth: 610, minHeight: 650)
    }

    private func studioResolutionTile(opt: DisplayResolutionOption, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(opt.label)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundColor(isActive ? PlomaPalette.obsidian : PlomaPalette.textPrimary)
                    Spacer()
                    if opt.hasHiDPI {
                        Text(opt.isHardwareScaledHiDPI ? "HW PIPE 2×" : "GPU 2×")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundColor(isActive ? PlomaPalette.obsidian : (opt.isHardwareScaledHiDPI ? PlomaPalette.emerald : PlomaPalette.amber))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(
                                (isActive
                                    ? PlomaPalette.obsidian.opacity(0.14)
                                    : (opt.isHardwareScaledHiDPI ? PlomaPalette.emerald.opacity(0.16) : PlomaPalette.amber.opacity(0.16))),
                                in: Capsule()
                            )
                    } else if opt.isNative {
                        Text("NATIVE")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundColor(isActive ? PlomaPalette.obsidian : PlomaPalette.sky)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(
                                (isActive ? PlomaPalette.obsidian.opacity(0.14) : PlomaPalette.sky.opacity(0.16)),
                                in: Capsule()
                            )
                    }
                }

                Text(opt.isNative
                     ? "100% UI · 1:1 Panel"
                     : "\(opt.uiScalePercent)% UI · 2× \(opt.backingLabel)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(isActive ? PlomaPalette.obsidian.opacity(0.78) : PlomaPalette.textSecondary)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Circle()
                        .fill(opt.isNative ? PlomaPalette.sky : (opt.hidpiBackingMpx <= 4.3 ? PlomaPalette.emerald : PlomaPalette.amber))
                        .frame(width: 5.5, height: 5.5)
                    Text(opt.isNative
                         ? t.zeroScalingCost
                         : String(format: "%.1f Mpx · %@", opt.hidpiBackingMpx, opt.efficiencyTag))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(isActive ? PlomaPalette.obsidian.opacity(0.72) : PlomaPalette.textMuted)
                        .lineLimit(1)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        isActive
                            ? AnyShapeStyle(LinearGradient(colors: [Color.white, PlomaPalette.silver], startPoint: .topLeading, endPoint: .bottomTrailing))
                            : AnyShapeStyle(PlomaPalette.obsidian)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isActive ? Color.white.opacity(0.28) : PlomaPalette.border, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func telemetryRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundColor(PlomaPalette.textMuted)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .font(.system(size: 9.5, weight: .regular, design: .monospaced))
                .foregroundColor(PlomaPalette.textSecondary)
                .lineLimit(2)
                .textSelection(.enabled)
        }
    }
}
