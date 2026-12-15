import Cocoa
import SwiftUI

/// Borderless floating glass panel anchored below the Menu Bar item (matching LenSMC).
final class SharpMenuPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let bridge = ScalerBridge()
    private var statusItem: NSStatusItem!
    private var menuPanel: SharpMenuPanel?
    private var studioWindow: NSWindow?
    private var outsideClickMonitor: Any?
    private let startInBackground: Bool

    init(startInBackground: Bool) {
        self.startInBackground = startInBackground
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusItem()
        setupMenuPanel()

        if startInBackground {
            if bridge.kext.connected {
                _ = SharpScalerIOKit.apply(filter: SavedProfile.filter, hq: SavedProfile.hq, geometry: SavedProfile.geom)
            }
            bridge.refresh()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.openStudioWindow()
            }
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            if LaunchAgentManager.isEnabled && self.bridge.kext.connected {
                _ = SharpScalerIOKit.apply(filter: SavedProfile.filter, hq: SavedProfile.hq, geometry: SavedProfile.geom)
            }
            self.bridge.refresh()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // MARK: - Status Item (SS)

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }
        button.image = SharpScalerIcon.menuBarImage(size: 15.5)
        button.imagePosition = .imageOnly
        button.toolTip = "SharpScaler — Display HiDPI & Intel Pipe Scaler"
        button.target = self
        button.action = #selector(toggleMenuPanel(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    // MARK: - Floating PrismUI V3 Glass Popover

    private func setupMenuPanel() {
        let rootView = MenuBarPopoverView(
            bridge: bridge,
            onOpenStudio: { [weak self] in
                self?.closeMenuPanel()
                self?.openStudioWindow()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )

        let hosting = NSHostingView(rootView: rootView)
        hosting.translatesAutoresizingMaskIntoConstraints = false
        let fitting = hosting.fittingSize

        let panel = SharpMenuPanel(
            contentRect: NSRect(x: 0, y: 0, width: max(342, fitting.width), height: max(360, fitting.height)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named: .darkAqua)

        let container = NSView(frame: panel.contentRect(forFrameRect: panel.frame))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor
        container.addSubview(hosting)

        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: container.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        panel.contentView = container
        menuPanel = panel
    }

    @objc private func toggleMenuPanel(_ sender: Any?) {
        if let panel = menuPanel, panel.isVisible {
            closeMenuPanel()
        } else {
            openMenuPanel()
        }
    }

    private func openMenuPanel() {
        bridge.setLivePolling(true)
        guard let panel = menuPanel, let button = statusItem.button, let btnWin = button.window else { return }

        if let container = panel.contentView, let hosting = container.subviews.first {
            hosting.layoutSubtreeIfNeeded()
            let fit = hosting.fittingSize
            let targetH = max(320, min(620, fit.height))
            panel.setContentSize(NSSize(width: 342, height: targetH))
        }

        let btnRect = btnWin.convertToScreen(button.frame)
        let screenFrame = btnWin.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var x = btnRect.midX - panel.frame.width * 0.5
        x = max(screenFrame.minX + 8, min(screenFrame.maxX - panel.frame.width - 8, x))
        let y = btnRect.minY - panel.frame.height - 6

        panel.setFrameOrigin(NSPoint(x: x, y: y))
        panel.makeKeyAndOrderFront(nil)

        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.closeMenuPanel()
        }
    }

    private func closeMenuPanel() {
        menuPanel?.orderOut(nil)
        if let m = outsideClickMonitor {
            NSEvent.removeMonitor(m)
            outsideClickMonitor = nil
        }
        if studioWindow?.isVisible != true {
            bridge.setLivePolling(false)
        }
    }

    // MARK: - Studio Window (auto-hides Dock icon on close)

    private func openStudioWindow() {
        bridge.setLivePolling(true)
        NSApp.setActivationPolicy(.regular)

        if let win = studioWindow {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let contentView = StudioView(bridge: bridge)
        let hosting = NSHostingView(rootView: contentView)

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 630, height: 675),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "SharpScaler"
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.backgroundColor = NSColor(red: 0.0314, green: 0.0353, blue: 0.0471, alpha: 1.0)
        win.appearance = NSAppearance(named: .darkAqua)
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.contentView = hosting
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        studioWindow = win
    }

    func windowWillClose(_ notification: Notification) {
        // Hide Dock icon immediately when Studio window closes while staying alive in Menu Bar at 0% idle CPU.
        if menuPanel?.isVisible != true {
            bridge.setLivePolling(false)
        }
        NSApp.setActivationPolicy(.accessory)
    }
}

// MARK: - CLI Entrypoint (--status, --apply, --filter, --hq, --geom)

func runCLI(_ args: [String]) -> Int32? {
    if args.contains("--status") {
        let st = SharpScalerIOKit.readStatus()
        let displays = DisplayEngine.enumerateDisplays()
        if let d = displays.first {
            print("Display:      \(d.name) (\(d.vendorProductTag)) native=\(d.nativeWidth)x\(d.nativeHeight) active=\(d.activeWidth)x\(d.activeHeight)@\(String(format: "%.0fx", d.scaleFactor))")
        }
        print("Connected:    \(st.connected) (\(st.version))")
        print("Capabilities: \(st.capabilities)")
        print("PIPE_SRCSZ:   \(st.pipeSrcSz)")
        print("PS_1A:        \(st.ps1a)")
        print("Applied:      \(st.applied)")
        print("Config:       \(st.config)")
        return 0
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

if CommandLine.arguments.count >= 3 && CommandLine.arguments[1] == "--render-screenshots" {
    let outDir = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
    try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    app.appearance = NSAppearance(named: .darkAqua)

    let bridge = ScalerBridge()
    let prevLang = bridge.language
    bridge.language = .en
    bridge.refresh()
    RunLoop.main.run(until: Date().addingTimeInterval(0.65))

    let winSize = NSSize(width: 940, height: 660)
    let view = StudioView(bridge: bridge)
        .frame(width: winSize.width, height: winSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    let host = NSHostingView(rootView: view)
    host.appearance = NSAppearance(named: .darkAqua)
    host.frame = NSRect(origin: .zero, size: winSize)

    let win = NSWindow(contentRect: NSRect(origin: NSPoint(x: -4000, y: -4000), size: winSize), styleMask: [.borderless], backing: .buffered, defer: false)
    win.isOpaque = false
    win.backgroundColor = .clear
    win.appearance = NSAppearance(named: .darkAqua)
    win.contentView = host
    win.orderBack(nil)
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.45))

    if let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(winSize.width * 2),
        pixelsHigh: Int(winSize.height * 2),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ) {
        rep.size = winSize
        host.cacheDisplay(in: host.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: outDir.appendingPathComponent("studio.png"))
        }
    }
    win.orderOut(nil)
    bridge.language = prevLang
    exit(0)
}

if let exitCode = runCLI(CommandLine.arguments) {
    exit(exitCode)
}

let startBg = CommandLine.arguments.contains("--background")
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate(startInBackground: startBg)
app.delegate = delegate
app.run()
