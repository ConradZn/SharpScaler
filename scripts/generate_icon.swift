#!/usr/bin/env swift
import Foundation
import Cocoa
import CoreGraphics

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let rootDir = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let assetsDir = rootDir.appendingPathComponent("assets")
let resDir = rootDir.appendingPathComponent("Resources")
let docsDir = rootDir.appendingPathComponent("docs")
let docsAssetsDir = docsDir.appendingPathComponent("assets")

try FileManager.default.createDirectory(at: assetsDir, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: resDir, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: docsAssetsDir, withIntermediateDirectories: true)

/// Helper to build a rounded polygon path from points (with per-vertex corner radius).
/// Coordinates are in a 1024x1024 top-left-origin design grid (flipped automatically for CGContext).
func makeRoundedPoly(_ pts: [(CGFloat, CGFloat, CGFloat)], scale: CGFloat) -> CGPath {
    let n = pts.count
    let p = CGMutablePath()

    func pt(_ idx: Int) -> CGPoint {
        let t = pts[(idx + n) % n]
        return CGPoint(x: t.0 * scale, y: (1024.0 - t.1) * scale)
    }

    for i in 0..<n {
        let prev = pt(i - 1)
        let curr = pt(i)
        let next = pt(i + 1)
        let rad = pts[i].2 * scale

        let v1 = CGPoint(x: prev.x - curr.x, y: prev.y - curr.y)
        let v2 = CGPoint(x: next.x - curr.x, y: next.y - curr.y)
        let l1 = hypot(v1.x, v1.y)
        let l2 = hypot(v2.x, v2.y)

        if rad <= 0.01 || l1 < 0.01 || l2 < 0.01 {
            if i == 0 { p.move(to: curr) } else { p.addLine(to: curr) }
            continue
        }

        let u1 = CGPoint(x: v1.x / l1, y: v1.y / l1)
        let u2 = CGPoint(x: v2.x / l2, y: v2.y / l2)
        let dot = max(-0.999, min(0.999, u1.x * u2.x + u1.y * u2.y))
        let angle = acos(dot)
        let tanHalf = tan(angle * 0.5)
        let dist = min(rad / max(0.05, tanHalf), min(l1, l2) * 0.48)

        let pStart = CGPoint(x: curr.x + u1.x * dist, y: curr.y + u1.y * dist)
        let pEnd   = CGPoint(x: curr.x + u2.x * dist, y: curr.y + u2.y * dist)

        if i == 0 {
            p.move(to: pStart)
        } else {
            p.addLine(to: pStart)
        }
        p.addQuadCurve(to: pEnd, control: curr)
    }
    p.closeSubpath()
    return p
}

/// Builds a single, seamless, designer-grade connected "SS" ligature monogram in brushed-silver 3D.
/// Uses true cubic Bezier curves with smooth outer loops and crisp machined terminal cuts
/// (matching the sculptural precision of ConradZn's CZ monogram & LenSMC — no boxy "5" corners).
func makeConnectedSSPaths(scale: CGFloat) -> [CGPath] {
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x * scale, y: (1024.0 - y) * scale)
    }

    // Build two sculpted, smooth geometric S-ribbons (thick precision stroke converted to clean outline)
    // seamlessly fused via a continuous diagonal ligature spine — rendered as one unified machined piece!
    func strokedRibbon(_ path: CGPath, width: CGFloat) -> CGPath {
        return path.copy(
            strokingWithWidth: width * scale,
            lineCap: .butt,
            lineJoin: .round,
            miterLimit: 4.0
        )
    }

    // Left S spine: elegant, smooth geometric S centered around x=352, y=476
    let s1 = CGMutablePath()
    s1.move(to: p(476, 272))
    s1.addCurve(to: p(342, 232), control1: p(444, 240), control2: p(398, 232))
    s1.addCurve(to: p(246, 336), control1: p(274, 232), control2: p(246, 278))
    s1.addCurve(to: p(358, 444), control1: p(246, 404), control2: p(296, 424))
    s1.addCurve(to: p(468, 560), control1: p(428, 466), control2: p(468, 496))
    s1.addCurve(to: p(350, 670), control1: p(468, 632), control2: p(418, 670))
    s1.addCurve(to: p(214, 624), control1: p(286, 670), control2: p(244, 654))

    // Right S spine: twin geometric S interlocked smoothly on the diagonal, centered around x=672, y=548
    let s2 = CGMutablePath()
    s2.move(to: p(810, 400))
    s2.addCurve(to: p(674, 354), control1: p(780, 370), control2: p(738, 354))
    s2.addCurve(to: p(556, 464), control1: p(606, 354), control2: p(556, 392))
    s2.addCurve(to: p(666, 580), control1: p(556, 528), control2: p(596, 558))
    s2.addCurve(to: p(778, 688), control1: p(728, 600), control2: p(778, 620))
    s2.addCurve(to: p(682, 792), control1: p(778, 746), control2: p(750, 792))
    s2.addCurve(to: p(548, 752), control1: p(626, 792), control2: p(580, 784))

    // Seamless diagonal ligature curve whose endpoints terminate cleanly inside the thick spine
    // of S1 and S2 so zero cap bumps ever protrude outside the inner counters.
    let ligature = CGMutablePath()
    ligature.move(to: p(450, 588))
    ligature.addCurve(to: p(574, 436), control1: p(508, 550), control2: p(516, 474))

    let strokeW: CGFloat = 94.0
    let o1 = strokedRibbon(s1, width: strokeW)
    let o2 = strokedRibbon(s2, width: strokeW)
    let oL = strokedRibbon(ligature, width: 84.0)

    if #available(macOS 13.0, *) {
        let unified = o1.union(o2).union(oL)
        return [unified]
    }
    return [o1, o2, oL]
}

