import Foundation
import Cocoa
import IOKit
import SwiftUI

struct ScalerKextStatus {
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

    static let disconnected = ScalerKextStatus(
        connected: false,
        version: "-",
        capabilities: "-",
        config: "SharpScaler.kext not loaded (App-only Display HiDPI mode active)",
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

enum SavedProfile {
    static let defaults = UserDefaults.standard
    static let kFilter = "savedFilter"
    static let kHq     = "savedHq"
    static let kGeom   = "savedGeom"
    static let kBoost  = "savedSmartBoost"
    static let kTurbo  = "savedIGPUTurbo"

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
    static var smartRetinaBoost: Bool {
        get { defaults.object(forKey: kBoost) as? Bool ?? true }
        set { defaults.set(newValue, forKey: kBoost) }
    }
    static var igpuTurbo: Bool {
        get { defaults.bool(forKey: kTurbo) }
        set { defaults.set(newValue, forKey: kTurbo) }
    }
}

enum IntelGPUTelemetry {
    struct Snapshot {
        let utilizationPercent: Int?
        let gartUsedMB: Int?
    }

    static func read() -> Snapshot {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IntelAccelerator"))
        guard service != IO_OBJECT_NULL else {
            return Snapshot(utilizationPercent: nil, gartUsedMB: nil)
        }
        defer { IOObjectRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        let kr = IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0)
        guard kr == KERN_SUCCESS,
              let dict = propsRef?.takeRetainedValue() as? [String: Any],
              let stats = dict["PerformanceStatistics"] as? [String: Any] else {
            return Snapshot(utilizationPercent: nil, gartUsedMB: nil)
        }

        let util = (stats["Device Utilization %"] as? NSNumber)?.intValue
        let gartBytes = (stats["gartUsedBytes"] as? NSNumber)?.int64Value
        let gartMB = gartBytes.map { Int($0 / (1024 * 1024)) }
        return Snapshot(utilizationPercent: util, gartUsedMB: gartMB)
    }
}

enum CompositorOptimizer {
    static var isReduceTransparencyOn: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }

    static var isReduceMotionOn: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private static func run(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = Pipe()
        p.standardError = Pipe()
        try? p.run()
        p.waitUntilExit()
    }

    /// Cuts macOS WindowServer & Tahoe Liquid Glass compositor overhead so 2x HiDPI feels as responsive as 1x LoDPI.
    static func apply(enabled: Bool) -> (reduceTransparencyApplied: Bool, message: String) {
        if enabled {
            run("/usr/bin/defaults", ["write", "-g", "NSAutomaticWindowAnimationsEnabled", "-bool", "false"])
            run("/usr/bin/defaults", ["write", "-g", "NSWindowResizeTime", "-float", "0.001"])
            run("/usr/bin/defaults", ["write", "-g", "com.apple.SwiftUI.DisableSolarium", "-bool", "true"])
            run("/usr/bin/defaults", ["write", "com.apple.dock", "expose-animation-duration", "-float", "0.08"])
            run("/usr/bin/defaults", ["write", "com.apple.dock", "mineffect", "-string", "scale"])
            run("/usr/bin/defaults", ["write", "com.apple.dock", "launchanim", "-bool", "false"])
            run("/usr/bin/defaults", ["write", "com.apple.dock", "autohide-time-modifier", "-float", "0.15"])
            run("/usr/bin/defaults", ["write", "com.apple.finder", "DisableAllAnimations", "-bool", "true"])
            // Best-effort Reduce Transparency / Motion (macOS TCC may still require System Settings toggle)
            run("/usr/bin/defaults", ["write", "com.apple.universalaccess", "reduceTransparency", "-bool", "true"])
            run("/usr/bin/defaults", ["write", "com.apple.universalaccess", "reduceMotion", "-bool", "true"])
            run("/usr/bin/killall", ["Dock"])
            let rtOn = isReduceTransparencyOn
            if rtOn {
                return (true, "iGPU Turbo active: instant animations, Solarium off & Reduce Transparency ON.")
            } else {
                return (false, "iGPU Turbo active (animations + Dock + Solarium). Enable Reduce Transparency in Accessibility for max UHD 620 speed.")
            }
        } else {
            run("/usr/bin/defaults", ["delete", "-g", "NSAutomaticWindowAnimationsEnabled"])
            run("/usr/bin/defaults", ["delete", "-g", "NSWindowResizeTime"])
            run("/usr/bin/defaults", ["delete", "com.apple.dock", "expose-animation-duration"])
            run("/usr/bin/defaults", ["write", "com.apple.dock", "mineffect", "-string", "genie"])
            run("/usr/bin/defaults", ["delete", "com.apple.dock", "launchanim"])
            run("/usr/bin/defaults", ["delete", "com.apple.dock", "autohide-time-modifier"])
            run("/usr/bin/defaults", ["delete", "com.apple.finder", "DisableAllAnimations"])
            run("/usr/bin/defaults", ["write", "com.apple.universalaccess", "reduceTransparency", "-bool", "false"])
            run("/usr/bin/defaults", ["write", "com.apple.universalaccess", "reduceMotion", "-bool", "false"])
            run("/usr/bin/killall", ["Dock"])
            return (true, "iGPU Turbo disabled — restored default macOS compositor animations.")
        }
    }

    static func openAccessibilityDisplaySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?Seeing_Display") {
            NSWorkspace.shared.open(url)
        }
    }
}

