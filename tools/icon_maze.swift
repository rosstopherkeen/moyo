#!/usr/bin/env swift
// Draws the app icon's layers from a real Gray-Scott "Mazes" pattern
// (feed 0.029, kill 0.057, the same chemistry as Moyo's Reaction Waves layer A).
// Writes Icon/AppIcon.icon/Assets/maze.png (the pattern) and glow.png (a wider,
// softer copy for the back layer), white on transparent, 1024 x 1024.
// Usage: swiftc -O tools/icon_maze.swift -o /tmp/icon_maze && /tmp/icon_maze [seed] [grid]
// Then tools/make_icon.sh and tools/icon_review.sh.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
var seed = UInt64(args.count > 1 ? Int(args[1]) ?? 7 : 7)
let n = args.count > 2 ? Int(args[2]) ?? 56 : 56   // grid cells across: fewer cells, wider bands
let steps = 12_000
let feed: Float = 0.029, kill: Float = 0.057, du: Float = 0.2097, dv: Float = 0.105, dt: Float = 0.8

// Small deterministic random generator, so a seed always gives the same icon.
func rnd() -> Float {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return Float(seed >> 40) / Float(1 << 24)
}

var u = [Float](repeating: 1, count: n * n)
var v = [Float](repeating: 0, count: n * n)
for _ in 0..<10 {   // a few seed spots
    let cx = Int(rnd() * Float(n)), cy = Int(rnd() * Float(n))
    for dy in -2...2 { for dx in -2...2 {
        let i = ((cy + dy + n) % n) * n + (cx + dx + n) % n
        u[i] = 0.5; v[i] = 0.25 + rnd() * 0.1
    }}
}
var u2 = u, v2 = v
for _ in 0..<steps {
    for y in 0..<n {
        let ym = ((y - 1 + n) % n) * n, yp = ((y + 1) % n) * n, yc = y * n
        for x in 0..<n {
            let xm = (x - 1 + n) % n, xp = (x + 1) % n, i = yc + x
            let lu = u[ym + x] + u[yp + x] + u[yc + xm] + u[yc + xp] - 4 * u[i]
            let lv = v[ym + x] + v[yp + x] + v[yc + xm] + v[yc + xp] - 4 * v[i]
            let uvv = u[i] * v[i] * v[i]
            u2[i] = min(max(u[i] + dt * (du * lu - uvv + feed * (1 - u[i])), 0), 1)
            v2[i] = min(max(v[i] + dt * (dv * lv + uvv - (feed + kill) * v[i]), 0), 1)
        }
    }
    swap(&u, &u2); swap(&v, &v2)
}

// Smooth (bicubic) sample of V, wrapping at the edges, so the contours come out round.
func cubic(_ a: Float, _ b: Float, _ c: Float, _ d: Float, _ t: Float) -> Float {
    let t2 = t * t, t3 = t2 * t
    return 0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3)
}
func vAt(_ fx: Float, _ fy: Float) -> Float {
    let x0 = Int(floor(fx)), y0 = Int(floor(fy)), tx = fx - floor(fx), ty = fy - floor(fy)
    func g(_ x: Int, _ y: Int) -> Float { v[((y % n + n) % n) * n + (x % n + n) % n] }
    var col = [Float](repeating: 0, count: 4)
    for j in 0..<4 {
        col[j] = cubic(g(x0 - 1, y0 - 1 + j), g(x0, y0 - 1 + j), g(x0 + 1, y0 - 1 + j), g(x0 + 2, y0 - 1 + j), tx)
    }
    return cubic(col[0], col[1], col[2], col[3], ty)
}

func write(_ name: String, threshold: Float, softness: Float) {
    let size = 1024
    var pixels = [UInt8](repeating: 0, count: size * size * 4)
    let scale = Float(n) / Float(size)
    for py in 0..<size { for px in 0..<size {
        let value = vAt(Float(px) * scale, Float(py) * scale)
        let t = min(max((value - (threshold - softness)) / (2 * softness), 0), 1)
        let a = UInt8(t * t * (3 - 2 * t) * 255)
        let i = (py * size + px) * 4
        pixels[i] = a; pixels[i + 1] = a; pixels[i + 2] = a; pixels[i + 3] = a   // premultiplied white
    }}
    let ctx = CGContext(data: &pixels, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let url = URL(fileURLWithPath: "Icon/AppIcon.icon/Assets/\(name)")
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    print("wrote \(url.path)")
}

write("maze.png", threshold: 0.22, softness: 0.01)
write("glow.png", threshold: 0.12, softness: 0.04)
