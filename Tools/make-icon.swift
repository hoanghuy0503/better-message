// Draws the app icon: two speech bubbles that together look like the letter B.
//
//   swift Tools/make-icon.swift
//
// Writes App/AppIcon.icns. An original drawing, free to use under the same license as the code.

import AppKit

/// Draws on a canvas of 1024 by 1024 points, whatever the size in pixels. Origin at the top left.
func draw(pixels: Int) -> NSBitmapImageRep {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!.retagging(with: .sRGB)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let context = NSGraphicsContext.current!.cgContext
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: -scale)
    context.translateBy(x: 0, y: -1024)

    // The usual shape and place of a macOS icon, with its shadow.
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 24 * scale, color: color(0x000000, 0.3))
    context.addPath(tile)
    context.setFillColor(color(0xF0562F))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(tile)
    context.clip()
    let gradient = CGGradient(colorsSpace: nil, colors: [color(0xFFA14A), color(0xEB4A2C)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    context.restoreGState()

    // Both bubbles share a straight left side, the stem of the B.
    let top = bubble(CGRect(x: 310, y: 258, width: 366, height: 226), hasTail: false)
    let bottom = bubble(CGRect(x: 310, y: 504, width: 424, height: 242), hasTail: true)
    context.addPath(top)
    context.addPath(bottom)
    context.setFillColor(color(0xFFFFFF))
    context.fillPath()

    // Lines of text, and the holes of the B.
    for (y, length) in [(347.0, 176.0), (601.0, 224.0)] {
        let line = CGRect(x: 398, y: y, width: length, height: 48)
        context.addPath(CGPath(roundedRect: line, cornerWidth: 24, cornerHeight: 24, transform: nil))
    }
    context.setFillColor(color(0xF2622F))
    context.fillPath()
    return bitmap
}

func bubble(_ box: CGRect, hasTail: Bool) -> CGPath {
    let path = CGMutablePath()
    let stemRadius: CGFloat = 44, radius = box.height / 2
    path.move(to: CGPoint(x: box.minX, y: box.midY))
    path.addArc(tangent1End: CGPoint(x: box.minX, y: box.minY), tangent2End: CGPoint(x: box.midX, y: box.minY), radius: stemRadius)
    path.addArc(tangent1End: CGPoint(x: box.maxX, y: box.minY), tangent2End: CGPoint(x: box.maxX, y: box.midY), radius: radius)
    path.addArc(tangent1End: CGPoint(x: box.maxX, y: box.maxY), tangent2End: CGPoint(x: box.midX, y: box.maxY), radius: radius)
    if hasTail {
        path.addLine(to: CGPoint(x: box.minX + 104, y: box.maxY))
        path.addQuadCurve(to: CGPoint(x: box.minX, y: box.maxY + 52), control: CGPoint(x: box.minX + 62, y: box.maxY + 44))
        path.addLine(to: CGPoint(x: box.minX, y: box.midY))
    } else {
        path.addArc(tangent1End: CGPoint(x: box.minX, y: box.maxY), tangent2End: CGPoint(x: box.minX, y: box.midY), radius: stemRadius)
    }
    path.closeSubpath()
    return path
}

func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha
    )
}

let app = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../App").standardized
let iconset = FileManager.default.temporaryDirectory.appending(path: "AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [32, 128, 256, 512] {
    // No pictures of 16 or 32 pixels: macOS 27 puts those on a gray plate, but not what it scales down
    // itself.
    for (scale, suffix) in [(1, ""), (2, "@2x")] where size * scale > 32 {
        let png = draw(pixels: size * scale).representation(using: .png, properties: [:])!
        try png.write(to: iconset.appending(path: "icon_\(size)x\(size)\(suffix).png"))
    }
}
let iconutil = try Process.run(
    URL(filePath: "/usr/bin/iconutil"),
    arguments: ["--convert", "icns", "--output", app.appending(path: "AppIcon.icns").path, iconset.path]
)
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