/// Renders the exact ConradZn PrismUI v3 macOS icon tile:
/// - Full-bleed 1024x1024 squircle (matching Aera / LenSMC / Glyph)
/// - Deep obsidian/graphite surface + subtle bottom atmospheric light wash (cool ice-blue left, warm amber right)
/// - Machined bevel outer squircle rim
/// - Machined 3D brushed-silver connected "SS" with extruded side wall + specular white bevel edge
func renderPrismV3Icon(pixelSize: Int) -> Data {
    let s = CGFloat(pixelSize)
    let scale = s / 1024.0
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    ctx.clear(CGRect(x: 0, y: 0, width: s, height: s))

    let fullRect = CGRect(x: 0, y: 0, width: s, height: s)
    let outerRadius = s * 0.2237
    let outerSquircle = CGPath(roundedRect: fullRect, cornerWidth: outerRadius, cornerHeight: outerRadius, transform: nil)

    // 1. Clip to full-bleed macOS squircle
    ctx.saveGState()
    ctx.addPath(outerSquircle)
    ctx.clip()

    // 2. Outer machined bezel fill (matches top-rim rgb(124,124,126) -> dark lower rim)
    let rimColors = [
        CGColor(colorSpace: cs, components: [124.0/255.0, 124.0/255.0, 127.0/255.0, 1.0])!,
        CGColor(colorSpace: cs, components: [74.0/255.0,  75.0/255.0,  79.0/255.0,  1.0])!,
        CGColor(colorSpace: cs, components: [44.0/255.0,  46.0/255.0,  51.0/255.0,  1.0])!,
        CGColor(colorSpace: cs, components: [56.0/255.0,  56.0/255.0,  59.0/255.0,  1.0])!
    ] as CFArray
    let rimGrad = CGGradient(colorsSpace: cs, colors: rimColors, locations: [0.0, 0.28, 0.72, 1.0])!
    ctx.drawLinearGradient(rimGrad, start: CGPoint(x: s * 0.5, y: s), end: CGPoint(x: s * 0.5, y: 0), options: [])

    // 3. Inner recessed obsidian tile (~18px inset on 1024 canvas, matching LenSMC/Glyph/Aera)
    let bezel = s * (18.0 / 1024.0)
    let innerRect = fullRect.insetBy(dx: bezel, dy: bezel)
    let innerRadius = max(1.0, outerRadius - bezel * 0.85)
    let innerSquircle = CGPath(roundedRect: innerRect, cornerWidth: innerRadius, cornerHeight: innerRadius, transform: nil)

    ctx.saveGState()
    ctx.addPath(innerSquircle)
    ctx.clip()

    // Deep obsidian-graphite vertical satin base (matches sampled rgb(74,74,78) top -> rgb(26,28,32) mid -> rgb(14,16,20) bottom)
    let baseColors = [
        CGColor(colorSpace: cs, components: [68.0/255.0, 68.0/255.0, 72.0/255.0, 1.0])!,
        CGColor(colorSpace: cs, components: [38.0/255.0, 39.0/255.0, 43.0/255.0, 1.0])!,
        CGColor(colorSpace: cs, components: [24.0/255.0, 25.0/255.0, 29.0/255.0, 1.0])!,
        CGColor(colorSpace: cs, components: [16.0/255.0, 18.0/255.0, 22.0/255.0, 1.0])!
    ] as CFArray
    let baseGrad = CGGradient(colorsSpace: cs, colors: baseColors, locations: [0.0, 0.35, 0.72, 1.0])!
    ctx.drawLinearGradient(baseGrad, start: CGPoint(x: s * 0.5, y: s), end: CGPoint(x: s * 0.5, y: 0), options: [])

    // Subtle bottom-left cool ice-blue atmospheric wash (sampled rgb(47,70,89))
    let blueCenter = CGPoint(x: s * 0.20, y: s * 0.08)
    let blueColors = [
        CGColor(colorSpace: cs, components: [52.0/255.0, 96.0/255.0, 134.0/255.0, 0.58])!,
        CGColor(colorSpace: cs, components: [36.0/255.0, 64.0/255.0, 92.0/255.0,  0.26])!,
        CGColor(colorSpace: cs, components: [16.0/255.0, 20.0/255.0, 26.0/255.0,  0.00])!
    ] as CFArray
    let blueGrad = CGGradient(colorsSpace: cs, colors: blueColors, locations: [0.0, 0.48, 1.0])!
    ctx.drawRadialGradient(blueGrad, startCenter: blueCenter, startRadius: 0, endCenter: blueCenter, endRadius: s * 0.54, options: [])

    // Subtle bottom-right warm amber atmospheric wash (sampled rgb(86,65,47))
    let amberCenter = CGPoint(x: s * 0.80, y: s * 0.08)
    let amberColors = [
        CGColor(colorSpace: cs, components: [132.0/255.0, 88.0/255.0, 50.0/255.0, 0.55])!,
        CGColor(colorSpace: cs, components: [94.0/255.0,  62.0/255.0, 36.0/255.0, 0.24])!,
        CGColor(colorSpace: cs, components: [20.0/255.0,  18.0/255.0, 18.0/255.0, 0.00])!
    ] as CFArray
    let amberGrad = CGGradient(colorsSpace: cs, colors: amberColors, locations: [0.0, 0.48, 1.0])!
    ctx.drawRadialGradient(amberGrad, startCenter: amberCenter, startRadius: 0, endCenter: amberCenter, endRadius: s * 0.54, options: [])

    // Subtle center top-to-bottom vignette to give recessed depth
    let vigCenter = CGPoint(x: s * 0.5, y: s * 0.52)
    let vigColors = [
        CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.04])!,
        CGColor(colorSpace: cs, components: [0.0, 0.0, 0.0, 0.00])!,
        CGColor(colorSpace: cs, components: [0.0, 0.0, 0.0, 0.20])!
    ] as CFArray
    let vigGrad = CGGradient(colorsSpace: cs, colors: vigColors, locations: [0.0, 0.60, 1.0])!
    ctx.drawRadialGradient(vigGrad, startCenter: vigCenter, startRadius: 0, endCenter: vigCenter, endRadius: s * 0.68, options: [])

    // 4. Machined 3D brushed-silver connected "SS" emblem
    let shapes = makeConnectedSSPaths(scale: scale)

    // 4a. Soft ambient drop shadow cast onto dark obsidian plate
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 14.0 * scale, height: -26.0 * scale),
        blur: 36.0 * scale,
        color: CGColor(colorSpace: cs, components: [0, 0, 0, 0.65])!
    )
    ctx.setFillColor(CGColor(colorSpace: cs, components: [0.05, 0.05, 0.06, 1.0])!)
    for path in shapes {
        ctx.addPath(path)
        ctx.fillPath()
    }
    ctx.restoreGState()

    // 4b. Crisp 3D extruded machined side wall (stepped along (+16, -22) vector like LenSMC & ConradZn CZ)
    let depthSteps = max(4, Int(round(24.0 * scale)))
    let dxTotal = 16.0 * scale
    let dyTotal = -22.0 * scale
    for step in stride(from: depthSteps, through: 1, by: -1) {
        let t = CGFloat(step) / CGFloat(depthSteps)
        let ox = dxTotal * t
        let oy = dyTotal * t
        // Side wall shading: darker at bottom edge, lighter closer to face
        let shade = 0.25 + (1.0 - t) * 0.14
        ctx.saveGState()
        ctx.translateBy(x: ox, y: oy)
        ctx.setFillColor(CGColor(colorSpace: cs, components: [shade, shade + 0.01, shade + 0.03, 1.0])!)
        for path in shapes {
            ctx.addPath(path)
            ctx.fillPath()
        }
        ctx.restoreGState()
    }

    // 4c. Union clip for the top brushed-silver machined face
    let combined = CGMutablePath()
    for path in shapes { combined.addPath(path) }

    ctx.saveGState()
    ctx.addPath(combined)
    ctx.clip()

    // Brushed metallic silver gradient (bright white-silver top-right -> cool satin silver -> subtle steel lower-left)
    let metalColors = [
        CGColor(colorSpace: cs, components: [252.0/255.0, 253.0/255.0, 255.0/255.0, 1.0])!,
        CGColor(colorSpace: cs, components: [228.0/255.0, 231.0/255.0, 237.0/255.0, 1.0])!,
        CGColor(colorSpace: cs, components: [190.0/255.0, 194.0/255.0, 203.0/255.0, 1.0])!,
        CGColor(colorSpace: cs, components: [148.0/255.0, 152.0/255.0, 162.0/255.0, 1.0])!
    ] as CFArray
    let metalGrad = CGGradient(colorsSpace: cs, colors: metalColors, locations: [0.0, 0.36, 0.72, 1.0])!
    ctx.drawLinearGradient(
        metalGrad,
        start: CGPoint(x: s * 0.78, y: s * 0.82),
        end: CGPoint(x: s * 0.22, y: s * 0.18),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    // Subtle secondary diagonal sheen across the brushed metal face
    let sheenColors = [
        CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.00])!,
        CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.22])!,
        CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.00])!
    ] as CFArray
    let sheenGrad = CGGradient(colorsSpace: cs, colors: sheenColors, locations: [0.22, 0.50, 0.78])!
    ctx.drawLinearGradient(
        sheenGrad,
        start: CGPoint(x: s * 0.15, y: s * 0.90),
        end: CGPoint(x: s * 0.85, y: s * 0.10),
        options: []
    )

    // Subtle cool/warm ambient bounce on the bottom face of the silver (ties glyph into background wash)
    ctx.drawRadialGradient(
        CGGradient(colorsSpace: cs, colors: [
            CGColor(colorSpace: cs, components: [0.35, 0.58, 0.82, 0.12])!,
            CGColor(colorSpace: cs, components: [0.35, 0.58, 0.82, 0.00])!
        ] as CFArray, locations: [0.0, 1.0])!,
        startCenter: CGPoint(x: s * 0.26, y: s * 0.24),
        startRadius: 0,
        endCenter: CGPoint(x: s * 0.26, y: s * 0.24),
        endRadius: s * 0.35,
        options: []
    )
    ctx.drawRadialGradient(
        CGGradient(colorsSpace: cs, colors: [
            CGColor(colorSpace: cs, components: [0.85, 0.62, 0.38, 0.13])!,
            CGColor(colorSpace: cs, components: [0.85, 0.62, 0.38, 0.00])!
        ] as CFArray, locations: [0.0, 1.0])!,
        startCenter: CGPoint(x: s * 0.72, y: s * 0.22),
        startRadius: 0,
        endCenter: CGPoint(x: s * 0.72, y: s * 0.22),
        endRadius: s * 0.35,
        options: []
    )
    ctx.restoreGState()

    // 4d. Crisp machined white specular bevel stroke along the face perimeter (just like LenSMC & Glyph)
    ctx.saveGState()
    ctx.addPath(combined)
    ctx.clip()
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.85])!)
    ctx.setLineWidth(max(1.5, 10.0 * scale))
    for path in shapes {
        ctx.addPath(path)
        ctx.strokePath()
    }
    ctx.restoreGState()

    // Thin outer highlight hairline to keep edges razor-sharp at small Dock sizes
    ctx.saveGState()
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [0.95, 0.96, 0.99, 0.55])!)
    ctx.setLineWidth(max(1.0, 2.5 * scale))
    for path in shapes {
        ctx.addPath(path)
        ctx.strokePath()
    }
    ctx.restoreGState()

    ctx.restoreGState() // end inner squircle clip
    ctx.restoreGState() // end outer squircle clip

    let outCG = ctx.makeImage()!
    let rep = NSBitmapImageRep(cgImage: outCG)
    return rep.representation(using: .png, properties: [:])!
}

let png1024 = renderPrismV3Icon(pixelSize: 1024)
try png1024.write(to: assetsDir.appendingPathComponent("icon-1024.png"))
try png1024.write(to: resDir.appendingPathComponent("AppIcon-1024.png"))
try renderPrismV3Icon(pixelSize: 512).write(to: docsAssetsDir.appendingPathComponent("icon.png"))
try renderPrismV3Icon(pixelSize: 256).write(to: docsDir.appendingPathComponent("apple-touch-icon.png"))
print("Generated exact ConradZn PrismUI v3 brushed-silver 3D SharpScaler icons!")
