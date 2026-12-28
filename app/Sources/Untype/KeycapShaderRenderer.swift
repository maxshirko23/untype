import AppKit
import CoreGraphics
import Foundation

/// Exact CPU port of design/shaders/black-c-sculpted.glsl, cached as @2x NSImage per geometry.
enum KeycapShaderRenderer {
    private static var cache: [String: NSImage] = [:]

    static func image(width: CGFloat, height: CGFloat, radius: CGFloat = 12, roll: CGFloat = 9.5, position: CGFloat = 0) -> NSImage {
        let key = "\(Int(width * 10))x\(Int(height * 10))_\(Int(radius * 10))_\(Int(position * 10))"
        if let hit = cache[key] { return hit }

        let scale: CGFloat = 2.0
        let pw = max(2, Int(round(width * scale)))
        let ph = max(2, Int(round(height * scale)))
        var pixels = [UInt8](repeating: 0, count: pw * ph * 4)

        let resX = Float(pw)
        let resY = Float(ph)
        let points = Float(height)
        let rad = Float(radius)
        let rl = Float(roll)
        let dish: Float = 0.72
        let tooth: Float = 0.50
        let pos = Float(position)

        // #252527 resin base
        let resinR: Float = 0.145
        let resinG: Float = 0.145
        let resinB: Float = 0.153

        @inline(__always) func clampf(_ v: Float, _ lo: Float, _ hi: Float) -> Float {
            min(hi, max(lo, v))
        }
        @inline(__always) func smoothstep(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
            let t = clampf((x - e0) / (e1 - e0), 0, 1)
            return t * t * (3 - 2 * t)
        }
        @inline(__always) func G(_ x: Float, _ w: Float) -> Float {
            let r = x / w
            return exp(-(r * r))
        }
        @inline(__always) func fract(_ v: Float) -> Float { v - floor(v) }
        @inline(__always) func salt(_ x: Float, _ y: Float) -> Float {
            var fx = fract(x * 0.1397)
            var fy = fract(y * 0.1023)
            var fz = fract(x * 0.1569)
            let d = fx * (fy + 31.32) + fy * (fx + 31.32) + fz * (fz + 31.32)
            fx += d; fy += d; fz += d
            return fract((fx + fz) * fy) - 0.5
        }
        @inline(__always) func sdf(_ px: Float, _ py: Float, _ bx: Float, _ by: Float, _ r: Float) -> Float {
            let qx = abs(px) - bx + r
            let qy = abs(py) - by + r
            let mx = max(qx, 0)
            let my = max(qy, 0)
            return r - sqrt(mx * mx + my * my) - min(max(qx, qy), 0)
        }
        @inline(__always) func gradAt(_ px: Float, _ py: Float, _ bx: Float, _ by: Float, _ r: Float) -> (Float, Float) {
            let qx = abs(px) - bx + r
            let qy = abs(py) - by + r
            var fx = max(qx, 0.0001)
            var fy = max(qy, 0.0001)
            if max(qx, qy) < 0.001 {
                if qx > qy { fx = 1; fy = 0 } else { fx = 0; fy = 1 }
            }
            let len = sqrt(fx * fx + fy * fy)
            let sx: Float = px < 0 ? -1 : 1
            let sy: Float = py < 0 ? -1 : 1
            return ((fx / len) * sx, (fy / len) * sy)
        }

        let bx = 0.5 * resX * points / resY
        let by = 0.5 * points
        let innerX = bx - rl
        let innerY = by - rl * 0.96
        let corner = 6.0 * (1 - dish) + (rad * 0.785) * dish

        let lx0 = -0.46 + 0.12 * pos
        let ly0: Float = 0.96
        let lLen = sqrt(lx0 * lx0 + ly0 * ly0)
        let Lx = lx0 / lLen
        let Ly = ly0 / lLen

        let kLen = sqrt(Lx * Lx + Ly * Ly + 0.98 * 0.98)
        let kx = Lx / kLen, ky = Ly / kLen, kz = 0.98 / kLen

        let hx0 = kx, hy0 = ky, hz0 = kz + 1.0
        let hLen = sqrt(hx0 * hx0 + hy0 * hy0 + hz0 * hz0)
        let hx = hx0 / hLen, hy = hy0 / hLen, hz = hz0 / hLen

        let fLen: Float = sqrt(0.85 * 0.85 + 0.24 * 0.24 + 0.68 * 0.68)
        let flx: Float = 0.85 / fLen, fly: Float = -0.24 / fLen, flz: Float = 0.68 / fLen

        for y in 0..<ph {
            // Flip Y so top-left light matches macOS coordinate system
            let uvY = Float(ph - 1 - y) / resY
            let ay = (uvY - 0.5) * 2.0
            let py = by * ay
            for x in 0..<pw {
                let uvX = Float(x) / resX
                let ax = (uvX - 0.5) * 2.0
                let px = bx * ax

                let d = sdf(px, py, bx, by, rad)
                let alpha = smoothstep(0.0, 1.0, d)
                if alpha <= 0.001 { continue }

                let flex = (ax * ax) * (ay * ay)
                let locX = px * (1 + flex * dish * 0.063)
                let locY = py * (1 + flex * dish * 0.063)
                let inside = sdf(locX, locY, innerX, innerY, corner)
                let n = gradAt(locX, locY, innerX, innerY, corner)
                let no = gradAt(px, py, bx, by, rad)
                let f = clampf(d / max(d - inside, 0.1), 0, 1)

                let azx = locX / innerX
                let azy = locY / innerY
                let incidence = n.0 * Lx + n.1 * Ly
                let rc0 = 2.0 * abs(n.0 * n.1)
                let roundedCorner = rc0 * rc0
                let curvature = 1.0 - smoothstep(-0.62 * rl, rl * 0.35, inside)

                let ridgeX = n.0 * f + no.0 * (1 - f)
                let ridgeY = n.1 * f + no.1 * (1 - f)
                let baseSlopeMul = 0.065 + 0.28 * dish
                let rMul = 0.82 + 1.15 * pow(1 - f, 1.25)
                let slopeX = (-azx * 0.47 * baseSlopeMul) * (1 - curvature) + (ridgeX * rMul) * curvature
                let slopeY = (-azy * baseSlopeMul) * (1 - curvature) + (ridgeY * rMul) * curvature

                let nLen = sqrt(slopeX * slopeX + slopeY * slopeY + 1.0)
                let nx = slopeX / nLen, ny = slopeY / nLen, nz = 1.0 / nLen

                @inline(__always) func dot3(_ a: Float, _ b: Float, _ c: Float, _ d: Float, _ e: Float, _ f: Float) -> Float {
                    let p1: Float = a * d
                    let p2: Float = b * e
                    let p3: Float = c * f
                    return p1 + p2 + p3
                }
                let nDotK: Float = max(0.0, dot3(nx, ny, nz, kx, ky, kz))
                let nDotF: Float = max(0.0, dot3(nx, ny, nz, flx, fly, flz))
                let lambert: Float = 0.52 + 0.41 * nDotK + 0.098 * nDotF
                let nh: Float = max(0.0, dot3(nx, ny, nz, hx, hy, hz))
                let topLight: Float = 0.057 * pow(nh, 9.0) + 0.041 * pow(nh, 32.0)

                let body1: Float = topLight + 0.019 * (azx * azx + azy * azy) * dish
                let body2: Float = -0.026 * G(azy - 0.34, 0.55) * dish
                let body3: Float = 0.051 * G(inside - 1.1, 2.5) * (0.58 + 0.42 * incidence)
                let body4: Float = 0.024 * G(inside - 0.45, 0.62) * (0.56 + 0.44 * incidence)
                let bodyAdd: Float = body1 + body2 + body3 + body4

                let rLen: Float = max(0.0001, sqrt(ridgeX * ridgeX + ridgeY * ridgeY))
                let lobe: Float = 0.5 + 0.5 * ((ridgeX / rLen) * Lx + (ridgeY / rLen) * Ly)
                var sheen: Float = 0.045 + 0.118 * lobe + 0.032 * G(f - 0.68, 0.31)
                sheen += 0.059 * max(incidence, 0) * G(f - 0.41, 0.31)
                sheen += 0.10 * G(abs(ridgeX) - 0.64, 0.23) * lobe
                sheen *= 0.44 + 0.56 * smoothstep(0.035, 0.84, f)

                let mixT: Float = smoothstep(-rl * 0.37, 1.0, inside)
                var r: Float = sheen * (1 - mixT) + (resinR * lambert + bodyAdd) * mixT
                var g: Float = sheen * (1 - mixT) + (resinG * lambert + bodyAdd) * mixT
                var b: Float = sheen * (1 - mixT) + (resinB * lambert + bodyAdd) * mixT

                let noDotL: Float = no.0 * Lx + no.1 * Ly
                let e1: Float = G(inside - 0.18, 0.54) * (0.056 + 0.104 * lobe * lobe)
                let e2: Float = G(inside - 0.63, 1.89) * roundedCorner * 0.083 * lobe
                let e3: Float = -G(inside + 1.6, 0.95) * 0.023 + G(inside - 3.36, 3.84) * 0.011 * abs(azx)
                let e4: Float = G(d - 2.04, 1.15) * 0.028 * max(0, noDotL) + G(d - 1.12, 0.42) * (0.064 + 0.058 * noDotL)
                let extra: Float = e1 + e2 + e3 + e4

                r += extra; g += extra; b += extra

                let edgeT = smoothstep(0.1, 1.05, d)
                r = 0.014 * (1 - edgeT) + r * edgeT
                g = 0.014 * (1 - edgeT) + g * edgeT
                b = 0.014 * (1 - edgeT) + b * edgeT

                let grain = salt(floor(px * 1.84), floor(py * 1.84)) * 0.058
                    + salt(floor(px * 3.18), floor(py * 3.18)) * 0.036
                    + salt(Float(x), Float(y)) * 0.015
                let gAmt = grain * tooth * (0.41 + 0.55 * lambert)

                let idx = (y * pw + x) * 4
                pixels[idx + 0] = UInt8(clampf(r + gAmt, 0, 1) * 255)
                pixels[idx + 1] = UInt8(clampf(g + gAmt, 0, 1) * 255)
                pixels[idx + 2] = UInt8(clampf(b + gAmt, 0, 1) * 255)
                pixels[idx + 3] = UInt8(alpha * 255)
            }
        }

        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: pw,
            height: ph,
            bitsPerComponent: 8,
            bytesPerRow: pw * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let cg = ctx.makeImage() else {
            return NSImage(size: NSSize(width: width, height: height))
        }

        let nsImg = NSImage(cgImage: cg, size: NSSize(width: width, height: height))
        cache[key] = nsImg
        return nsImg
    }
}