enum LaunchAgentManager {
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

enum FontSmoothingHelper {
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
            return max(0, min(3, Int(str) ?? 0))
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

enum SharpScalerIOKit {
    static func findService() -> io_service_t {
        let matching = IOServiceMatching("SharpScaler")
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        if service != IO_OBJECT_NULL { return service }
        return IOServiceGetMatchingService(kIOMainPortDefault, IOServiceNameMatching("SharpScaler"))
    }

    static func readStatus() -> ScalerKextStatus {
        let service = findService()
        guard service != IO_OBJECT_NULL else {
            return .disconnected
        }
        defer { IOObjectRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        let kr = IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0)
        guard kr == KERN_SUCCESS, let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
            return .disconnected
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

        return ScalerKextStatus(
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
            return (false, "SharpScaler.kext is not loaded.")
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
            return (true, "Applied atomically on next VBlank (~16 ms).")
        }

        let hex = String(UInt32(bitPattern: kr), radix: 16)
        if kr == kIOReturnNotReady {
            return (false, "Kext NotReady (0x\(hex)) — change resolution once first.")
        }
        if kr == kIOReturnUnsupported {
            return (false, "Nearest-Neighbor COEF requires Intel Gen11 Ice Lake.")
        }
        if kr == kIOReturnBadArgument {
            if geometry != nil {
                return (false, "Requires SharpScaler.kext v1.1.0+ in EFI (replace & reboot).")
            }
            return (false, "Invalid argument rejected by kext (0x\(hex)).")
        }
        if kr == kIOReturnNotPermitted || kr == kIOReturnNotPrivileged {
            return (false, "Rejected by permissions or -ssoff kill-switch (0x\(hex)).")
        }
        return (false, "IOKit error: 0x\(hex)")
    }
}

/// Filter preset ID for PlomaSegmentedBar
enum FilterChoice: Int, Hashable, CaseIterable {
    case medium = 0
    case edge = 1
    case hqEdge = 2
    case bilinear = 3
    case nearest = 4
}

final class ScalerBridge: ObservableObject {
    @Published var displays: [ConnectedDisplayInfo] = []
    @Published var selectedDisplayID: CGDirectDisplayID = CGMainDisplayID()
    @Published var kext: ScalerKextStatus = .disconnected
    @Published var fontSmoothing: Int = 0
    @Published var launchAtLogin: Bool = false
    @Published var smartRetinaBoost: Bool = true
    @Published var igpuTurbo: Bool = false
    @Published var reduceTransparencyActive: Bool = false
    @Published var igpuPercent: Int? = nil
    @Published var igpuVramMB: Int? = nil
    @Published var feedbackText: String = "Select a HW Pipe 2× mode for 0% GPU downscale + hardware HQ Edge Enhance."
    @Published var feedbackIsError: Bool = false
    @Published var isBusy: Bool = false

