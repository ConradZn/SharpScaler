<p align="center">
  <img src="docs/assets/icon.png" alt="SharpScaler PrismUI v3 Icon" width="128" height="128" />
</p>

<h1 align="center">SharpScaler</h1>

<p align="center">
  <strong>Lilu plugin (macOS kext) &amp; nativní řídicí aplikace pro hardwarový Intel Pipe Scaler / Panel Fitter na macOS 13 Ventura – macOS 26 Tahoe</strong>
</p>

<p align="center">
  <code>x86_64</code> • <code>Lilu 1.6+</code> • <code>Intel KBL / CFL / ICL</code> • <code>WhateverGreen-safe</code> • <code>Live Runtime Control</code>
</p>

<p align="center">
  <a href="https://conradzn.github.io/SharpScaler/"><strong>Web &amp; Vysvětlivky (PrismUI v3)</strong></a> •
  <a href="https://github.com/ConradZn/SharpScaler/releases/latest"><strong>Stáhnout v1.0.0 (Kext + App)</strong></a>
</p>

---

## Co SharpScaler dělá

Když na macOS nastavíš non-HiDPI škálované rozlišení (např. `1440×810` nebo `1344×756` na `1920×1080` panelu), Intel iGPU vyrenderuje lehký 1× framebuffer bez 2× HiDPI GPU zátěže a roztažení na nativní panel předá hardwarovému **Intel Pipe Scaleru (`PS_CTRL_1_A` / `PS_WIN_POS_1_A` / `PS_WIN_SZ_1_A`)**.

macOS ale ve výchozím nastavení zapíná měkký filtr `PS_FILTER_MEDIUM` (`0x80000000`) a uživatel nemá žádný způsob, jak:
- změnit hardwarový filtr Pipe Scaleru (`Medium 7×5`, `Edge Enhance`, `HQ 7×5`, `Bilinear`, nebo na Intel Gen11 Ice Lake skutečný programovatelný **Nearest-Neighbor** přes `PS_COEF_*`),
- přepnout výstupní geometrii na **1:1 Vycentrované (Pixel-Perfect bez rozmazání)** nebo **Integer Scale (k×)**,
- nebo živě číst a ladit MMIO registry scaleru za běhu bez restartu a bez konfliktu s `WhateverGreen.kext`.

**SharpScaler** tohle všechno přináší jako čistý, bezpečný Lilu plugin + nativní 100KB macOS aplikaci `SharpScaler.app`.

---

## Podporovaný hardware a reálné možnosti

| Intel iGPU generace | Framebuffer kext | `PS_CTRL` filtry (`Medium` / `Edge Enhance` / `Bilinear`) | `HQ 7×5` mód | `1:1 Centered` &amp; `Integer Scale` | Hardwarový **Nearest-Neighbor** (`PS_COEF_*`) |
| --- | --- | :---: | :---: | :---: | :---: |
| **Kaby Lake (Gen9.5)** | `AppleIntelKBLGraphicsFramebuffer` | Ano | Ano | Ano | Ne *(HW limit Gen9.5)* |
| **Coffee Lake / Whiskey Lake (Gen9.5, např. UHD 620)** | `AppleIntelCFLGraphicsFramebuffer` | Ano | Ano | Ano | Ne *(HW limit Gen9.5)* |
| **Ice Lake (Gen11, 10th Gen)** | `AppleIntelICLLPGraphicsFramebuffer` | Ano | — *(Gen11 unified)* | Ano | **Ano** *(17×7 `0x0800`/`0x3000` koeficienty)* |

> **Férová technická poznámka pro UHD 620 (Gen9.5):** Intel přidal programovatelné tabulky koeficientů `PS_COEF_*` (skutečný hardwarový Nearest-Neighbor) až od Gen11 Ice Lake. Na Gen9.5 (UHD 620) jsou `Medium`, `Edge Enhance` i `Bilinear` vestavěné interpolační filtry — u neceločíselného škálování (`1440×810 → 1920×1080`) je rozdíl jemný, zatímco režimy **1:1 Centered**, **Integer Scale** (např. `960×540 → 2×`) a doladění `AppleFontSmoothing` přinášejí okamžitě viditelný výsledek.

