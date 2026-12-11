import SwiftUI

/// Compact LenSMC-style PrismUI V3 glass popover anchored below the Menu Bar icon.
struct MenuBarPopoverView: View {
    @ObservedObject var bridge: ScalerBridge
    let onOpenStudio: () -> Void
    let onQuit: () -> Void

    var body: some View {
        ZStack {
            PrismV3Background(cornerRadius: 20, showBorder: true)

            VStack(spacing: 11) {
                // Header: Icon + SharpScaler + Version + Live HiDPI/Kext Status Badge
                HStack(spacing: 10) {
                    SharpScalerIconView(size: 36)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text("SharpScaler")
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundColor(PlomaPalette.textPrimary)

                            Text("v2.2")
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .foregroundColor(PlomaPalette.platinum)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(PlomaPalette.silver.opacity(0.16), in: Capsule())
                        }

                        if let d = bridge.activeDisplay {
                            Text("\(d.name) · \(d.nativeWidth)×\(d.nativeHeight)")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(PlomaPalette.textSecondary)
                                .lineLimit(1)
                        } else {
                            Text("No Display Detected")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(PlomaPalette.textSecondary)
                        }
                    }

                    Spacer(minLength: 4)

                    if let d = bridge.activeDisplay {
                        PlomaStatusBadge(
                            icon: nil,
                            text: d.isHiDPIActive ? "2× HiDPI" : "1× Direct",
                            color: d.isHiDPIActive ? PlomaPalette.emerald : PlomaPalette.amber,
                            pulsingDot: true
                        )
                    }
                }

                // 3-Pill Telemetry Strip (UI Size · Render Buffer · Native Panel)
                if let d = bridge.activeDisplay {
                    HStack(spacing: 7) {
                        telemetryPill(
                            icon: "macwindow",
                            value: "\(d.activeWidth)×\(d.activeHeight)",
                            label: "UI Size",
                            color: PlomaPalette.platinum
                        )
                        telemetryPill(
                            icon: d.isHiDPIActive ? "sparkles" : "square.dashed",
                            value: "\(d.activePixelWidth)×\(d.activePixelHeight)",
                            label: d.isHiDPIActive ? "2× Retina" : "1× Render",
                            color: d.isHiDPIActive ? PlomaPalette.emerald : PlomaPalette.amber
                        )
                        telemetryPill(
                            icon: "gauge.medium",
                            value: bridge.igpuPercent.map { "\($0)%" } ?? "\(bridge.effectiveNativeWidth)×\(bridge.effectiveNativeHeight)",
                            label: bridge.igpuVramMB.map { "iGPU · \($0)MB" } ?? "Panel",
                            color: (bridge.igpuPercent ?? 0) > 65 ? PlomaPalette.amber : PlomaPalette.sky
                        )
                    }
                }

                // Target UI Resolution Grid (2x3 clean LenSMC tiles)
                if let d = bridge.activeDisplay {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Image(systemName: "viewfinder")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(PlomaPalette.platinum)
                            Text("Target UI Resolution")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(PlomaPalette.textPrimary)
                            Spacer()
                            if !d.hasAnyHiDPI {
                                Text(d.overrideInstalled ? "Reboot to enable 2×" : "HiDPI not installed")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(PlomaPalette.amber)
                            } else {
                                Text("Native 2× Ready")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(PlomaPalette.emerald)
                            }
                        }

                        LazyVGrid(
                            columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)],
                            spacing: 7
                        ) {
                            ForEach(d.options) { opt in
                                let isActive = (d.activeWidth == opt.width && d.activeHeight == opt.height)
                                resolutionTile(opt: opt, isActive: isActive) {
                                    bridge.selectResolution(opt)
                                }
                            }
                        }

                        if !d.hasAnyHiDPI && !d.overrideInstalled {
                            Button {
                                bridge.installNativeHiDPI()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "wand.and.stars")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text(bridge.isBusy ? "Installing Profile…" : "Install Native HiDPI Profile")
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .foregroundColor(PlomaPalette.obsidian)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(LinearGradient(colors: [Color.white, PlomaPalette.silver], startPoint: .topLeading, endPoint: .bottomTrailing))
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(bridge.isBusy)
                        }
                    }
                    .padding(10)
                    .background(PlomaPalette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PlomaPalette.border, lineWidth: 1))
                }

                // Quick Hardware Pipe Scaler Card (when SharpScaler.kext is loaded)
                if bridge.kext.connected {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Image(systemName: "cpu")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(PlomaPalette.platinum)
                            Text("Intel Pipe Scaler")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(PlomaPalette.textPrimary)
                            Spacer()
                            Text(bridge.kext.version)
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundColor(PlomaPalette.textMuted)
                        }

                        PlomaSegmentedBar(
                            items: [
                                .init(id: FilterChoice.medium, title: "Medium"),
                                .init(id: FilterChoice.edge, title: "Edge"),
                                .init(id: FilterChoice.hqEdge, title: "HQ"),
                                .init(id: FilterChoice.bilinear, title: "Bilinear")
                            ],
                            selected: bridge.activeFilterChoice,
                            tint: PlomaPalette.silver
                        ) { choice in
                            bridge.setFilter(choice)
                        }

                        PlomaSegmentedBar(
                            items: [
                                .init(id: 0, title: "Fullscreen", icon: "arrow.up.left.and.arrow.down.right"),
                                .init(id: 1, title: "1:1", icon: "dot.square", disabled: !bridge.kext.supportsGeometry),
                                .init(id: 2, title: "Int k×", icon: "grid", disabled: !bridge.kext.supportsGeometry)
                            ],
                            selected: bridge.kext.activeGeom,
                            tint: PlomaPalette.silver
                        ) { geom in
                            bridge.setGeometry(geom)
                        }
                    }
                    .padding(10)
                    .background(PlomaPalette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PlomaPalette.border, lineWidth: 1))
                }

                // Quick iGPU Performance Turbo strip
                HStack(spacing: 8) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(bridge.igpuTurbo ? PlomaPalette.emerald : PlomaPalette.amber)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("iGPU Performance Turbo")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(PlomaPalette.textPrimary)
                        Text(bridge.reduceTransparencyActive ? "Liquid Glass blur OFF · LoDPI speed" : "Cuts animations & Tahoe blur load")
                            .font(.system(size: 9.5))
                            .foregroundColor(PlomaPalette.textMuted)
                            .lineLimit(1)
                    }
                    Spacer()
                    PlomaPillToggle(isOn: bridge.igpuTurbo, tint: PlomaPalette.emerald) { on in
                        bridge.setIGPUTurbo(on)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(PlomaPalette.surface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(PlomaPalette.border, lineWidth: 1))

                // Footer Actions (matching LenSMC: Open Studio + Refresh + Quit)
                HStack(spacing: 7) {
                    Button(action: onOpenStudio) {
                        HStack(spacing: 5) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Open Studio")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundColor(PlomaPalette.obsidian)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7.5)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(LinearGradient(colors: [Color.white, PlomaPalette.silver], startPoint: .topLeading, endPoint: .bottomTrailing))
                        )
                    }
                    .buttonStyle(.plain)

                    Button {
                        bridge.refresh()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(PlomaPalette.textSecondary)
                            .frame(width: 32, height: 30)
                            .background(PlomaPalette.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(PlomaPalette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .help("Refresh Display & Kext State")

                    Button(action: onQuit) {
                        Image(systemName: "power")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(PlomaPalette.rose)
                            .frame(width: 32, height: 30)
                            .background(PlomaPalette.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(PlomaPalette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .help("Quit SharpScaler")
                }
            }
            .padding(14)
        }
        .frame(width: 356)
    }

    private func telemetryPill(icon: String, value: String, label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(color)
                Text(label)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(PlomaPalette.textMuted)
            }
            Text(value)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundColor(PlomaPalette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(PlomaPalette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PlomaPalette.border, lineWidth: 1))
    }

    private func resolutionTile(opt: DisplayResolutionOption, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(opt.label)
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(isActive ? PlomaPalette.obsidian : PlomaPalette.textPrimary)
                    Text(opt.isNative ? "Native 100%" : "UI \(opt.uiScalePercent)% · \(opt.efficiencyTag)")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(isActive ? PlomaPalette.obsidian.opacity(0.75) : PlomaPalette.textMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: 2)
                if opt.hasHiDPI {
                    Text(opt.isHardwareScaledHiDPI ? "HW 2×" : "GPU 2×")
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
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        isActive
                            ? AnyShapeStyle(LinearGradient(colors: [Color.white, PlomaPalette.silver], startPoint: .topLeading, endPoint: .bottomTrailing))
                            : AnyShapeStyle(PlomaPalette.obsidian)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(isActive ? Color.white.opacity(0.25) : PlomaPalette.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
