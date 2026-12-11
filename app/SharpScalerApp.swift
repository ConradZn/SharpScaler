import Cocoa
import IOKit

struct ScalerStatus {
    let connected: Bool
    let version: String
    let capabilities: String
    let config: String
    let pipeSrcSz: String
    let ps1a: String
    let applied: String
    let activeFilter: Int
    let activeHq: Bool
    let activeGeom: Int
    let supportsGeometry: Bool
    let supportsNearestCoef: Bool
}

struct SavedProfile {
    static let defaults = UserDefaults(suiteName: "org.sharpscaler.SharpScalerApp") ?? .standard
    static let kFilter = "savedFilter"
    static let kHq     = "savedHq"
    static let kGeom   = "savedGeom"
    static let kHiDPIW = "savedHiDPIWidth"
    static let kHiDPIH = "savedHiDPIHeight"

    static var filter: Int {
        get { defaults.object(forKey: kFilter) as? Int ?? 2 }
        set { defaults.set(newValue, forKey: kFilter) }
    }
    static var hq: Bool {
        get { defaults.bool(forKey: kHq) }
        set { defaults.set(newValue, forKey: kHq) }
    }
    static var geom: Int {
        get { defaults.object(forKey: kGeom) as? Int ?? 0 }
        set { defaults.set(newValue, forKey: kGeom) }
    }
    static var hidpiWidth: Int {
        get { defaults.integer(forKey: kHiDPIW) }
        set { defaults.set(newValue, forKey: kHiDPIW) }
    }
    static var hidpiHeight: Int {
        get { defaults.integer(forKey: kHiDPIH) }
        set { defaults.set(newValue, forKey: kHiDPIH) }
    }
}

