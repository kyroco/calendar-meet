import AppKit

// Draws the app icon, a video camera on a calendar page, as a 1024x1024 PNG.
// Usage: swift scripts/drawicon.swift out.png
let size: CGFloat = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
// Flip so y grows downward.
ctx.translateBy(x: 0, y: size); ctx.scaleBy(x: 1, y: -1)

let ink = CGColor(red: 0.13, green: 0.20, blue: 0.33, alpha: 1)
let paper = CGColor(red: 1, green: 1, blue: 1, alpha: 1)

func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat, _ color: CGColor) {
    ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.setFillColor(color); ctx.fillPath()
}

// macOS icon tile: 824 square, 100 margin, with a dark band across the top.
let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 20, color: CGColor(gray: 0, alpha: 0.25))
ctx.addPath(tile); ctx.setFillColor(paper); ctx.fillPath()
ctx.setShadow(offset: .zero, blur: 0, color: nil)
ctx.saveGState()
ctx.addPath(tile); ctx.clip()
ctx.setFillColor(ink); ctx.fill(CGRect(x: 100, y: 100, width: 824, height: 210))
ctx.restoreGState()

// Binder holes.
box(330, 175, 60, 60, 30, paper)
box(634, 175, 60, 60, 30, paper)

// Camera body and lens.
box(270, 450, 320, 270, 50, ink)
ctx.beginPath()
ctx.addLines(between: [CGPoint(x: 625, y: 555), CGPoint(x: 755, y: 465), CGPoint(x: 755, y: 705), CGPoint(x: 625, y: 615)])
ctx.closePath(); ctx.setFillColor(ink); ctx.fillPath()

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