    /// User-configurable Native Panel Output override (0 = auto-detected panel resolution)
    @Published var customNativeWidth: Int = 0
    @Published var customNativeHeight: Int = 0

    private var timer: Timer?

    var activeDisplay: ConnectedDisplayInfo? {
        displays.first(where: { $0.displayID == selectedDisplayID }) ?? displays.first
    }

    var effectiveNativeWidth: Int {
        customNativeWidth > 0 ? customNativeWidth : (activeDisplay?.nativeWidth ?? 1920)
    }

    var effectiveNativeHeight: Int {
        customNativeHeight > 0 ? customNativeHeight : (activeDisplay?.nativeHeight ?? 1080)
    }

    var activeFilterChoice: FilterChoice {
        if kext.activeFilter == 4 { return .nearest }
        if kext.activeFilter == 3 { return .bilinear }
        if kext.activeFilter == 2 { return kext.activeHq ? .hqEdge : .edge }
        return .medium
    }

    init() {
        launchAtLogin = LaunchAgentManager.isEnabled
        smartRetinaBoost = SavedProfile.smartRetinaBoost
        igpuTurbo = SavedProfile.igpuTurbo
        fontSmoothing = FontSmoothingHelper.readLevel()
        refresh()
    }

    deinit {
        timer?.invalidate()
    }

    /// Event-driven polling: runs ONLY while Studio window or Menu Bar popover is visible (0.0% idle CPU!).
    func setLivePolling(_ active: Bool) {
        timer?.invalidate()
        timer = nil
        if active {
            refresh()
            timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
                self?.refresh()
            }
        }
    }

    func refresh() {
        let list = DisplayEngine.enumerateDisplays()
        let kst = SharpScalerIOKit.readStatus()
        let gpu = IntelGPUTelemetry.read()
        let rt = CompositorOptimizer.isReduceTransparencyOn
        DispatchQueue.main.async {
            self.displays = list
            if !list.contains(where: { $0.displayID == self.selectedDisplayID }), let first = list.first {
                self.selectedDisplayID = first.displayID
            }
            self.kext = kst
            self.igpuPercent = gpu.utilizationPercent
            self.igpuVramMB = gpu.gartUsedMB
            self.reduceTransparencyActive = rt
            self.launchAtLogin = LaunchAgentManager.isEnabled
        }
    }

    func setIGPUTurbo(_ enabled: Bool) {
        igpuTurbo = enabled
        SavedProfile.igpuTurbo = enabled
        DispatchQueue.global(qos: .userInitiated).async {
            let res = CompositorOptimizer.apply(enabled: enabled)
            DispatchQueue.main.async {
                self.feedbackText = res.message
                self.feedbackIsError = false
                self.refresh()
            }
        }
    }

    func openAccessibilityDisplay() {
        CompositorOptimizer.openAccessibilityDisplaySettings()
    }

    func selectResolution(_ option: DisplayResolutionOption) {
        guard let disp = activeDisplay else { return }
        let res = DisplayEngine.switchDisplay(disp.displayID, width: option.width, height: option.height, preferHiDPI: !option.isNative)
        var msg = res.message
        if res.ok && smartRetinaBoost {
            if res.usedHiDPI {
                if FontSmoothingHelper.writeLevel(0) { fontSmoothing = 0 }
                if kext.connected {
                    let kr = SharpScalerIOKit.apply(filter: 2, hq: true, geometry: 0)
                    if kr.ok { msg += " + HQ 7×5 Edge Enhance & crisp text applied." }
                } else {
                    msg += " + crisp Retina text smoothing (0) applied."
                }
            } else if kext.connected {
                _ = SharpScalerIOKit.apply(filter: 2, hq: false)
            }
        }
        feedbackText = msg
        feedbackIsError = !res.ok
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            self.refresh()
        }
    }