final class LaunchAgentManager {
    static let label = "org.sharpscaler.apply"
    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func setEnabled(_ enabled: Bool) -> Bool {
        let fm = FileManager.default
        if !enabled {
            try? fm.removeItem(at: plistURL)
            return true
        }
        guard let execPath = Bundle.main.executablePath else { return false }
        let dir = plistURL.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [execPath, "--background"],
            "RunAtLoad": true,
            "KeepAlive": false
        ]
        guard let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) else {
            return false
        }
        do {
            try data.write(to: plistURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}

final class SharpScalerIOKit {
    static func findService() -> io_service_t {
        let matching = IOServiceMatching("SharpScaler")
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        if service != IO_OBJECT_NULL { return service }
        return IOServiceGetMatchingService(kIOMainPortDefault, IOServiceNameMatching("SharpScaler"))
    }

    static func readStatus() -> ScalerStatus {
        let service = findService()
        guard service != IO_OBJECT_NULL else {
            return ScalerStatus(
                connected: false,
                version: "-",
                capabilities: "-",
                config: "SharpScaler.kext is not loaded (check OpenCore config.plist)",
                pipeSrcSz: "-",
                ps1a: "-",
                applied: "-",
                activeFilter: 0,
                activeHq: false,
                activeGeom: 0,
                supportsGeometry: false,
                supportsNearestCoef: false
            )
        }
        defer { IOObjectRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        let kr = IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0)
        guard kr == KERN_SUCCESS, let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
            return ScalerStatus(
                connected: true,
                version: "?",
                capabilities: "-",
                config: "Failed to read IORegistry properties (0x\(String(kr, radix: 16)))",
                pipeSrcSz: "-",
                ps1a: "-",
                applied: "-",
                activeFilter: 0,
                activeHq: false,
                activeGeom: 0,
                supportsGeometry: false,
                supportsNearestCoef: false
            )
        }

        let version = dict["VersionInfo"] as? String ?? "?"
        let capabilities = dict["SS_Capabilities"] as? String ?? "-"
        let supportsGeometry = (dict["SS_Capabilities"] as? String) != nil
        let config = dict["SS_Config"] as? String ?? "-"
        let pipeSrcSz = dict["SS_PipeSrcSz"] as? String ?? "-"
        let ps1a = dict["SS_Ps1A"] as? String ?? "-"
        let applied = dict["SS_Applied"] as? String ?? "(no changes yet)"

        var activeFilter = 0
        if ps1a.contains("filter=0(") { activeFilter = 1 }
        else if ps1a.contains("filter=1(") { activeFilter = 4 }
        else if ps1a.contains("filter=2(") { activeFilter = 2 }
        else if ps1a.contains("filter=3(") { activeFilter = 3 }

        let activeHq = ps1a.contains("mode=1(")

        var activeGeom = 0
        if config.contains("geom=centered-1:1(1)") { activeGeom = 1 }
        else if config.contains("geom=integer-scale(2)") { activeGeom = 2 }

        let supportsNearestCoef = capabilities.contains("programmedCoef=1")

        return ScalerStatus(
            connected: true,
            version: version,
            capabilities: capabilities,
            config: config,
            pipeSrcSz: pipeSrcSz,
            ps1a: ps1a,
            applied: applied,
            activeFilter: activeFilter,
            activeHq: activeHq,
            activeGeom: activeGeom,
            supportsGeometry: supportsGeometry,
            supportsNearestCoef: supportsNearestCoef
        )
    }

    static func apply(filter: Int? = nil, hq: Bool? = nil, geometry: Int? = nil) -> (ok: Bool, message: String) {
        let service = findService()
        guard service != IO_OBJECT_NULL else {
            return (false, "SharpScaler service not found. Reboot with SharpScaler.kext enabled.")
        }
        defer { IOObjectRelease(service) }

        let payload = NSMutableDictionary()
        if let filter {
            payload["SS_SetFilter"] = NSNumber(value: filter)
            SavedProfile.filter = filter
        }
        if let hq {
            payload["SS_SetHQ"] = NSNumber(value: hq ? 1 : 0)
            SavedProfile.hq = hq
        }
        if let geometry {
            payload["SS_SetGeometry"] = NSNumber(value: geometry)
            SavedProfile.geom = geometry
        }

        let kr = IORegistryEntrySetCFProperties(service, payload)
        if kr == KERN_SUCCESS {
            return (true, "Applied atomically on next VBlank (~16 ms)")
        }

        let hex = String(UInt32(bitPattern: kr), radix: 16)
        if kr == kIOReturnNotReady {
            return (false, "Kext returned NotReady (0x\(hex)) — change resolution once in Display Settings.")
        }
        if kr == kIOReturnUnsupported {
            return (false, "Nearest-Neighbor COEF requires Intel Gen11 Ice Lake (0x\(hex)).")
        }
        if kr == kIOReturnBadArgument {
            if geometry != nil {
                return (false, "Requires SharpScaler.kext v1.1.0+ in EFI (replace kext & reboot).")
            }
            return (false, "Invalid argument rejected by kext (0x\(hex)).")
        }
        if kr == kIOReturnNotPermitted || kr == kIOReturnNotPrivileged {
            return (false, "Rejected by permissions or -ssoff kill-switch (0x\(hex)).")
        }
        return (false, "IOKit error: 0x\(hex)")
    }
}

final class FontSmoothingHelper {
    static func readLevel() -> Int {
        let proc = Process()
        let pipe = Pipe()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        proc.arguments = ["-currentHost", "read", "-g", "AppleFontSmoothing"]
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let str = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return Int(str) ?? 0
        } catch {
            return 0
        }
    }

    static func writeLevel(_ level: Int) -> Bool {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        proc.arguments = ["-currentHost", "write", "-g", "AppleFontSmoothing", "-int", "\(level)"]
        do {
            try proc.run()
            proc.waitUntilExit()
            return proc.terminationStatus == 0
        } catch {
            return false
        }
    }
}

struct FilterPreset {
    let key: String
    let title: String
    let subtitle: String
    let filter: Int
    let hq: Bool
    let requiresGen11: Bool
}

struct HiDPIPreset {
    let label: String
    let width: Int
    let height: Int
}

final class SharpScalerWindowController: NSWindowController, NSWindowDelegate {
    let hidpiPresets: [HiDPIPreset] = [
        HiDPIPreset(label: "Off", width: 0, height: 0),
        HiDPIPreset(label: "1280×720", width: 1280, height: 720),
        HiDPIPreset(label: "1344×756", width: 1344, height: 756),
        HiDPIPreset(label: "1440×810", width: 1440, height: 810),
        HiDPIPreset(label: "1536×864", width: 1536, height: 864),
        HiDPIPreset(label: "1600×900", width: 1600, height: 900),
    ]

