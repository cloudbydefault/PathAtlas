#!/usr/bin/env swift
import AppKit
import Foundation

let args = CommandLine.arguments
guard args.count == 3 else {
    fputs("Usage: FlattenAppIcon.swift <source.png> <output.png>\n", stderr)
    exit(1)
}
let src = URL(fileURLWithPath: args[1])
let dst = URL(fileURLWithPath: args[2])

guard let image = NSImage(contentsOf: src),
      let rep = image.representations.first as? NSBitmapImageRep ?? image
    .representations
    .compactMap({ $0 as? NSBitmapImageRep })
    .max(by: { $0.pixelsWide < $1.pixelsWide }) else {
    fputs("Could not load source image\n", stderr)
    exit(1)
}

let w = rep.pixelsWide
let h = rep.pixelsHigh
guard w > 0, h > 0 else { exit(1) }

func sampleBackgroundColor() -> NSColor {
    let points = [
        (0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1),
        (w / 2, 0), (w / 2, h - 1)
    ]
    var samples: [(CGFloat, CGFloat, CGFloat)] = []
    for (x, y) in points {
        guard let c = rep.colorAt(x: x, y: y) else { continue }
        guard c.alphaComponent > 0.78 else { continue }
        samples.append((c.redComponent, c.greenComponent, c.blueComponent))
    }
    if samples.isEmpty {
        return NSColor(calibratedRed: 20 / 255, green: 46 / 255, blue: 95 / 255, alpha: 1)
    }
    let r = samples.map(\.0).reduce(0, +) / CGFloat(samples.count)
    let g = samples.map(\.1).reduce(0, +) / CGFloat(samples.count)
    let b = samples.map(\.2).reduce(0, +) / CGFloat(samples.count)
    return NSColor(calibratedRed: r, green: g, blue: b, alpha: 1)
}

let flat = NSImage(size: NSSize(width: w, height: h))
flat.lockFocus()
sampleBackgroundColor().setFill()
NSBezierPath(rect: NSRect(x: 0, y: 0, width: w, height: h)).fill()
image.draw(
    in: NSRect(x: 0, y: 0, width: w, height: h),
    from: NSRect(x: 0, y: 0, width: image.size.width, height: image.size.height),
    operation: .sourceOver,
    fraction: 1
)
flat.unlockFocus()

guard let tiff = flat.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff) else {
    fputs("Failed to encode flattened PNG\n", stderr)
    exit(1)
}
bitmap.hasAlpha = false
guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode flattened PNG\n", stderr)
    exit(1)
}
do {
    try png.write(to: dst)
} catch {
    fputs("Write failed: \(error)\n", stderr)
    exit(1)
}