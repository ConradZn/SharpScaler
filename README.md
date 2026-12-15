<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="assets/icon-macos-dark.png?v=15" /><img src="assets/icon-macos-light.png?v=15" width="128" height="128" alt="SharpScaler Icon" /></picture>
</p>

<h1 align="center">SharpScaler</h1>

<p align="center">
  <strong>Native HiDPI &amp; Intel Pipe Scaler Studio for macOS.</strong><br/>
  Zero-mirroring Native 2× HiDPI for any display · Intel SKL / KBL / CFL / ICL hardware scaler · LenSMC-style Menu Bar Glass Popover &amp; Studio · macOS 13–26 Tahoe.
</p>

<p align="center">
  <a href="https://conradzn.github.io/SharpScaler/">Website &amp; Guide</a> ·
  <a href="https://github.com/ConradZn/SharpScaler/releases/latest">Download v2.2.0</a> ·
  <a href="#hardware-support">Hardware Support</a> ·
  <a href="#installation">Install</a> ·
  <a href="#build-from-source">Build</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%E2%80%9326%20Tahoe-18181B?style=flat-square&logo=apple&logoColor=white" alt="macOS 13–26 Tahoe" />
  <img src="https://img.shields.io/badge/C%2B%2B%20Kext%20%2B%20Swift-x86__64-27272A?style=flat-square&logo=swift&logoColor=white" alt="C++ Kext + Swift" />
  <img src="https://img.shields.io/badge/Intel%20iGPU-SKL%20%C2%B7%20KBL%20%C2%B7%20CFL%20%C2%B7%20ICL-3F3F46?style=flat-square" alt="Intel SKL KBL CFL ICL" />
  <img src="https://img.shields.io/badge/Lilu-1.6%2B%20%C2%B7%20WEG--safe-27272A?style=flat-square" alt="Lilu 1.6+ WEG-safe" />
</p>

---

<p align="center"><img src="docs/screenshots/studio.png?v=21" width="880" alt="SharpScaler Studio" /></p>

## Overview

When macOS runs a non-HiDPI scaled resolution (such as `1440×810` or `1344×756` on a `1920×1080` panel), the GPU renders a lightweight 1× framebuffer (avoiding 2× HiDPI GPU overhead) and hands scaling over to the hardware **Intel Pipe Scaler (`PS_CTRL_1_A` / `PS_WIN_POS_1_A` / `PS_WIN_SZ_1_A`)**.

By default macOS locks `PS_CTRL_1_A` to `0x80000000` (`PS_FILTER_MEDIUM`). **SharpScaler** gives you safe, live control over the display scaler without restarting and without conflicting with `WhateverGreen.kext`:

- **Live Intel iGPU Telemetry &amp; Zero-Idle Polling (`v2.2.0`)** — Live `IntelAccelerator` GPU utilization (`iGPU %`) and VRAM usage (`MB`) in the Menu Bar popover and Studio header, with event-driven `0.0%` idle background CPU usage.
- **Hardware-Downscaled HiDPI Pipeline Detection &amp; Smart Retina Boost** — Reads SkyLight's `kDisplayModeAcceleratorBackedFlag` live to distinguish **0% GPU-pass Hardware Pipe Scaler HiDPI (`HW PIPE 2×`)** (e.g. `1280×720`, `1344×756`, `1440×810` on 1080p) from extra-pass `GPU 2×` modes (`1536×864`, `1600×900`), and automatically engages Intel **`HQ 7×5 + Edge Enhance` (`0x91000000`)** + **`AppleFontSmoothing=0`** to eliminate soft non-integer Retina downscale blur.
- **Native HiDPI Scaling Engine (`SharpScaler.app`)** — Universal display auto-detection (`VendorID`/`ProductID`, native panel resolution, 16:9 / 16:10 / ultrawide presets) with 1-click Apple-native `DisplayOverrides` (`scale-resolutions` `0x00000009 / 0x00a00000` + `IOGFlags=4`) installation and instant SkyLight `2.0×` HiDPI mode switching — **single framebuffer, zero virtual-display mirroring overhead, optimal for Intel iGPUs**.
- **Studio &amp; Menu Bar Popover** — Built in native SwiftUI matching the `LenSMC` visual system (obsidian glass floating popover, bento cards, brushed-silver segmented bars, automatic Dock-icon hiding on close).
- **Live Filter Switching (`PS_CTRL`)** — Switch between `Medium 7×5` (`0x80000000`), `Edge Enhance` (`0x81000000`), `HQ 7×5 + Edge Enhance` (`0x91000000`), `Bilinear` (`0x81800000`), and hardware **Nearest-Neighbor** (`PS_COEF_SET0/1` on Intel Gen11 Ice Lake).
- **Pixel-Perfect Geometry (`PS_WIN_POS` / `PS_WIN_SZ`)** — Toggle between `Fullscreen`, **`1:1 Centered` (zero interpolation blur)**, and **`Integer Scale (k×)`** live on the next VBlank (~16 ms).
- **WhateverGreen-safe** — Resolves `ReadRegister32` / `WriteRegister32` directly via `KernelPatcher::solveSymbol` (never multi-routes them), eliminating Lilu short-jump conflicts with `WhateverGreen.kext`.
- **Two-layer Kill-Switch (`-ssoff`)** — Instantly disables all hooks and MMIO access at both Lilu and plugin level.
- **No-sudo IORegistry Telemetry** — Live register snapshots (`PIPE_SRCSZ`, `PS_CTRL_1_A`, `PS_WIN_POS_1_A`, `PS_WIN_SZ_1_A`, `SS_Applied`) readable anytime via `ioreg -rc SharpScaler -w 0`.