    let presets: [FilterPreset] = [
        FilterPreset(key: "1", title: "1  Medium 7×5 (macOS Default)", subtitle: "0x80000000  •  dynamic / medium-7x5", filter: 1, hq: false, requiresGen11: false),
        FilterPreset(key: "2", title: "2  Edge Enhance (Sharper Edges)", subtitle: "0x81000000  •  dynamic / edge-enhance", filter: 2, hq: false, requiresGen11: false),
        FilterPreset(key: "3", title: "3  HQ 7×5 + Edge Enhance", subtitle: "0x91000000  •  hq-7x5 / edge-enhance", filter: 2, hq: true, requiresGen11: false),
        FilterPreset(key: "4", title: "4  Bilinear (A/B Comparison)", subtitle: "0x81800000  •  dynamic / bilinear", filter: 3, hq: false, requiresGen11: false),
        FilterPreset(key: "5", title: "5  Nearest-Neighbor (Gen11 ICL COEF)", subtitle: "0x80800000  •  programmed 17×7 nearest", filter: 4, hq: false, requiresGen11: true),
    ]

    private var presetButtons: [NSButton] = []
    private let hidpiControl = NSSegmentedControl(labels: ["Off", "1280×720", "1344×756", "1440×810", "1536×864", "1600×900"], trackingMode: .selectOne, target: nil, action: nil)
    private let hidpiStatusLabel = NSTextField(labelWithString: "")
    private let geomControl = NSSegmentedControl(labels: ["Fullscreen", "1:1 Centered", "Integer k×"], trackingMode: .selectOne, target: nil, action: nil)
    private let fontControl = NSSegmentedControl(labels: ["0 Off", "1 Light", "2 Medium", "3 Strong"], trackingMode: .selectOne, target: nil, action: nil)
    private let badgeLabel = NSTextField(labelWithString: "")
    private let feedbackLabel = NSTextField(labelWithString: "Select a Sharp HiDPI preset for crisp 2× Retina text on 1080p, or tune PS_CTRL below.")
    private let detailsView = NSTextView()
    private let floatCheck = NSButton(checkboxWithTitle: "Always on Top", target: nil, action: nil)
    private let autoApplyCheck = NSButton(checkboxWithTitle: "Auto-start in Menu Bar at login (LaunchAgent)", target: nil, action: nil)
    private var timer: Timer?

