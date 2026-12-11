import Foundation
import CoreGraphics
import AppKit

struct DisplayResolutionOption: Identifiable, Hashable {
    var id: String { "\(width)x\(height)" }
    let width: Int
    let height: Int
    let hasHiDPI: Bool
    let isHardwareScaledHiDPI: Bool
    let isNative: Bool
    let uiScalePercent: Int
    let hidpiBackingMpx: Double

    var label: String { "\(width)×\(height)" }
    var backingLabel: String { "\(width * 2)×\(height * 2)" }

    var efficiencyTag: String {
        if isNative { return "Native 1×" }
        if hasHiDPI && isHardwareScaledHiDPI { return "HW Pipe · 0% GPU" }
        if hasHiDPI && !isHardwareScaledHiDPI { return "GPU Scaled" }
        if hidpiBackingMpx <= 4.7 { return "HW Pipe Eligible" }
        return "GPU Scaled"
    }
}

struct ConnectedDisplayInfo: Identifiable, Hashable {
    var id: CGDirectDisplayID { displayID }
    let displayID: CGDirectDisplayID
    let name: String
    let vendorID: UInt32
    let productID: UInt32
    let isBuiltin: Bool
    let nativeWidth: Int
    let nativeHeight: Int
    let activeWidth: Int
    let activeHeight: Int
    let activePixelWidth: Int
    let activePixelHeight: Int
    let hasAnyHiDPI: Bool
    let overrideInstalled: Bool
    let overridePath: String
    let options: [DisplayResolutionOption]

    var isHiDPIActive: Bool {
        activeWidth > 0 && activePixelWidth >= activeWidth * 2
    }

    var scaleFactor: Double {
        activeWidth > 0 ? Double(activePixelWidth) / Double(activeWidth) : 1.0
    }

    var vendorProductTag: String {
        String(format: "%04x:%04x", vendorID, productID)
    }
}