---

## Hardware Support

| Intel iGPU Generation | macOS Framebuffer Kext | `PS_CTRL` Filters | `1:1 Centered` &amp; `Integer k×` | Hardware Nearest-Neighbor (`PS_COEF`) |
| --- | --- | :---: | :---: | :---: |
| **Skylake (Gen9)** | `AppleIntelSKLGraphicsFramebuffer` | Medium / Edge / HQ / Bilinear | Yes | No *(Gen9 HW limit)* |
| **Kaby Lake (Gen9.5)** | `AppleIntelKBLGraphicsFramebuffer` | Medium / Edge / HQ / Bilinear | Yes | No *(Gen9.5 HW limit)* |
| **Coffee / Whiskey Lake (UHD 620)** | `AppleIntelCFLGraphicsFramebuffer` | Medium / Edge / HQ / Bilinear | Yes | No *(Gen9.5 HW limit)* |
| **Ice Lake (Gen11, 10th Gen)** | `AppleIntelICLLPGraphicsFramebuffer` | Medium / Edge / Bilinear | Yes | **Yes** *(17×7 `0x0800`/`0x3000`)* |

> **Note on UHD 620 (Gen9.5):** Programmable `PS_COEF_*` tables (true hardware Nearest-Neighbor) were introduced in Intel Gen10/Gen11 (Ice Lake). On Gen9.5 (UHD 620), use the built-in **Sharp HiDPI Engine** (`1344×756` / `1440×810` / `1536×864` → native `1920×1080` panel) for crystal-clear Retina text &amp; icons, or use **`1:1 Centered`**, **`Integer Scale`**, and **`AppleFontSmoothing`** for direct 1× scaling.

---

## Installation

### 1. OpenCore (`SharpScaler.kext`)
1. Download **`SharpScaler-1.1.0-RELEASE.zip`** (or `DEBUG` for verbose logging) from [Releases](https://github.com/ConradZn/SharpScaler/releases/latest) and copy `SharpScaler.kext` to `EFI/OC/Kexts/`.
2. Add it to `config.plist → Kernel → Add` **after** `Lilu.kext` and `WhateverGreen.kext`:

```xml
<dict>
    <key>Arch</key>
    <string>x86_64</string>
    <key>BundlePath</key>
    <string>SharpScaler.kext</string>
    <key>Comment</key>
    <string>SharpScaler Intel Pipe Scaler control</string>
    <key>Enabled</key>
    <true/>
    <key>ExecutablePath</key>
    <string>Contents/MacOS/SharpScaler</string>
    <key>MaxKernel</key>
    <string></string>
    <key>MinKernel</key>
    <string>22.0.0</string>
    <key>PlistPath</key>
    <string>Contents/Info.plist</string>
</dict>
```

3. Optional `boot-args` (without boot-args the plugin stays safely read-only):

| Boot-arg | Description |
| --- | --- |
| `-ssoff` | **Kill-switch** — completely disables plugin |
| `-ssdbg` | Enable debug logging (Debug build) |
| `-ssbeta` | Allow loading on newer/beta macOS versions |
| `ssfilter=0..4` | `0` = passthrough, `1` = medium, `2` = edge-enhance, `3` = bilinear, `4` = nearest *(Gen11 ICL)* |
| `ssgeom=0..2` | `0` = fullscreen, `1` = 1:1 centered, `2` = integer scale (`k×`) |
| `-sshq` | Force `PS_SCALER_MODE_HQ` (Gen9.5) |
| `-ssdryrun` | Force read-only diagnostics |
| `-sslogregs` | Include inactive scalers in IORegistry snapshots |

### 2. Companion App (`SharpScaler.app`)
1. Download **`SharpScaler-2.2.0-App.zip`** from [Releases](https://github.com/ConradZn/SharpScaler/releases/latest) and move `SharpScaler.app` to `/Applications`.
2. Open **SharpScaler** — use Menu Bar, keys **`1`–`5`** (filter), **`F` / `C` / `I`** (geometry), or enable **LaunchAgent auto-apply** so your chosen profile persists across reboots & wake without touching `config.plist`.
3. Optional CLI usage: `SharpScaler.app/Contents/MacOS/SharpScaler --status` or `--filter edge --geom centered`.

---

## Build from Source

Works with either full Xcode (`xcodebuild`) or Apple Command Line Tools (`clang++`, `swiftc`):

```bash
git clone https://github.com/ConradZn/SharpScaler.git
cd SharpScaler

./scripts/build.sh all      # Fetches MacKernelSDK + Debug Lilu.kext and builds Debug & Release kexts
./scripts/build-app.sh      # Builds SharpScaler.app with AppIcon.icns
```

---

<p align="center">
  <a href="https://buymeacoffee.com/ieu8wenfjg"><picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/ConradZn/ConradZn/main/assets/bmc-readme-banner-dark.png?v=15" /><img src="https://raw.githubusercontent.com/ConradZn/ConradZn/main/assets/bmc-readme-banner-light.png?v=15" width="760" alt="Support ConradZn on Buy Me a Coffee" /></picture></a>
</p>

<p align="center">
  <a href="https://github.com/ConradZn">ConradZn</a> · Built with <a href="https://github.com/acidanthera/Lilu">Lilu</a> &amp; <a href="https://github.com/acidanthera/MacKernelSDK">MacKernelSDK</a>
</p>