    init() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 510, height: 690),
            styleMask: [.titled, .closable, .miniaturizable, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.title = "SharpScaler — Sharp HiDPI & Intel Pipe Scaler"
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.center()
        super.init(window: panel)
        panel.delegate = self

        buildUI(in: panel)
        refreshStatus()
        fontControl.selectedSegment = max(0, min(3, FontSmoothingHelper.readLevel()))
        autoApplyCheck.state = LaunchAgentManager.isEnabled ? .on : .off

        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.refreshStatus()
        }

        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let chars = event.charactersIgnoringModifiers?.lowercased() else { return event }
            if let idx = self.presets.firstIndex(where: { $0.key == chars }) {
                self.applyPreset(index: idx)
                return nil
            }
            switch chars {
            case "f": self.applyGeometry(0); return nil
            case "c": self.applyGeometry(1); return nil
            case "i": self.applyGeometry(2); return nil
            default: return event
            }
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func windowWillClose(_ notification: Notification) {
        // Immediately remove Dock icon when the panel is closed while keeping Menu Bar item active.
        NSApp.setActivationPolicy(.accessory)
    }

    private func makeSectionTitle(_ text: String) -> NSTextField {
        let lbl = NSTextField(labelWithString: text)
        lbl.font = NSFont.systemFont(ofSize: 11, weight: .bold)
        lbl.textColor = .secondaryLabelColor
        return lbl
    }

    private func buildUI(in window: NSWindow) {
        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 9
        root.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        root.translatesAutoresizingMaskIntoConstraints = false

        let header = NSStackView()
        header.orientation = .horizontal
        header.alignment = .centerY
        badgeLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        badgeLabel.lineBreakMode = .byTruncatingTail

        floatCheck.state = .on
        floatCheck.target = self
        floatCheck.action = #selector(toggleFloating)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        header.addArrangedSubview(badgeLabel)
        header.addArrangedSubview(spacer)
        header.addArrangedSubview(floatCheck)
        root.addArrangedSubview(header)
        header.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        root.addArrangedSubview(makeSectionTitle("SHARP HiDPI ENGINE (CRISP 2× RETINA → NATIVE 1080p PANEL)"))
        hidpiControl.target = self
        hidpiControl.action = #selector(hidpiChanged(_:))
        hidpiControl.segmentDistribution = .fillEqually
        root.addArrangedSubview(hidpiControl)
        hidpiControl.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        hidpiStatusLabel.font = NSFont.monospacedSystemFont(ofSize: 10.5, weight: .medium)
        hidpiStatusLabel.textColor = .secondaryLabelColor
        root.addArrangedSubview(hidpiStatusLabel)
        hidpiStatusLabel.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        root.addArrangedSubview(makeSectionTitle("HARDWARE PIPE SCALER FILTER (PS_CTRL_1_A)"))
        for (index, preset) in presets.enumerated() {
            let btn = NSButton(title: "", target: self, action: #selector(presetClicked(_:)))
            btn.tag = index
            btn.bezelStyle = .rounded
            btn.controlSize = .large
            btn.alignment = .left
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.heightAnchor.constraint(equalToConstant: 38).isActive = true

            let titleAttr = NSMutableAttributedString(
                string: "\(preset.title)\n",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold),
                    .foregroundColor: NSColor.labelColor
                ]
            )
            titleAttr.append(NSAttributedString(
                string: preset.subtitle,
                attributes: [
                    .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .regular),
                    .foregroundColor: NSColor.secondaryLabelColor
                ]
            ))
            btn.attributedTitle = titleAttr

            root.addArrangedSubview(btn)
            btn.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true
            presetButtons.append(btn)
        }

        root.addArrangedSubview(makeSectionTitle("OUTPUT GEOMETRY (PS_WIN_POS / PS_WIN_SZ)"))
        geomControl.target = self
        geomControl.action = #selector(geometryChanged(_:))
        geomControl.segmentDistribution = .fillEqually
        root.addArrangedSubview(geomControl)
        geomControl.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        root.addArrangedSubview(makeSectionTitle("MACOS 1× TEXT SMOOTHING (AppleFontSmoothing)"))
        fontControl.target = self
        fontControl.action = #selector(fontSmoothingChanged(_:))
        fontControl.segmentDistribution = .fillEqually
        root.addArrangedSubview(fontControl)
        fontControl.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        autoApplyCheck.target = self
        autoApplyCheck.action = #selector(toggleAutoApply)
        root.addArrangedSubview(autoApplyCheck)

        feedbackLabel.font = NSFont.systemFont(ofSize: 11)
        feedbackLabel.textColor = .secondaryLabelColor
        feedbackLabel.lineBreakMode = .byWordWrapping
        feedbackLabel.maximumNumberOfLines = 2
        root.addArrangedSubview(feedbackLabel)
        feedbackLabel.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: 110).isActive = true

        detailsView.isEditable = false
        detailsView.isSelectable = true
        detailsView.font = NSFont.monospacedSystemFont(ofSize: 10, weight: .regular)
        detailsView.textContainerInset = NSSize(width: 6, height: 6)
        detailsView.backgroundColor = NSColor.textBackgroundColor
        detailsView.textColor = NSColor.labelColor
        detailsView.autoresizingMask = [.width]
        scroll.documentView = detailsView

        root.addArrangedSubview(scroll)
        scroll.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        let footer = NSStackView()
        footer.orientation = .horizontal
        footer.alignment = .centerY

        let refreshBtn = NSButton(title: "Refresh", target: self, action: #selector(refreshClicked))
        refreshBtn.bezelStyle = .rounded

        let quitBtn = NSButton(title: "Quit", target: NSApp, action: #selector(NSApplication.terminate(_:)))
        quitBtn.bezelStyle = .rounded

        let fSpacer = NSView()
        fSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        footer.addArrangedSubview(refreshBtn)
        footer.addArrangedSubview(fSpacer)
        footer.addArrangedSubview(quitBtn)
        root.addArrangedSubview(footer)
        footer.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        let container = NSView(frame: window.contentRect(forFrameRect: window.frame))
        container.addSubview(root)
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: container.topAnchor),
            root.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            root.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        window.contentView = container
    }

    @objc private func toggleFloating() {
        window?.level = (floatCheck.state == .on) ? .floating : .normal
    }

    @objc private func toggleAutoApply() {
        let on = (autoApplyCheck.state == .on)
        if LaunchAgentManager.setEnabled(on) {
            feedbackLabel.stringValue = on
                ? "✓ LaunchAgent saved (profile will auto-apply at login)."
                : "✓ LaunchAgent removed."
            feedbackLabel.textColor = .systemGreen
        } else {
            autoApplyCheck.state = on ? .off : .on
            feedbackLabel.stringValue = "⚠ Failed to update LaunchAgent."
            feedbackLabel.textColor = .systemOrange
        }
    }

    @objc private func presetClicked(_ sender: NSButton) { applyPreset(index: sender.tag) }
    @objc private func hidpiChanged(_ sender: NSSegmentedControl) { applyHiDPI(index: sender.selectedSegment) }
    @objc private func geometryChanged(_ sender: NSSegmentedControl) { applyGeometry(sender.selectedSegment) }
    @objc private func refreshClicked() { refreshStatus() }

    func applyHiDPI(index: Int) {
        guard hidpiPresets.indices.contains(index) else { return }
        let p = hidpiPresets[index]
        if p.width == 0 || p.height == 0 {
            SharpHiDPIManager.shared().disableHiDPI()
            SavedProfile.hidpiWidth = 0
            SavedProfile.hidpiHeight = 0
            feedbackLabel.stringValue = "✓ Sharp HiDPI disabled — restored direct panel mode."
            feedbackLabel.textColor = .systemGreen
            refreshStatus()
            return
        }

        var errMsg: NSString?
        let ok = SharpHiDPIManager.shared().enableHiDPI(withWidth: p.width, height: p.height, error: &errMsg)
        if ok {
            SavedProfile.hidpiWidth = p.width
            SavedProfile.hidpiHeight = p.height
            feedbackLabel.stringValue = "✓ Sharp HiDPI active: \(p.width)×\(p.height) (2× \(p.width * 2)×\(p.height * 2) → native panel)."
            feedbackLabel.textColor = .systemGreen
        } else {
            feedbackLabel.stringValue = "⚠ Sharp HiDPI error: \(errMsg as String? ?? "unknown error")"
            feedbackLabel.textColor = .systemOrange
        }
        refreshStatus()
    }

    @objc private func fontSmoothingChanged(_ sender: NSSegmentedControl) {
        let lvl = sender.selectedSegment
        if FontSmoothingHelper.writeLevel(lvl) {
            feedbackLabel.stringValue = "✓ AppleFontSmoothing = \(lvl) (reopen target apps to take effect)."
            feedbackLabel.textColor = .systemGreen
        } else {
            feedbackLabel.stringValue = "⚠ Failed to write AppleFontSmoothing."
            feedbackLabel.textColor = .systemOrange
        }
    }

    func applyPreset(index: Int) {
        guard presets.indices.contains(index) else { return }
        let preset = presets[index]
        let result = SharpScalerIOKit.apply(filter: preset.filter, hq: preset.hq)
        feedbackLabel.stringValue = result.ok ? "✓ \(preset.title)" : "⚠ \(result.message)"
        feedbackLabel.textColor = result.ok ? .systemGreen : .systemOrange
        refreshStatus()
    }

    func applyGeometry(_ geom: Int) {
        let names = ["Fullscreen", "1:1 Centered (Pixel-Perfect)", "Integer Scale (k×)"]
        let result = SharpScalerIOKit.apply(geometry: geom)
        let label = (geom >= 0 && geom < names.count) ? names[geom] : "\(geom)"
        feedbackLabel.stringValue = result.ok ? "✓ Geometry: \(label)" : "⚠ \(result.message)"
        feedbackLabel.textColor = result.ok ? .systemGreen : .systemOrange
        refreshStatus()
    }

    func refreshStatus() {
        let st = SharpScalerIOKit.readStatus()
        if st.connected {
            badgeLabel.stringValue = "● Connected (\(st.version))"
            badgeLabel.textColor = .systemGreen
        } else {
            badgeLabel.stringValue = "● Kext Not Loaded"
            badgeLabel.textColor = .systemRed
        }

        for (idx, preset) in presets.enumerated() {
            let btn = presetButtons[idx]
            let supported = !preset.requiresGen11 || st.supportsNearestCoef
            btn.isEnabled = supported
            btn.toolTip = supported ? nil : "Requires Intel Gen11 (Ice Lake) with PS_COEF registers"
            let isCurrent = st.connected && st.activeFilter == preset.filter && st.activeHq == preset.hq
            btn.contentTintColor = isCurrent ? .controlAccentColor : nil
            btn.state = isCurrent ? .on : .off
        }

        geomControl.setEnabled(st.connected, forSegment: 0)
        geomControl.setEnabled(st.connected && st.supportsGeometry, forSegment: 1)
        geomControl.setEnabled(st.connected && st.supportsGeometry, forSegment: 2)
        geomControl.toolTip = (st.connected && !st.supportsGeometry)
            ? "1:1 Centered & Integer k× require SharpScaler.kext v1.1.0+ in EFI (reboot after updating kext)"
            : nil

        if st.connected && st.activeGeom >= 0 && st.activeGeom < geomControl.segmentCount {
            geomControl.selectedSegment = st.activeGeom
        }

        let hi = SharpHiDPIManager.shared().currentStatus()
        hidpiStatusLabel.stringValue = "HiDPI: \(hi.summary)"
        hidpiStatusLabel.textColor = hi.active ? .systemGreen : .secondaryLabelColor
        if hi.active, let idx = hidpiPresets.firstIndex(where: { $0.width == hi.logicalWidth && $0.height == hi.logicalHeight }) {
            hidpiControl.selectedSegment = idx
        } else if !hi.active {
            hidpiControl.selectedSegment = 0
        }

        let capsLine = (st.connected && !st.supportsGeometry)
            ? "v1.0.0 kext active — update EFI kext to v1.1.0 & reboot for 1:1 / Integer modes"
            : st.capabilities

        detailsView.string = """
        SharpHiDPI: \(hi.summary)
        HW Caps:    \(capsLine)
        PIPE_SRCSZ: \(st.pipeSrcSz)
        PS_1A:      \(st.ps1a)
        Applied:    \(st.applied)
        Config:     \(st.config)
        """
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: SharpScalerWindowController?
    private var statusItem: NSStatusItem?
    private let startInBackground: Bool

    init(startInBackground: Bool) {
        self.startInBackground = startInBackground
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let wc = SharpScalerWindowController()
        controller = wc
        setupMenuBar()

        if startInBackground {
            NSApp.setActivationPolicy(.accessory)
            _ = SharpScalerIOKit.apply(filter: SavedProfile.filter, hq: SavedProfile.hq, geometry: SavedProfile.geom)
            if SavedProfile.hidpiWidth > 0 && SavedProfile.hidpiHeight > 0 {
                var err: NSString?
                _ = SharpHiDPIManager.shared().enableHiDPI(
                    withWidth: SavedProfile.hidpiWidth,
                    height: SavedProfile.hidpiHeight,
                    error: &err
                )
            }
            wc.refreshStatus()
        } else {
            wc.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            if LaunchAgentManager.isEnabled {
                _ = SharpScalerIOKit.apply(filter: SavedProfile.filter, hq: SavedProfile.hq, geometry: SavedProfile.geom)
            }
            if SavedProfile.hidpiWidth > 0 && SavedProfile.hidpiHeight > 0 && SharpHiDPIManager.shared().currentStatus().active {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    var err: NSString?
                    _ = SharpHiDPIManager.shared().enableHiDPI(
                        withWidth: SavedProfile.hidpiWidth,
                        height: SavedProfile.hidpiHeight,
                        error: &err
                    )
                    self?.controller?.refreshStatus()
                }
            } else {
                self?.controller?.refreshStatus()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        SharpHiDPIManager.shared().disableHiDPI()
    }

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "SS"
        item.button?.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .bold)

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Open SharpScaler", action: #selector(showPanel), keyEquivalent: "o"))
        menu.addItem(.separator())

        let hiLabels = [
            "Sharp HiDPI: Off (Direct)",
            "Sharp HiDPI: 1280×720 (2×)",
            "Sharp HiDPI: 1344×756 (2×)",
            "Sharp HiDPI: 1440×810 (2×)",
            "Sharp HiDPI: 1536×864 (2×)",
            "Sharp HiDPI: 1600×900 (2×)"
        ]
        for (idx, title) in hiLabels.enumerated() {
            let mi = NSMenuItem(title: title, action: #selector(menuHiDPI(_:)), keyEquivalent: "")
            mi.tag = idx
            mi.target = self
            menu.addItem(mi)
        }
        menu.addItem(.separator())

        let m1 = NSMenuItem(title: "Filter: Medium 7×5", action: #selector(menuFilter(_:)), keyEquivalent: "")
        m1.tag = 0
        let m2 = NSMenuItem(title: "Filter: Edge Enhance", action: #selector(menuFilter(_:)), keyEquivalent: "")
        m2.tag = 1
        let m3 = NSMenuItem(title: "Filter: HQ 7×5 + Edge Enhance", action: #selector(menuFilter(_:)), keyEquivalent: "")
        m3.tag = 2
        let m4 = NSMenuItem(title: "Filter: Bilinear", action: #selector(menuFilter(_:)), keyEquivalent: "")
        m4.tag = 3
        [m1, m2, m3, m4].forEach { $0.target = self; menu.addItem($0) }

        menu.addItem(.separator())
        let g0 = NSMenuItem(title: "Geometry: Fullscreen", action: #selector(menuGeom(_:)), keyEquivalent: "")
        g0.tag = 0
        let g1 = NSMenuItem(title: "Geometry: 1:1 Centered", action: #selector(menuGeom(_:)), keyEquivalent: "")
        g1.tag = 1
        let g2 = NSMenuItem(title: "Geometry: Integer Scale (k×)", action: #selector(menuGeom(_:)), keyEquivalent: "")
        g2.tag = 2
        [g0, g1, g2].forEach { $0.target = self; menu.addItem($0) }

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit SharpScaler", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        item.menu = menu
        statusItem = item
    }

    @objc private func showPanel() {
        NSApp.setActivationPolicy(.regular)
        controller?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func menuHiDPI(_ sender: NSMenuItem) {
        controller?.applyHiDPI(index: sender.tag)
    }

    @objc private func menuFilter(_ sender: NSMenuItem) {
        controller?.applyPreset(index: sender.tag)
    }

    @objc private func menuGeom(_ sender: NSMenuItem) {
        controller?.applyGeometry(sender.tag)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

// MARK: - CLI Entrypoint (--apply, --status, --filter, --hq, --geom)

func runCLI(_ args: [String]) -> Int32? {
    if args.contains("--status") {
        let st = SharpScalerIOKit.readStatus()
        print("Connected:    \(st.connected) (\(st.version))")
        print("Capabilities: \(st.capabilities)")
        print("PIPE_SRCSZ:   \(st.pipeSrcSz)")
        print("PS_1A:        \(st.ps1a)")
        print("Applied:      \(st.applied)")
        print("Config:       \(st.config)")
        return st.connected ? 0 : 1
    }

    if args.contains("--apply") {
        let res = SharpScalerIOKit.apply(filter: SavedProfile.filter, hq: SavedProfile.hq, geometry: SavedProfile.geom)
        print(res.message)
        return res.ok ? 0 : 1
    }

    var filterArg: Int?
    var hqArg: Bool?
    var geomArg: Int?
    var i = 1
    while i < args.count {
        let a = args[i]
        if a == "--filter", i + 1 < args.count {
            let v = args[i + 1].lowercased()
            switch v {
            case "1", "medium": filterArg = 1
            case "2", "edge", "edge-enhance": filterArg = 2
            case "3", "bilinear": filterArg = 3
            case "4", "nearest", "nn": filterArg = 4
            default: filterArg = Int(v)
            }
            i += 2
            continue
        }
        if a == "--hq", i + 1 < args.count {
            hqArg = (args[i + 1] == "1" || args[i + 1].lowercased() == "true")
            i += 2
            continue
        }
        if a == "--geom", i + 1 < args.count {
            let v = args[i + 1].lowercased()
            switch v {
            case "0", "full", "fullscreen": geomArg = 0
            case "1", "center", "centered", "1:1": geomArg = 1
            case "2", "int", "integer": geomArg = 2
            default: geomArg = Int(v)
            }
            i += 2
            continue
        }
        i += 1
    }

    if filterArg != nil || hqArg != nil || geomArg != nil {
        let res = SharpScalerIOKit.apply(filter: filterArg, hq: hqArg, geometry: geomArg)
        print(res.message)
        return res.ok ? 0 : 1
    }
    return nil
}

if let exitCode = runCLI(CommandLine.arguments) {
    exit(exitCode)
}

let startBg = CommandLine.arguments.contains("--background")
let app = NSApplication.shared
app.setActivationPolicy(startBg ? .accessory : .regular)
let delegate = AppDelegate(startInBackground: startBg)
app.delegate = delegate
app.run()