final class DisplayEngine {
    private typealias FnGetNum = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Int32>) -> Void
    private typealias FnGetDesc = @convention(c) (CGDirectDisplayID, Int32, UnsafeMutableRawPointer, Int32) -> Void
    private typealias FnCfgMode = @convention(c) (CGDisplayConfigRef?, CGDirectDisplayID, Int32) -> CGError

    private static let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private static let slsGetNum: FnGetNum? = skyLight.flatMap { dlsym($0, "SLSGetNumberOfDisplayModes") }.map { unsafeBitCast($0, to: FnGetNum.self) }
    private static let slsGetDesc: FnGetDesc? = skyLight.flatMap { dlsym($0, "SLSGetDisplayModeDescriptionOfLength") }.map { unsafeBitCast($0, to: FnGetDesc.self) }
    private static let slsCfgMode: FnCfgMode? = skyLight.flatMap { dlsym($0, "SLSConfigureDisplayMode") }.map { unsafeBitCast($0, to: FnCfgMode.self) }

    static func enumerateDisplays() -> [ConnectedDisplayInfo] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success, count > 0 else {
            return []
        }

        let screensByID: [CGDirectDisplayID: NSScreen] = Dictionary(
            uniqueKeysWithValues: NSScreen.screens.compactMap { scr in
                guard let num = scr.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
                return (CGDirectDisplayID(num.uint32Value), scr)
            }
        )

        var result: [ConnectedDisplayInfo] = []
        for idx in 0..<Int(count) {
            let d = ids[idx]
            let vendor = CGDisplayVendorNumber(d)
            let product = CGDisplayModelNumber(d)
            let isBuiltin = CGDisplayIsBuiltin(d) != 0
            let name = screensByID[d]?.localizedName ?? (isBuiltin ? "Built-in Display" : "External Display")

            let modes = allCGModes(for: d)
            // Detect true native 1x panel resolution (largest physical 1x area, or largest pixel area)
            let nativeMode = modes
                .filter { $0.pixelWidth == $0.width && $0.pixelHeight == $0.height }
                .max(by: { ($0.pixelWidth * $0.pixelHeight) < ($1.pixelWidth * $1.pixelHeight) })
                ?? modes.max(by: { ($0.pixelWidth * $0.pixelHeight) < ($1.pixelWidth * $1.pixelHeight) })

            let nativeW = nativeMode?.pixelWidth ?? Int(CGDisplayPixelsWide(d))
            let nativeH = nativeMode?.pixelHeight ?? Int(CGDisplayPixelsHigh(d))

            let curMode = CGDisplayCopyDisplayMode(d)
            let activeW = curMode?.width ?? Int(CGDisplayPixelsWide(d))
            let activeH = curMode?.height ?? Int(CGDisplayPixelsHigh(d))
            let activePW = curMode?.pixelWidth ?? activeW
            let activePH = curMode?.pixelHeight ?? activeH

            var hidpiSet = Set<String>()
            var hwScaledHiDPISet = Set<String>()
            for m in modes where m.width > 0 && m.pixelWidth >= m.width * 2 {
                let key = "\(m.width)x\(m.height)"
                hidpiSet.insert(key)
                // kDisplayModeAcceleratorBackedFlag (0x00400000) == 0 means Intel Hardware Pipe Scaler (PS_1A) does the downscale!
                if (m.ioFlags & 0x00400000) == 0 {
                    hwScaledHiDPISet.insert(key)
                }
            }
            // Also include all valid 2.0x HiDPI modes exposed by SkyLight (even when CGDisplayCopyAllDisplayModes filters non-active 0x00a00001 entries)
            if let getNum = slsGetNum, let getDesc = slsGetDesc {
                var slsCount: Int32 = 0
                getNum(d, &slsCount)
                let descLen: Int32 = 212
                var rawBuf = [UInt8](repeating: 0, count: Int(descLen))
                for i in 0..<slsCount {
                    rawBuf.withUnsafeMutableBytes { ptr in
                        guard let base = ptr.baseAddress else { return }
                        memset(base, 0, Int(descLen))
                        getDesc(d, i, base, descLen)
                        let flags = base.load(fromByteOffset: 4, as: UInt32.self)
                        let w = Int(base.load(fromByteOffset: 8, as: UInt32.self))
                        let h = Int(base.load(fromByteOffset: 12, as: UInt32.self))
                        let depth = base.load(fromByteOffset: 16, as: UInt32.self)
                        let density = base.load(fromByteOffset: 208, as: Float.self)
                        if (flags & 0x1) != 0 && depth == 4 && density >= 1.9 && w > 0 && h > 0 {
                            let key = "\(w)x\(h)"
                            hidpiSet.insert(key)
                            if (flags & 0x00400000) == 0 {
                                hwScaledHiDPISet.insert(key)
                            }
                        }
                    }
                }
            }

            let overridePath = String(
                format: "/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-%x/DisplayProductID-%x",
                vendor, product
            )
            let overrideInstalled = hasHiDPIEntries(atPath: overridePath)

            let presets = buildUniversalPresets(nativeW: nativeW, nativeH: nativeH, hidpiSet: hidpiSet, hwScaledSet: hwScaledHiDPISet)

            result.append(ConnectedDisplayInfo(
                displayID: d,
                name: name,
                vendorID: vendor,
                productID: product,
                isBuiltin: isBuiltin,
                nativeWidth: nativeW,
                nativeHeight: nativeH,
                activeWidth: activeW,
                activeHeight: activeH,
                activePixelWidth: activePW,
                activePixelHeight: activePH,
                hasAnyHiDPI: !hidpiSet.isEmpty,
                overrideInstalled: overrideInstalled,
                overridePath: overridePath,
                options: presets
            ))
        }

        return result.sorted { lhs, rhs in
            if lhs.isBuiltin != rhs.isBuiltin { return lhs.isBuiltin }
            return lhs.displayID < rhs.displayID
        }
    }

    /// Generates clean aspect-ratio-preserving UI resolution options for ANY monitor (16:9, 16:10, 21:9, 4K, 1440p, 1080p).
    static func buildUniversalPresets(nativeW: Int, nativeH: Int, hidpiSet: Set<String>, hwScaledSet: Set<String>) -> [DisplayResolutionOption] {
        let aspect = Double(nativeW) / Double(max(1, nativeH))
        var pairs: [(Int, Int)] = []

        if abs(aspect - (16.0 / 9.0)) < 0.04 {
            // 16:9 panels (1080p, 1440p, 4K)
            if nativeW <= 1920 {
                pairs = [(1280, 720), (1344, 756), (1440, 810), (1536, 864), (1600, 900), (nativeW, nativeH)]
            } else if nativeW <= 2560 {
                pairs = [(1280, 720), (1440, 810), (1600, 900), (1920, 1080), (2048, 1152), (nativeW, nativeH)]
            } else {
                pairs = [(1600, 900), (1920, 1080), (2304, 1296), (2560, 1440), (3008, 1692), (nativeW, nativeH)]
            }
        } else if abs(aspect - 1.6) < 0.04 {
            // 16:10 panels (1920x1200, 2560x1600, etc.)
            if nativeW <= 1920 {
                pairs = [(1280, 800), (1344, 840), (1440, 900), (1536, 960), (1680, 1050), (nativeW, nativeH)]
            } else {
                pairs = [(1280, 800), (1440, 900), (1680, 1050), (1920, 1200), (2048, 1280), (nativeW, nativeH)]
            }
        } else {
            // Ultrawide or custom aspect ratios: derive clean 8-pixel-aligned scale steps
            let ratios: [Double] = [0.6667, 0.70, 0.75, 0.80, 0.85, 1.0]
            for r in ratios {
                let w = max(640, Int((Double(nativeW) * r / 8.0).rounded()) * 8)
                let h = max(480, Int((Double(nativeH) * r / 2.0).rounded()) * 2)
                pairs.append((w, h))
            }
        }

        // Deduplicate while keeping order
        var seen = Set<String>()
        var out: [DisplayResolutionOption] = []
        for (w, h) in pairs {
            let key = "\(w)x\(h)"
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            let isNat = (w == nativeW && h == nativeH)
            let pct = Int((Double(nativeW) / Double(max(1, w)) * 100.0).rounded())
            let backingMpx = Double(w * 2 * h * 2) / 1_000_000.0
            out.append(DisplayResolutionOption(
                width: w,
                height: h,
                hasHiDPI: hidpiSet.contains(key),
                isHardwareScaledHiDPI: hwScaledSet.contains(key),
                isNative: isNat,
                uiScalePercent: pct,
                hidpiBackingMpx: backingMpx
            ))
        }
        return out
    }

    static func allCGModes(for displayID: CGDirectDisplayID) -> [CGDisplayMode] {
        let opts = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        return (CGDisplayCopyAllDisplayModes(displayID, opts) as? [CGDisplayMode]) ?? []
    }

    /// Switches display to target resolution, strongly preferring 2.0x HiDPI when available (zero virtual display!).
    static func switchDisplay(_ displayID: CGDirectDisplayID, width: Int, height: Int, preferHiDPI: Bool = true) -> (ok: Bool, usedHiDPI: Bool, message: String) {
        // 1. Prefer SkyLight SLSConfigureDisplayMode so exact density=2.0 modeNumber is selected reliably
        if let getNum = slsGetNum, let getDesc = slsGetDesc, let cfgMode = slsCfgMode {
            var count: Int32 = 0
            getNum(displayID, &count)
            var bestHiMode: Int32 = -1
            var bestLoMode: Int32 = -1
            let descLen: Int32 = 212
            var rawBuf = [UInt8](repeating: 0, count: Int(descLen))

            for i in 0..<count {
                rawBuf.withUnsafeMutableBytes { ptr in
                    guard let base = ptr.baseAddress else { return }
                    memset(base, 0, Int(descLen))
                    getDesc(displayID, i, base, descLen)
                    let modeNumber = base.load(fromByteOffset: 0, as: UInt32.self)
                    let flags = base.load(fromByteOffset: 4, as: UInt32.self)
                    let w = Int(base.load(fromByteOffset: 8, as: UInt32.self))
                    let h = Int(base.load(fromByteOffset: 12, as: UInt32.self))
                    let depth = base.load(fromByteOffset: 16, as: UInt32.self)
                    let density = base.load(fromByteOffset: 208, as: Float.self)
                    // Require kDisplayModeValidFlag (bit 0 = 0x1) so invalid 0x80000000 modes never block switching
                    guard (flags & 0x1) != 0, w == width, h == height, depth == 4 else { return }
                    if density >= 1.9 && bestHiMode < 0 {
                        bestHiMode = Int32(modeNumber)
                    } else if density < 1.9 && bestLoMode < 0 {
                        bestLoMode = Int32(modeNumber)
                    }
                }
            }

            let candidates: [(Int32, Bool)] = preferHiDPI
                ? [(bestHiMode, true), (bestLoMode, false)]
                : [(bestLoMode, false), (bestHiMode, true)]

            for (modeNum, isHi) in candidates where modeNum >= 0 {
                var cfg: CGDisplayConfigRef?
                if CGBeginDisplayConfiguration(&cfg) == .success, let c = cfg {
                    _ = cfgMode(c, displayID, modeNum)
                    let err = CGCompleteDisplayConfiguration(c, .permanently)
                    if err == .success {
                        return (true, isHi, isHi
                                ? "Switched to \(width)×\(height) HiDPI (2× \(width * 2)×\(height * 2) → native panel)."
                                : "Switched to \(width)×\(height) (1× direct).")
                    }
                }
            }
        }

        // 2. Fallback to standard CGDisplayMode
        let modes = allCGModes(for: displayID).filter { $0.width == width && $0.height == height }
        let target = preferHiDPI
            ? (modes.first(where: { $0.pixelWidth >= $0.width * 2 }) ?? modes.first)
            : (modes.first(where: { $0.pixelWidth == $0.width }) ?? modes.first)

        guard let mode = target else {
            return (false, false, "Mode \(width)×\(height) is not available yet — install the Native HiDPI profile & reboot.")
        }

        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success, let c = cfg else {
            return (false, false, "Failed to begin CoreGraphics display configuration.")
        }
        CGConfigureDisplayWithDisplayMode(c, displayID, mode, nil)
        let err = CGCompleteDisplayConfiguration(c, .permanently)
        if err == .success {
            let isHi = mode.pixelWidth >= mode.width * 2
            return (true, isHi, isHi
                    ? "Switched to \(width)×\(height) HiDPI (2× \(mode.pixelWidth)×\(mode.pixelHeight))."
                    : "Switched to \(width)×\(height) (1× direct).")
        }
        return (false, false, "CoreGraphics mode switch failed (\(err.rawValue)).")
    }

    // MARK: - Native macOS DisplayOverrides Generator (Zero Mirroring / Best iGPU Performance)

    private static func packScaleEntry(width: Int, height: Int, flags1: UInt32, flags2: UInt32?) -> Data {
        var bytes = Data()
        var w = UInt32(width).bigEndian
        var h = UInt32(height).bigEndian
        var f1 = flags1.bigEndian
        bytes.append(Data(bytes: &w, count: 4))
        bytes.append(Data(bytes: &h, count: 4))
        bytes.append(Data(bytes: &f1, count: 4))
        if var f2 = flags2?.bigEndian {
            bytes.append(Data(bytes: &f2, count: 4))
        }
        return bytes
    }

    static func hasHiDPIEntries(atPath path: String) -> Bool {
        guard let data = FileManager.default.contents(atPath: path),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entries = plist["scale-resolutions"] as? [Data] else {
            return false
        }
        // Check for Apple's true HiDPI 16-byte entry carrying kDisplayModeValidForHiResFlag (0x00800000 in f2)
        return entries.contains { d in
            guard d.count == 16 else { return false }
            let f2 = d.subdata(in: 12..<16).withUnsafeBytes { $0.load(as: UInt32.self).bigEndian }
            return (f2 & 0x00800000) != 0
        }
    }

    /// Generates an Apple-native Retina DisplayOverrides plist (matching Apple's DisplayProductID-a040 format:
    /// IOGFlags = 4, 2x backing entries with f1=0x00000009 f2=0x00a00000 [kDisplayModeValidForHiResFlag],
    /// and 12-byte 1x entries with f1=0x00000001 so every mode stays visible & switchable).
    static func generateOverridePlistData(
        for display: ConnectedDisplayInfo,
        nativeWidth: Int,
        nativeHeight: Int,
        includeHeavyNative2x: Bool = false
    ) -> Data? {
        var entries: [Data] = []
        var seen = Set<Data>()

        func add(_ d: Data) {
            if !seen.contains(d) {
                seen.insert(d)
                entries.append(d)
            }
        }

        // 1. Standard 12-byte logical modes (f1=0x00000001, NO mirror-only flag -> always visible & switchable)
        for opt in display.options {
            add(packScaleEntry(width: opt.width, height: opt.height, flags1: 0x00000001, flags2: nil))
        }

        // 2. True Apple Retina 2x HiDPI backing modes (f1=0x00000009, f2=0x00a00000 = ValidForHiRes | ValidForMirroring)
        for opt in display.options where !opt.isNative {
            let bw = opt.width * 2
            let bh = opt.height * 2
            add(packScaleEntry(width: bw, height: bh, flags1: 0x00000009, flags2: 0x00a00000))
        }

        // 3. Native panel resolution entry (matching Apple a040)
        add(packScaleEntry(width: nativeWidth, height: nativeHeight, flags1: 0x00000009, flags2: 0x00200000))
        if includeHeavyNative2x {
            add(packScaleEntry(width: nativeWidth * 2, height: nativeHeight * 2, flags1: 0x00000009, flags2: 0x00a00000))
        }

        let plist: [String: Any] = [
            "DisplayProductID": Int(display.productID),
            "DisplayVendorID": Int(display.vendorID),
            "DisplayProductName": display.name,
            "IOGFlags": 4,
            "scale-resolutions": entries
        ]

        return try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
    }

    /// Installs the native HiDPI DisplayOverride with macOS native administrator prompt (backs up any existing file).
    static func installNativeHiDPIOverride(
        for display: ConnectedDisplayInfo,
        nativeWidth: Int,
        nativeHeight: Int
    ) -> (ok: Bool, message: String) {
        guard let plistData = generateOverridePlistData(for: display, nativeWidth: nativeWidth, nativeHeight: nativeHeight) else {
            return (false, "Failed to encode DisplayOverrides plist.")
        }

        let tmpURL = FileManager.default.temporaryDirectory.appendingPathComponent("SharpScaler-DisplayOverride.plist")
        do {
            try plistData.write(to: tmpURL, options: .atomic)
        } catch {
            return (false, "Failed to stage temporary plist: \(error.localizedDescription)")
        }

        let dirPath = String(format: "/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-%x", display.vendorID)
        let dstPath = String(format: "%@/DisplayProductID-%x", dirPath, display.productID)
        let bakPath = "\(dstPath).sharpscaler.bak"

        let shellCmd = """
        mkdir -p '\(dirPath)' && \
        if [ -f '\(dstPath)' ] && [ ! -f '\(bakPath)' ]; then cp '\(dstPath)' '\(bakPath)'; fi && \
        cp '\(tmpURL.path)' '\(dstPath)' && \
        chmod 644 '\(dstPath)' && \
        chown root:wheel '\(dstPath)' && \
        defaults write /Library/Preferences/com.apple.windowserver DisplayResolutionEnabled -bool true
        """

        let res = runPrivilegedShell(shellCmd)
        try? FileManager.default.removeItem(at: tmpURL)
        if res.ok {
            return (true, "Native HiDPI profile installed (\(display.vendorProductTag)). Reboot once to activate 2× Retina modes.")
        }
        return (false, res.message)
    }

    static func removeNativeHiDPIOverride(for display: ConnectedDisplayInfo) -> (ok: Bool, message: String) {
        let dstPath = display.overridePath
        let bakPath = "\(dstPath).sharpscaler.bak"
        let shellCmd = """
        if [ -f '\(bakPath)' ]; then mv '\(bakPath)' '\(dstPath)'; else rm -f '\(dstPath)'; fi
        """
        let res = runPrivilegedShell(shellCmd)
        if res.ok {
            return (true, "Restored original display override. Reboot to return to stock modes.")
        }
        return (false, res.message)
    }

    private static func runPrivilegedShell(_ cmd: String) -> (ok: Bool, message: String) {
        let escaped = cmd
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = "do shell script \"\(escaped)\" with administrator privileges"
        let proc = Process()
        let errPipe = Pipe()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", script]
        proc.standardError = errPipe
        proc.standardOutput = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            if proc.terminationStatus == 0 {
                return (true, "OK")
            }
            let errText = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "Cancelled or denied."
            return (false, errText)
        } catch {
            return (false, error.localizedDescription)
        }
    }
}