---

## Bezpečnost a koexistence s WhateverGreen

- **Nulový konflikt s `WhateverGreen.kext`:** SharpScaler **neroutuje** `ReadRegister32` ani `WriteRegister32` (které WhateverGreen hookuje short-jumpem). Místo toho adresy pouze bezpečně vyřeší přes `KernelPatcher::solveSymbol` a volá je přímo při `setDisplayMode` / `deliverFramebufferNotification` (routováno přes `routeMultipleLong`).
- **Výchozí režim je pasivní (`ssfilter=0`):** Bez `boot-args` kext nic nemění a slouží jen k read-only diagnostice.
- **Dvouvrstvý kill-switch (`-ssoff`):** Okamžitě vypne celý plugin na úrovni Lilu i interního guardu — neproběhne jediný hook ani MMIO přístup.
- **Whitelisted runtime ovládání:** `SharpScaler::setProperties` povoluje z user-space pouze bezpečné enum hodnoty filtru a geometrie — nikdy neumožňuje libovolný zápis do MMIO z user-space.

---

## Instalace do OpenCore (`config.plist`)

1. Zkopíruj `SharpScaler.kext` do `EFI/OC/Kexts/SharpScaler.kext`.
2. Přidej jej do `Kernel -> Add` **až za `Lilu.kext` a `WhateverGreen.kext`**:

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

3. Volitelně nastav `boot-args` v `NVRAM -> Add -> 7C436110-AB2A-4BBB-A880-FE41995C9F82 -> boot-args`:

| Boot-arg | Význam |
| --- | --- |
| `-ssoff` | **Kill-switch** — kompletně vypne plugin |
| `-ssdbg` | Zapne debug logování (v Debug buildu) |
| `-ssbeta` | Povolí načtení na novějších / beta verzích macOS |
| `ssfilter=0..4` | `0` = passthrough, `1` = `medium-7x5`, `2` = `edge-enhance`, `3` = `bilinear`, `4` = `nearest` *(Gen11 ICL)* |
| `ssgeom=0..2` | `0` = `fullscreen`, `1` = `1:1 centered`, `2` = `integer scale (k×)` |
| `-sshq` | Vynutí `PS_SCALER_MODE_HQ` (Gen9/9.5) |
| `-ssdryrun` | Vynutí read-only režim i při nastaveném `ssfilter` |
| `-sslogregs` | Zapisuje do snapshotu i neaktivní Pipe Scalery |

---

## Živé ovládání a diagnostika

- Otevři **`SharpScaler.app`** — klávesami **`1`–`5`** přepínej filtr a klávesami **`F` / `C` / `I`** přepínej geometrii (`Fullscreen` / `1:1 Centered` / `Integer k×`) okamžitě na dalším VBlanku (~16 ms) bez restartu a bez `sudo`.
- Kompletní živý stav MMIO registrů kdykoli v Terminálu (bez `sudo`):

```bash
ioreg -rc SharpScaler -w 0
```

---

## Build ze zdrojového kódu

Vyžaduje buď plný Xcode (`xcodebuild`), nebo jen Apple Command Line Tools (`clang++`, `swiftc`):

```bash
# Stažení MacKernelSDK + Debug Lilu.kext a build Debug + Release kextu (x86_64)
./scripts/build.sh all

# Build nativní macOS aplikace SharpScaler.app (včetně AppIcon.icns)
./scripts/build-app.sh
```

Výstupy najdeš v `build/Debug/SharpScaler.kext`, `build/Release/SharpScaler.kext` a `build/SharpScaler.app`.

---

## Licence a poděkování

Postaveno na [Acidanthera Lilu](https://github.com/acidanthera/Lilu) a [MacKernelSDK](https://github.com/acidanthera/MacKernelSDK). Definice registrů a Gen11 koeficientů vycházejí z Intel Graphics PRM a Linux DRM `i915` (`skl_scaler.c`).
