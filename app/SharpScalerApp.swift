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
    let supportsNearestCoef: Bool
}

final class SharpScalerIOKit {
    static func findService() -> io_service_t {
        let matching = IOServiceMatching("SharpScaler")
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        if service != IO_OBJECT_NULL {
            return service
        }
        let byName = IOServiceNameMatching("SharpScaler")
        return IOServiceGetMatchingService(kIOMainPortDefault, byName)
    }

    static func readStatus() -> ScalerStatus {
        let service = findService()
        guard service != IO_OBJECT_NULL else {
            return ScalerStatus(
                connected: false,
                version: "-",
                capabilities: "-",
                config: "Kext SharpScaler není načten nebo není registrován (restartuj z USB)",
                pipeSrcSz: "-",
                ps1a: "-",
                applied: "-",
                activeFilter: 0,
                activeHq: false,
                activeGeom: 0,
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
                config: "Nelze načíst IORegistry properties (0x\(String(kr, radix: 16)))",
                pipeSrcSz: "-",
                ps1a: "-",
                applied: "-",
                activeFilter: 0,
                activeHq: false,
                activeGeom: 0,
                supportsNearestCoef: false
            )
        }

        let version = dict["VersionInfo"] as? String ?? "?"
        let capabilities = dict["SS_Capabilities"] as? String ?? "-"
        let config = dict["SS_Config"] as? String ?? "-"
        let pipeSrcSz = dict["SS_PipeSrcSz"] as? String ?? "-"
        let ps1a = dict["SS_Ps1A"] as? String ?? "-"
        let applied = dict["SS_Applied"] as? String ?? "(zatím beze změny)"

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
            supportsNearestCoef: supportsNearestCoef
        )
    }

    static func apply(filter: Int? = nil, hq: Bool? = nil, geometry: Int? = nil) -> (ok: Bool, message: String) {
        let service = findService()
        guard service != IO_OBJECT_NULL else {
            return (false, "Služba SharpScaler nenalezena. Restartuj z USB s aktualizovaným kextem.")
        }
        defer { IOObjectRelease(service) }

        let payload = NSMutableDictionary()
        if let filter { payload["SS_SetFilter"] = NSNumber(value: filter) }
        if let hq { payload["SS_SetHQ"] = NSNumber(value: hq ? 1 : 0) }
        if let geometry { payload["SS_SetGeometry"] = NSNumber(value: geometry) }

        let kr = IORegistryEntrySetCFProperties(service, payload)
        if kr == KERN_SUCCESS {
            return (true, "Změna aplikována na dalším VBlanku (~16 ms)")
        }

        let hex = String(UInt32(bitPattern: kr), radix: 16)
        if kr == kIOReturnNotReady {
            return (false, "Kext hlásí NotReady (0x\(hex)) — přepni jednou rozlišení v Nastavení displeje.")
        }
        if kr == kIOReturnUnsupported {
            return (false, "Tento režim (Nearest COEF) podporuje až Intel Gen11 Ice Lake (0x\(hex)).")
        }
        if kr == kIOReturnNotPermitted || kr == kIOReturnNotPrivileged {
            return (false, "Odmítnuto oprávněním nebo kill-switchem (0x\(hex)).")
        }
        return (false, "Chyba IOKit: 0x\(hex)")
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

final class SharpScalerWindowController: NSWindowController {
    private let presets: [FilterPreset] = [
        FilterPreset(key: "1", title: "1  Medium 7×5 (výchozí macOS)", subtitle: "0x80000000  •  dynamic / medium-7x5", filter: 1, hq: false, requiresGen11: false),
        FilterPreset(key: "2", title: "2  Edge Enhance (ostření hran)", subtitle: "0x81000000  •  dynamic / edge-enhance", filter: 2, hq: false, requiresGen11: false),
        FilterPreset(key: "3", title: "3  HQ 7×5 + Edge Enhance", subtitle: "0x91000000  •  hq-7x5 / edge-enhance", filter: 2, hq: true, requiresGen11: false),
        FilterPreset(key: "4", title: "4  Bilinear (A/B porovnání)", subtitle: "0x81800000  •  dynamic / bilinear", filter: 3, hq: false, requiresGen11: false),
        FilterPreset(key: "5", title: "5  Nearest-Neighbor (Gen11 ICL COEF)", subtitle: "0x80800000  •  programmed 17×7 nearest", filter: 4, hq: false, requiresGen11: true),
    ]

    private var presetButtons: [NSButton] = []
    private let geomControl = NSSegmentedControl(labels: ["Celá obrazovka", "1:1 Vycentrované", "Integer k×"], trackingMode: .selectOne, target: nil, action: nil)
    private let fontControl = NSSegmentedControl(labels: ["0 Vyp", "1 Lehké", "2 Střední", "3 Silné"], trackingMode: .selectOne, target: nil, action: nil)
    private let badgeLabel = NSTextField(labelWithString: "")
    private let feedbackLabel = NSTextField(labelWithString: "Klávesy 1–5 mění filtr • F / C / I mění geometrii okamžitě bez restartu.")
    private let detailsView = NSTextView()
    private let floatCheck = NSButton(checkboxWithTitle: "Vždy navrchu", target: nil, action: nil)
    private var timer: Timer?

    init() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 452, height: 556),
            styleMask: [.titled, .closable, .miniaturizable, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.title = "SharpScaler — Intel Pipe Scaler"
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.center()
        super.init(window: panel)

        buildUI(in: panel)
        refreshStatus()
        fontControl.selectedSegment = max(0, min(3, FontSmoothingHelper.readLevel()))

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

        // Header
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

        // Filter section
        root.addArrangedSubview(makeSectionTitle("HARDWAROVÝ FILTR PIPE SCALERU (PS_CTRL_1_A)"))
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

        // Geometry section
        root.addArrangedSubview(makeSectionTitle("GEOMETRIE VÝSTUPU (PS_WIN_POS / PS_WIN_SZ)"))
        geomControl.target = self
        geomControl.action = #selector(geometryChanged(_:))
        geomControl.segmentDistribution = .fillEqually
        root.addArrangedSubview(geomControl)
        geomControl.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        // Font smoothing section
        root.addArrangedSubview(makeSectionTitle("MACOS 1× TEXT SMOOTHING (AppleFontSmoothing — projeví se po restartu appky)"))
        fontControl.target = self
        fontControl.action = #selector(fontSmoothingChanged(_:))
        fontControl.segmentDistribution = .fillEqually
        root.addArrangedSubview(fontControl)
        fontControl.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        // Feedback line
        feedbackLabel.font = NSFont.systemFont(ofSize: 11)
        feedbackLabel.textColor = .secondaryLabelColor
        feedbackLabel.lineBreakMode = .byWordWrapping
        feedbackLabel.maximumNumberOfLines = 2
        root.addArrangedSubview(feedbackLabel)
        feedbackLabel.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -32).isActive = true

        // Live hardware monitor
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: 108).isActive = true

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

        // Footer
        let footer = NSStackView()
        footer.orientation = .horizontal
        footer.alignment = .centerY

        let refreshBtn = NSButton(title: "Obnovit stav", target: self, action: #selector(refreshClicked))
        refreshBtn.bezelStyle = .rounded

        let quitBtn = NSButton(title: "Ukončit", target: NSApp, action: #selector(NSApplication.terminate(_:)))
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

    @objc private func presetClicked(_ sender: NSButton) {
        applyPreset(index: sender.tag)
    }

    @objc private func geometryChanged(_ sender: NSSegmentedControl) {
        applyGeometry(sender.selectedSegment)
    }

    @objc private func fontSmoothingChanged(_ sender: NSSegmentedControl) {
        let lvl = sender.selectedSegment
        if FontSmoothingHelper.writeLevel(lvl) {
            feedbackLabel.stringValue = "✓ AppleFontSmoothing nastaveno na \(lvl) (znovu otevři cílovou aplikaci)."
            feedbackLabel.textColor = .systemGreen
        } else {
            feedbackLabel.stringValue = "⚠ Nepodařilo se zapsat AppleFontSmoothing."
            feedbackLabel.textColor = .systemOrange
        }
    }

    @objc private func refreshClicked() {
        refreshStatus()
    }

    private func applyPreset(index: Int) {
        guard presets.indices.contains(index) else { return }
        let preset = presets[index]
        let result = SharpScalerIOKit.apply(filter: preset.filter, hq: preset.hq)
        feedbackLabel.stringValue = result.ok ? "✓ \(preset.title) aktivní" : "⚠ \(result.message)"
        feedbackLabel.textColor = result.ok ? .systemGreen : .systemOrange
        refreshStatus()
    }

    private func applyGeometry(_ geom: Int) {
        let names = ["Celá obrazovka", "1:1 Vycentrované (Pixel-Perfect)", "Integer Scale (k×)"]
        let result = SharpScalerIOKit.apply(geometry: geom)
        let label = (geom >= 0 && geom < names.count) ? names[geom] : "\(geom)"
        feedbackLabel.stringValue = result.ok ? "✓ Geometrie: \(label)" : "⚠ \(result.message)"
        feedbackLabel.textColor = result.ok ? .systemGreen : .systemOrange
        refreshStatus()
    }

    private func refreshStatus() {
        let st = SharpScalerIOKit.readStatus()
        if st.connected {
            badgeLabel.stringValue = "● Připojeno (\(st.version))"
            badgeLabel.textColor = .systemGreen
        } else {
            badgeLabel.stringValue = "● Kext nepřipojen"
            badgeLabel.textColor = .systemRed
        }

        for (idx, preset) in presets.enumerated() {
            let btn = presetButtons[idx]
            let supported = !preset.requiresGen11 || st.supportsNearestCoef
            btn.isEnabled = supported
            btn.toolTip = supported ? nil : "Vyžaduje Intel Gen11 (Ice Lake) s PS_COEF registry"
            let isCurrent = st.connected && st.activeFilter == preset.filter && st.activeHq == preset.hq
            btn.contentTintColor = isCurrent ? .controlAccentColor : nil
            btn.state = isCurrent ? .on : .off
        }

        if st.connected && st.activeGeom >= 0 && st.activeGeom < geomControl.segmentCount {
            geomControl.selectedSegment = st.activeGeom
        }

        detailsView.string = """
        HW Caps:    \(st.capabilities)
        PIPE_SRCSZ: \(st.pipeSrcSz)
        PS_1A:      \(st.ps1a)
        Applied:    \(st.applied)
        Config:     \(st.config)
        """
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: SharpScalerWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let wc = SharpScalerWindowController()
        wc.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        controller = wc
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
