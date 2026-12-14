import Cocoa
import CoreGraphics

enum SharpScalerIcon {
    /// Draws the exact 2-column geometric "SS" ribbon emblem (matching AppIcon / PrismUI v3 icon)
    /// as a crisp Retina template NSImage for the macOS Menu Bar.
    static func menuBarImage(size: CGFloat = 15.5) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            // Design grid is 552x536 centered in 1024x1024 -> map into padded rect
            let inset = rect.width * 0.11
            let targetW = rect.width - inset * 2.0
            let targetH = rect.height - inset * 2.0
            let scale = min(targetW / 552.0, targetH / 536.0)
            let ox = rect.minX + (rect.width - 552.0 * scale) * 0.5
            let oy = rect.minY + (rect.height - 536.0 * scale) * 0.5

            // Map from 1024-grid coordinates (x in 236..788, y in 244..780 top-down) to flipped-up CG coords
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(
                    x: ox + (x - 236.0) * scale,
                    y: oy + (780.0 - y) * scale
                )
            }

            let xL: CGFloat = 236.0
            let xR: CGFloat = 788.0
            let totalW: CGFloat = xR - xL // 552
            let seam: CGFloat = 26.0      // slightly wider seam at 17pt so cuts stay razor-crisp in Menu Bar

            let colW: CGFloat = (totalW - seam) * 0.5
            let c1L = xL
            let c1R = xL + colW
            let c2L = c1R + seam
            let c2R = xR

            let yMidTop: CGFloat = 406.0
            let yMidBot: CGFloat = 618.0
            let lobeRise: CGFloat = 40.0
            let lobeThick: CGFloat = 122.0
            let curveK: CGFloat = 0.60

            func addTopLobe(ax: CGFloat, bx: CGFloat) {
                let w = bx - ax
                let yRightBot = yMidTop - lobeRise
                let yTopRight = yRightBot - lobeThick
                let slope = -lobeRise / w
                let vx = ax
                let vy = yTopRight - slope * w
                let rX = w * 0.68
                let jx = ax + rX
                let jy = vy + slope * rX

                let path = CGMutablePath()
                path.move(to: p(ax, yMidTop))
                path.addCurve(
                    to: p(jx, jy),
                    control1: p(ax, yMidTop + curveK * (vy - yMidTop)),
                    control2: p(jx + curveK * (vx - jx), jy + curveK * (vy - jy))
                )
                path.addLine(to: p(bx, yTopRight))
                path.addLine(to: p(bx, yRightBot))
                path.addLine(to: p(ax, yMidTop))
                path.closeSubpath()
                ctx.addPath(path)
            }

            func addBottomLobe(ax: CGFloat, bx: CGFloat) {
                let w = bx - ax
                let yLeftTop = yMidBot + lobeRise
                let yBotLeft = yLeftTop + lobeThick
                let slope = -lobeRise / w
                let vx = bx
                let vy = yBotLeft + slope * w
                let rX = w * 0.68
                let jx = bx - rX
                let jy = vy - slope * rX

                let path = CGMutablePath()
                path.move(to: p(bx, yMidBot))
                path.addCurve(
                    to: p(jx, jy),
                    control1: p(bx, yMidBot + curveK * (vy - yMidBot)),
                    control2: p(jx + curveK * (vx - jx), jy + curveK * (vy - jy))
                )
                path.addLine(to: p(ax, yBotLeft))
                path.addLine(to: p(ax, yLeftTop))
                path.addLine(to: p(bx, yMidBot))
                path.closeSubpath()
                ctx.addPath(path)
            }

            // Middle continuous diagonal S-spine
            let gapV: CGFloat = 18.0 // crisp V-notch visibility at 17pt Menu Bar scale
            let yBarTopL = yMidTop + gapV
            let yBarBotR = yMidBot - gapV
            let barThick: CGFloat = 114.0
            let vRx = xR
            let vRy = yBarBotR - barThick
            let vLx = xL
            let vLy = yBarTopL + barThick
            let barSlope = (vRy - yBarTopL) / totalW
            let bendX: CGFloat = 156.0
            let bRx = xR - bendX
            let bRy = vRy - barSlope * bendX
            let bLx = xL + bendX
            let bLy = vLy + barSlope * bendX

            let midBar = CGMutablePath()
            midBar.move(to: p(xL, yBarTopL))
            midBar.addLine(to: p(bRx, bRy))
            midBar.addCurve(
                to: p(xR, yBarBotR),
                control1: p(bRx + curveK * (vRx - bRx), bRy + curveK * (vRy - bRy)),
                control2: p(xR, yBarBotR + curveK * (vRy - yBarBotR))
            )
            midBar.addLine(to: p(bLx, bLy))
            midBar.addCurve(
                to: p(xL, yBarTopL),
                control1: p(bLx + curveK * (vLx - bLx), bLy + curveK * (vLy - bLy)),
                control2: p(xL, yBarTopL + curveK * (vLy - yBarTopL))
            )
            midBar.closeSubpath()

            NSColor.black.setFill()
            addTopLobe(ax: c1L, bx: c1R)
            addTopLobe(ax: c2L, bx: c2R)
            ctx.addPath(midBar)
            addBottomLobe(ax: c1L, bx: c1R)
            addBottomLobe(ax: c2L, bx: c2R)
            ctx.fillPath()
            return true
        }
        img.isTemplate = true
        return img
    }
}
