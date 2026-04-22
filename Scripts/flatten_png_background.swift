#!/usr/bin/env swift
import AppKit

let args = CommandLine.arguments
guard args.count >= 4 else {
    fputs("usage: flatten_png_background.swift <in.png> <out.png> <RRGGBB hex>\n", stderr)
    exit(1)
}
let inPath = args[1]
let outPath = args[2]
let hex = args[3].trimmingCharacters(in: CharacterSet(charactersIn: "#"))
guard hex.count == 6,
      let value = UInt32(hex, radix: 16)
else {
    fputs("bad hex color\n", stderr)
    exit(1)
}
let r = CGFloat((value >> 16) & 0xFF) / 255
let g = CGFloat((value >> 8) & 0xFF) / 255
let b = CGFloat(value & 0xFF) / 255

guard let img = NSImage(contentsOfFile: inPath) else {
    fputs("cannot read image\n", stderr)
    exit(1)
}
guard let rep = img.representations.first as? NSBitmapImageRep else {
    fputs("no bitmap rep\n", stderr)
    exit(1)
}
let w = rep.pixelsWide
let h = rep.pixelsHigh
guard let outRep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: w,
    pixelsHigh: h,
    bitsPerSample: 8,
    samplesPerPixel: 3,
    hasAlpha: false,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else { exit(1) }

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: outRep)
NSColor(red: r, green: g, blue: b, alpha: 1).setFill()
NSBezierPath(rect: NSRect(x: 0, y: 0, width: w, height: h)).fill()
img.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
NSGraphicsContext.restoreGraphicsState()

guard let data = outRep.representation(using: .png, properties: [:]) else { exit(1) }
try data.write(to: URL(fileURLWithPath: outPath))
