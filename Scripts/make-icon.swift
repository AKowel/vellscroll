#!/usr/bin/env swift
// Renders Vellscroll.icns from code — editable and versioned, not a binary blob.
//   swift Scripts/make-icon.swift
//
// Design: two arrows running opposite ways. One brass, one pale: the same
// gesture, two directions, which is the entire point of the app.

import AppKit
import CoreGraphics
import Foundation

let outputDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("Resources")
let iconset = outputDir.appendingPathComponent("Vellscroll.iconset")
try? FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func hex(_ v: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((v >> 16) & 0xFF) / 255,
            green: CGFloat((v >> 8) & 0xFF) / 255,
            blue: CGFloat(v & 0xFF) / 255, alpha: a)
}

func draw(size: CGFloat) -> CGImage? {
    guard let ctx = CGContext(data: nil, width: Int(size), height: Int(size),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    ctx.scaleBy(x: size / 1024, y: size / 1024)

    let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: plate, cornerWidth: 185, cornerHeight: 185, transform: nil))
    ctx.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                              colors: [hex(0x2E63A8), hex(0x14315C)] as CFArray,
                              locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: plate.maxY),
                           end: CGPoint(x: 0, y: plate.minY), options: [])
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: plate.insetBy(dx: 6, dy: 6),
                       cornerWidth: 180, cornerHeight: 180, transform: nil))
    ctx.setStrokeColor(hex(0xFFFFFF, 0.16))
    ctx.setLineWidth(6)
    ctx.strokePath()
    ctx.restoreGState()

    /// One arrow: a stem with a triangular head, pointing up or down.
    func arrow(centerX: CGFloat, up: Bool, color: CGColor) {
        let top: CGFloat = 700, bottom: CGFloat = 324
        let stemWidth: CGFloat = 46
        let headWidth: CGFloat = 132
        let headHeight: CGFloat = 150

        let tipY = up ? top : bottom
        let tailY = up ? bottom : top
        let headBaseY = up ? top - headHeight : bottom + headHeight

        ctx.setFillColor(color)
        // Stem
        ctx.fill(CGRect(x: centerX - stemWidth / 2,
                        y: min(tailY, headBaseY),
                        width: stemWidth,
                        height: abs(headBaseY - tailY)))
        // Head
        ctx.beginPath()
        ctx.move(to: CGPoint(x: centerX, y: tipY))
        ctx.addLine(to: CGPoint(x: centerX - headWidth / 2, y: headBaseY))
        ctx.addLine(to: CGPoint(x: centerX + headWidth / 2, y: headBaseY))
        ctx.closePath()
        ctx.fillPath()
    }

    arrow(centerX: 420, up: true,  color: hex(0xE0B25C))
    arrow(centerX: 604, up: false, color: hex(0xFFFFFF, 0.92))

    return ctx.makeImage()
}

func write(_ image: CGImage, to url: URL) {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)
    else { return }
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

let variants: [(String, CGFloat)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256),
    ("icon_256x256@2x", 512), ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for (name, size) in variants {
    guard let image = draw(size: size) else { print("failed at \(name)"); exit(1) }
    write(image, to: iconset.appendingPathComponent("\(name).png"))
}
if let big = draw(size: 1024) {
    write(big, to: outputDir.appendingPathComponent("icon-preview.png"))
}

let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path,
                  "-o", outputDir.appendingPathComponent("Vellscroll.icns").path]
try task.run(); task.waitUntilExit()
print(task.terminationStatus == 0 ? "wrote Resources/Vellscroll.icns" : "iconutil failed")