    func setSmartRetinaBoost(_ enabled: Bool) {
        smartRetinaBoost = enabled
        SavedProfile.smartRetinaBoost = enabled
        if enabled {
            applyOptimalRetinaBoostNow()
        } else {
            feedbackText = "Smart Retina Boost paused — manual filter & smoothing control active."
            feedbackIsError = false
        }
    }

    func applyOptimalRetinaBoostNow() {
        var parts: [String] = []
        if FontSmoothingHelper.writeLevel(0) {
            fontSmoothing = 0
            parts.append("AppleFontSmoothing=0")
        }
        if kext.connected {
            let kr = SharpScalerIOKit.apply(filter: 2, hq: true, geometry: 0)
            if kr.ok {
                parts.append("PS_1A=HQ 7×5 + Edge Enhance (0x91000000)")
            }
        }
        feedbackText = parts.isEmpty
            ? "Retina Boost checked."
            : "Retina Boost active: " + parts.joined(separator: " · ") + " (reopen apps for crisp text)."
        feedbackIsError = false
        refresh()
    }

    func setNativeOutput(_ width: Int, _ height: Int) {
        customNativeWidth = width
        customNativeHeight = height
        feedbackText = "Native render target set to \(width)×\(height)."
        feedbackIsError = false
    }

    func installNativeHiDPI() {
        guard let disp = activeDisplay, !isBusy else { return }
        isBusy = true
        feedbackText = "Requesting administrator permission to install Native HiDPI profile…"
        feedbackIsError = false
        let natW = effectiveNativeWidth
        let natH = effectiveNativeHeight
        DispatchQueue.global(qos: .userInitiated).async {
            let res = DisplayEngine.installNativeHiDPIOverride(for: disp, nativeWidth: natW, nativeHeight: natH)
            DispatchQueue.main.async {
                self.isBusy = false
                self.feedbackText = res.message
                self.feedbackIsError = !res.ok
                self.refresh()
            }
        }
    }

    func restoreOriginalDisplay() {
        guard let disp = activeDisplay, !isBusy else { return }
        isBusy = true
        feedbackText = "Restoring original display profile…"
        feedbackIsError = false
        DispatchQueue.global(qos: .userInitiated).async {
            let res = DisplayEngine.removeNativeHiDPIOverride(for: disp)
            DispatchQueue.main.async {
                self.isBusy = false
                self.feedbackText = res.message
                self.feedbackIsError = !res.ok
                self.refresh()
            }
        }
    }

    func setFilter(_ choice: FilterChoice) {
        let (f, hq): (Int, Bool) = {
            switch choice {
            case .medium:   return (1, false)
            case .edge:     return (2, false)
            case .hqEdge:   return (2, true)
            case .bilinear: return (3, false)
            case .nearest:  return (4, false)
            }
        }()
        let res = SharpScalerIOKit.apply(filter: f, hq: hq)
        feedbackText = res.message
        feedbackIsError = !res.ok
        refresh()
    }

    func setGeometry(_ geom: Int) {
        let res = SharpScalerIOKit.apply(geometry: geom)
        feedbackText = res.message
        feedbackIsError = !res.ok
        refresh()
    }

    func setFontSmoothing(_ level: Int) {
        let ok = FontSmoothingHelper.writeLevel(level)
        if ok {
            fontSmoothing = level
            feedbackText = "AppleFontSmoothing set to \(level) (reopen apps to apply)."
            feedbackIsError = false
        } else {
            feedbackText = "Failed to update AppleFontSmoothing."
            feedbackIsError = true
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        let ok = LaunchAgentManager.setEnabled(enabled)
        if ok {
            launchAtLogin = enabled
            feedbackText = enabled
                ? "Auto-start enabled (silent Menu Bar launch at login)."
                : "Auto-start LaunchAgent removed."
            feedbackIsError = false
        } else {
            feedbackText = "Failed to update LaunchAgent."
            feedbackIsError = true
        }
    }
}
