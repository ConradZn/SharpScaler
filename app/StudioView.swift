import SwiftUI

/// Full LenSMC-style PrismUI V3 Studio window for SharpScaler v2.0.
struct StudioView: View {
    @ObservedObject var bridge: ScalerBridge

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
                                Text("\(d.name) · Native \(d.nativeWidth)×\(d.nativeHeight) · ID \(d.vendorProductTag)")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundColor(PlomaPalette.textSecondary)
                            }
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 5) {
                            if let d = bridge.activeDisplay {
                                PlomaStatusBadge(
                                    icon: d.isHiDPIActive ? "sparkles" : nil,
                                    text: d.isHiDPIActive ? "Native 2× HiDPI" : "1× Direct",
                                    color: d.isHiDPIActive ? PlomaPalette.emerald : PlomaPalette.amber,
                                    pulsingDot: !d.isHiDPIActive
                                )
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
                                    text: bridge.kext.connected ? "Kext \(bridge.kext.version)" : "App-Only",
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
                                    Label("Display Scaling & Native HiDPI", systemImage: "display")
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
                                        Text("NATIVE PANEL RESOLUTION (RENDER TARGET)")
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundColor(PlomaPalette.textMuted)
                                        Spacer()
                                        Text("Active Panel: \(bridge.effectiveNativeWidth)×\(bridge.effectiveNativeHeight)")
                                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                            .foregroundColor(PlomaPalette.sky)
                                    }

                                    PlomaSegmentedBar(
                                        items: nativePresets.map { preset in
                                            let tag = preset.1 == 0 ? "Auto (\(d.nativeWidth)×\(d.nativeHeight))" : preset.0
                                            return .init(id: preset.1, title: tag)
                                        },
                                        selected: bridge.customNativeWidth,
                                        tint: PlomaPalette.silver
                                    ) { width in
                                        if let match = nativePresets.first(where: { $0.1 == width }) {
                                            bridge.setNativeOutput(match.1, match.2)
                                        }
                                    }
                                }

                                // Step 2: Target Larger UI Resolution
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text("TARGET UI RESOLUTION (LARGER UI + CRISP 2× RETINA)")
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundColor(PlomaPalette.textMuted)
                                        Spacer()
                                        Text("Single-pass iGPU · Zero mirroring")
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
                                             ? "Native 2× HiDPI Modes Active"
                                             : (d.overrideInstalled ? "Native HiDPI Profile Installed — Reboot Once" : "Unlock Native 2× HiDPI Modes (No Virtual Display)"))
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundColor(d.hasAnyHiDPI ? PlomaPalette.emerald : PlomaPalette.textPrimary)

                                        Text("Writes Apple-native scale-resolutions for \(d.vendorProductTag) — zero mirroring overhead, optimal for Intel iGPU.")
                                            .font(.system(size: 10.5))
                                            .foregroundColor(PlomaPalette.textSecondary)
                                    }

                                    Spacer(minLength: 8)

                                    if d.overrideInstalled {
                                        Button {
                                            bridge.restoreOriginalDisplay()
                                        } label: {
                                            Text("Restore")
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundColor(PlomaPalette.textSecondary)
                                                .padding(.horizontal, 11)
                                                .padding(.vertical, 7)
                                                .background(PlomaPalette.obsidian, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(PlomaPalette.border, lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(bridge.isBusy)
                                    }

                                    Button {
                                        bridge.installNativeHiDPI()
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: d.overrideInstalled ? "arrow.triangle.2.circlepath" : "sparkles")
                                                .font(.system(size: 11, weight: .semibold))
                                            Text(d.overrideInstalled ? "Update HiDPI" : "Install HiDPI")
                                                .font(.system(size: 11.5, weight: .semibold))
                                        }
                                        .foregroundColor(PlomaPalette.obsidian)
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 7.5)
                                        .background(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .fill(LinearGradient(colors: [Color.white, PlomaPalette.silver], startPoint: .topLeading, endPoint: .bottomTrailing))
                                        )
                                    }
                                    .buttonStyle(.plain)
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
                                Label("Hardware Intel Pipe Scaler (PS_CTRL)", systemImage: "cpu")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(PlomaPalette.textPrimary)
                                Spacer()
                                Text(bridge.kext.connected ? "Live MMIO via Lilu Kext" : "Optional — Install SharpScaler.kext")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundColor(bridge.kext.connected ? PlomaPalette.emerald : PlomaPalette.textMuted)
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                Text("SCALER FILTER KERNEL (1× MODES)")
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
                                    Text("OUTPUT GEOMETRY (PS_WIN_SZ)")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(PlomaPalette.textMuted)

                                    PlomaSegmentedBar(
                                        items: [
                                            .init(id: 0, title: "Fullscreen"),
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
                                    Text("TEXT SMOOTHING")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(PlomaPalette.textMuted)

                                    PlomaSegmentedBar(
                                        items: [
                                            .init(id: 0, title: "Off"),
                                            .init(id: 1, title: "Light"),
                                            .init(id: 2, title: "Med"),
                                            .init(id: 3, title: "Strong")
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
                                    HStack(spacing: 6) {
                                        Text("iGPU Performance Turbo (LoDPI-Speed HiDPI)")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(PlomaPalette.textPrimary)
                                        if bridge.reduceTransparencyActive {
                                            Text("BLUR OFF")
                                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                                .foregroundColor(PlomaPalette.emerald)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1.5)
                                                .background(PlomaPalette.emerald.opacity(0.15), in: Capsule())
                                        }
                                    }
                                    Text("Disables heavy WindowServer animations, Dock genie & Tahoe Solarium glass blur for smooth UHD 620 FPS.")
                                        .font(.system(size: 10.5))
                                        .foregroundColor(PlomaPalette.textSecondary)
                                }
                                Spacer()
                                if !bridge.reduceTransparencyActive {
                                    Button {
                                        bridge.openAccessibilityDisplay()
                                    } label: {
                                        Text("Blur Setting")
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundColor(PlomaPalette.amber)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 5)
                                            .background(PlomaPalette.amber.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(PlomaPalette.amber.opacity(0.32), lineWidth: 0.8))
                                    }
                                    .buttonStyle(.plain)
                                }
                                PlomaPillToggle(isOn: bridge.igpuTurbo, tint: PlomaPalette.emerald) { on in
                                    bridge.setIGPUTurbo(on)
                                }
                            }

                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Smart Retina Sharpness Boost")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(PlomaPalette.textPrimary)
                                    Text("Auto-applies Intel HQ 7×5 + Edge Enhance (0x91000000) & AppleFontSmoothing=0 on 2× HiDPI.")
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
                                    Text("Start Silently in Menu Bar at Login")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(PlomaPalette.textPrimary)
                                    Text("Applies saved Intel Pipe Scaler profile automatically without Dock icon.")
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
                         ? "Zero scaling cost"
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
        }
        .buttonStyle(.plain)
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
