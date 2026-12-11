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

/// Builds the exact 2-column architectural "SS" geometric mark from the user's reference:
/// - Top row: 2 parallel-slanted quarter-turn lobes (smooth vertical-to-slanted curve, crisp right cut, rising bottom edge)
/// - Middle band: 1 bold continuous diagonal S-spine with exact 180-degree rotational symmetry and G1 tangent-continuous bends
/// - Bottom row: 2 exact 180-degree rotated lobes
func makeConnectedSSPaths(scale: CGFloat) -> [CGPath] {
    // Coordinates in a 1024x1024 top-left-origin design grid (flipped automatically to CGContext)
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x * scale, y: (1024.0 - y) * scale)
    }

    // Centered cleanly inside the 1024x1024 squircle:
    // X: 236 .. 788 (width = 552, 2 columns of 268 each with a crisp 16px machined seam)
    // Y: 244 .. 780 (height = 536, perfectly centered around 512)
    let xL: CGFloat = 236.0
    let xR: CGFloat = 788.0
    let totalW: CGFloat = xR - xL // 552
    let seam: CGFloat = 16.0

    let colW: CGFloat = (totalW - seam) * 0.5 // 268
    let c1L = xL
    let c1R = xL + colW
    let c2L = c1R + seam
    let c2R = xR

    let yMidTop: CGFloat = 406.0   // top lobes' lower-left sharp tip
    let yMidBot: CGFloat = 618.0   // bottom lobes' upper-right sharp tip (406 + 618 = 1024)
    let lobeRise: CGFloat = 40.0   // upward slant across one column width (parallel top & bottom edges)
    let lobeThick: CGFloat = 122.0 // vertical ribbon thickness of each lobe
    let curveK: CGFloat = 0.60     // smooth Swiss/Apple curve tension

    // Helper: Top lobe spanning [ax .. bx]
    // Smooth G1 curve from vertical left tangent at (ax, yMidTop) into the slanted top edge
    func makeTopLobe(ax: CGFloat, bx: CGFloat) -> CGPath {
        let w = bx - ax
        let yRightBot = yMidTop - lobeRise       // 366
        let yTopRight = yRightBot - lobeThick    // 244
        let slope = -lobeRise / w                // gently rising upward to the right
        // Virtual top-left corner where vertical x=ax meets the slanted top edge
        let vx = ax
        let vy = yTopRight - slope * w           // = yMidTop - lobeThick = 284

        // Tangent join point on the slanted top edge
        let rX = w * 0.68
        let jx = ax + rX
        let jy = vy + slope * rX

        let path = CGMutablePath()
        // Bottom-left sharp tip
        path.move(to: p(ax, yMidTop))
        // G1 smooth curve: vertical tangent at start, exact slanted-edge tangent at join
        path.addCurve(
            to: p(jx, jy),
            control1: p(ax, yMidTop + curveK * (vy - yMidTop)),
            control2: p(jx + curveK * (vx - jx), jy + curveK * (vy - jy))
        )
        // Slanted top edge to top-right corner
        path.addLine(to: p(bx, yTopRight))
        // Straight right vertical edge down
        path.addLine(to: p(bx, yRightBot))
        // Parallel slanted bottom edge back to sharp bottom-left tip
        path.addLine(to: p(ax, yMidTop))
        path.closeSubpath()
        return path
    }

    // Helper: Exact 180-degree rotated Bottom lobe spanning [ax .. bx]
    func makeBottomLobe(ax: CGFloat, bx: CGFloat) -> CGPath {
        let w = bx - ax
        let yLeftTop = yMidBot + lobeRise        // 658
        let yBotLeft = yLeftTop + lobeThick      // 780
        let slope = -lobeRise / w                // gently rising upward to the right
        // Virtual bottom-right corner where vertical x=bx meets the slanted bottom edge
        let vx = bx
        let vy = yBotLeft + slope * w            // = yMidBot + lobeThick = 740

        // Tangent join point on the slanted bottom edge
        let rX = w * 0.68
        let jx = bx - rX
        let jy = vy - slope * rX

        let path = CGMutablePath()
        // Top-right sharp tip
        path.move(to: p(bx, yMidBot))
        // G1 smooth curve: vertical tangent at start, exact slanted-edge tangent at join
        path.addCurve(
            to: p(jx, jy),
            control1: p(bx, yMidBot + curveK * (vy - yMidBot)),
            control2: p(jx + curveK * (vx - jx), jy + curveK * (vy - jy))
        )
        // Slanted bottom edge to bottom-left corner
        path.addLine(to: p(ax, yBotLeft))
        // Straight left vertical edge up
        path.addLine(to: p(ax, yLeftTop))
        // Parallel slanted top edge back to sharp top-right tip
        path.addLine(to: p(bx, yMidBot))
        path.closeSubpath()
        return path
    }

    // Center continuous diagonal S-spine connecting both columns (100% 180-deg point symmetric)
    let gapV: CGFloat = 12.0
    let yBarTopL = yMidTop + gapV           // 418
    let yBarBotR = yMidBot - gapV           // 606
    let barThick: CGFloat = 114.0           // matches lobe visual weight
    // Virtual outer-right and outer-left corners where the diagonals meet the verticals
    let vRx = xR
    let vRy = yBarBotR - barThick           // 492
    let vLx = xL
    let vLy = yBarTopL + barThick           // 532

    let barSlope = (vRy - yBarTopL) / totalW // +74 / 552 ≈ +0.134 (clean downward diagonal)
    let bendX: CGFloat = 156.0

    // Upper diagonal tangent join point near right bend
    let bRx = xR - bendX
    let bRy = vRy - barSlope * bendX
    // Lower diagonal tangent join point near left bend
    let bLx = xL + bendX
    let bLy = vLy + barSlope * bendX

    let midBar = CGMutablePath()
    // Sharp top-left tip (forms iconic triangular V-wedge beneath first top lobe)
    midBar.move(to: p(xL, yBarTopL))
    // Straight upper diagonal to tangent join
    midBar.addLine(to: p(bRx, bRy))
    // G1 smooth outer-right bend into vertical right tangent at bottom-right tip
    midBar.addCurve(
        to: p(xR, yBarBotR),
        control1: p(bRx + curveK * (vRx - bRx), bRy + curveK * (vRy - bRy)),
        control2: p(xR, yBarBotR + curveK * (vRy - yBarBotR))
    )
    // Straight lower diagonal to tangent join
    midBar.addLine(to: p(bLx, bLy))
    // G1 smooth outer-left bend into vertical left tangent at top-left tip
    midBar.addCurve(
        to: p(xL, yBarTopL),
        control1: p(bLx + curveK * (vLx - bLx), bLy + curveK * (vLy - bLy)),
        control2: p(xL, yBarTopL + curveK * (vLy - yBarTopL))
    )
    midBar.closeSubpath()

    return [
        makeTopLobe(ax: c1L, bx: c1R),
        makeTopLobe(ax: c2L, bx: c2R),
        midBar,
        makeBottomLobe(ax: c1L, bx: c1R),
        makeBottomLobe(ax: c2L, bx: c2R),
    ]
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

    // 4b. Crisp 3D extruded machined side wall (tighter relief matching LenSMC & ConradZn PrismUI v3)
    let depthSteps = max(4, Int(round(18.0 * scale)))
    let dxTotal = 9.0 * scale
    let dyTotal = -16.0 * scale
    for step in stride(from: depthSteps, through: 1, by: -1) {
        let t = CGFloat(step) / CGFloat(depthSteps)
        let ox = dxTotal * t
        let oy = dyTotal * t
        // Side wall shading: crisp cool-slate relief matching LenSMC
        let shade = 0.24 + (1.0 - t) * 0.12
        ctx.saveGState()
        ctx.translateBy(x: ox, y: oy)
        ctx.setFillColor(CGColor(colorSpace: cs, components: [shade, shade + 0.01, shade + 0.025, 1.0])!)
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

    // Brushed metallic silver gradient (bright white-silver top-right -> cool satin silver -> deeper steel lower-left, matching LenSMC)
    let metalColors = [
        CGColor(colorSpace: cs, components: [252.0/255.0, 253.0/255.0, 255.0/255.0, 1.0])!,
        CGColor(colorSpace: cs, components: [224.0/255.0, 227.0/255.0, 234.0/255.0, 1.0])!,
        CGColor(colorSpace: cs, components: [182.0/255.0, 186.0/255.0, 196.0/255.0, 1.0])!,
        CGColor(colorSpace: cs, components: [134.0/255.0, 138.0/255.0, 148.0/255.0, 1.0])!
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
