// The app's icon, Dawn, drawn rather than exported: a glass disc with one line
// in it, over a sunrise. Three layers, so macOS can light, darken and tint it.
//
//   swift Icon/icon.swift AppIcon.iconset [AppIcon.icon]
//
// The iconset becomes the .icns. The second path gets the same icon as an Icon
// Composer document, which build.sh compiles with Xcode's actool, where there
// is one, for the Dock's Dark, Clear and Tinted styles.

import AppKit

let set = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "AppIcon.iconset")
let fm = FileManager.default
/// A dev build (build.sh) stands on plain yellow instead of the sunrise, so it
/// is never mistaken for the installed app.
let dev = ProcessInfo.processInfo.environment["SEARCH_DEV"] == "1"
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func col(_ h: Int, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat(h >> 16 & 255)/255, green: CGFloat(h >> 8 & 255)/255, blue: CGFloat(h & 255)/255, alpha: a) }
func grad(_ a: CGColor, _ b: CGColor) -> CGGradient { CGGradient(colorsSpace: rgb, colors: [a, b] as CFArray, locations: [0, 1])! }
func bitmap(_ px: Int, _ draw: (CGContext) -> Void) -> Data {
    let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x: 0, y: CGFloat(px)); c.scaleBy(x: CGFloat(px)/1024, y: -CGFloat(px)/1024); c.interpolationQuality = .high
    draw(c); return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}
func background(_ c: CGContext) {
    let all: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    if dev { c.setFillColor(col(0xFFCC33)); c.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024)); return }
    c.drawLinearGradient(grad(col(0xFFC9A6), col(0xA78BFF)), start: .zero, end: CGPoint(x: 0, y: 1024), options: all)
    for (x, y, r, h) in [(840.0, 123.0, 676.0, 0xFFE27A), (123.0, 922.0, 696.0, 0x4F93FF)] {
        let p = CGPoint(x: x, y: y); c.drawRadialGradient(grad(col(h), col(h, 0)), startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
    }
}
let disc = CGPath(ellipseIn: CGRect(x: 222, y: 222, width: 580, height: 580), transform: nil)
let line = CGPath(roundedRect: CGRect(x: 480, y: 344, width: 64, height: 336), cornerWidth: 32, cornerHeight: 32, transform: nil)
// Outside-only shadow, so the glass stays bright.
func shadow(_ c: CGContext, _ p: CGPath, _ s: CGFloat, y: CGFloat, blur: CGFloat, _ k: CGColor) {
    c.saveGState(); c.addRect(CGRect(x: -500, y: -500, width: 2024, height: 2024)); c.addPath(p); c.clip(using: .evenOdd)
    c.setShadow(offset: CGSize(width: 0, height: -y*s), blur: blur*s, color: k); c.setFillColor(col(0)); c.addPath(p); c.fillPath(); c.restoreGState()
}
func edge(_ c: CGContext, _ p: CGPath, _ w: CGFloat, _ a: CGFloat, _ b: CGFloat) {
    c.saveGState(); c.addPath(p); c.clip(); c.addPath(p); c.setLineWidth(w*2); c.replacePathWithStrokedPath(); c.clip()
    let r = p.boundingBox; c.drawLinearGradient(grad(col(0xFFFFFF, a), col(0xFFFFFF, b)), start: r.origin, end: CGPoint(x: r.minX, y: r.maxY), options: []); c.restoreGState()
}
func fill(_ c: CGContext, _ p: CGPath, _ a: CGColor, _ b: CGColor) {
    c.saveGState(); c.addPath(p); c.clip(); let r = p.boundingBox
    c.drawLinearGradient(grad(a, b), start: r.origin, end: CGPoint(x: r.minX, y: r.maxY), options: []); c.restoreGState()
}
func icon(_ px: Int) -> Data { bitmap(px) { c in
    let s = CGFloat(px)/1024*0.8047, plate = CGPath(roundedRect: CGRect(x: 0, y: 0, width: 1024, height: 1024), cornerWidth: 229, cornerHeight: 229, transform: nil)
    // Apple's grid: an 824 plate on 1024, on whole pixels. At small sizes macOS
    // frames a plate in grey unless its edges are clean, so no shadow there.
    let unit = 1024/CGFloat(px), inset = (100/unit).rounded()*unit, side = 1024 - 2*inset
    c.translateBy(x: inset, y: inset); c.scaleBy(x: side/1024, y: side/1024)
    if px > 64 { shadow(c, plate, s, y: 14, blur: 34, col(0, 0.22)) }
    c.saveGState(); c.addPath(plate); c.clip(); background(c); c.restoreGState()
    shadow(c, disc, s, y: 24, blur: 48, col(0x3B1E8A, 0.3))
    fill(c, disc, col(0xFFFFFF, 0.96), col(0xFFFFFF, 0.64)); edge(c, disc, 9, 1, 0.75)
    shadow(c, line, s, y: 12, blur: 20, col(0x3A1FA8, 0.36))
    fill(c, line, col(0x8B6BFF), col(0x5B35E6)); edge(c, line, 4, 0.6, 0.05)
} }
try fm.createDirectory(at: set, withIntermediateDirectories: true)
// No 16 or 32 pixel picture: macOS 26 frames those in grey whatever is in them,
// and draws them clean from the larger ones when they aren't there.
for (points, scale) in [(32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    try icon(points * scale).write(to: set.appendingPathComponent("icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
}
guard CommandLine.arguments.count > 2 else { exit(0) }
let doc = URL(fileURLWithPath: CommandLine.arguments[2]), assets = doc.appendingPathComponent("Assets"); try? fm.removeItem(at: doc); try fm.createDirectory(at: assets, withIntermediateDirectories: true)
try bitmap(1024, background).write(to: assets.appendingPathComponent("background.png"))
func svg(_ s: String) -> Data { Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"1024\" height=\"1024\" viewBox=\"0 0 1024 1024\">\(s)</svg>".utf8) }
try svg("<circle cx=\"512\" cy=\"512\" r=\"290\" fill=\"#FFFFFF\"/>").write(to: assets.appendingPathComponent("disc.svg"))
try svg("<rect x=\"480\" y=\"344\" width=\"64\" height=\"336\" rx=\"32\" fill=\"#6F4BF2\"/>").write(to: assets.appendingPathComponent("line.svg"))
let json = """
{
  "fill" : { "solid" : "srgb:0.65490,0.54510,1.00000,1.00000" },
  "fill-specializations" : [
    { "value" : { "solid" : "srgb:0.65490,0.54510,1.00000,1.00000" } },
    { "appearance" : "dark", "value" : { "solid" : "srgb:0.08000,0.06500,0.15000,1.00000" } }
  ],
  "groups" : [
    { "layers" : [ { "name" : "line", "image-name" : "line.svg", "glass" : true,
        "fill-specializations" : [
          { "value" : { "solid" : "srgb:0.43500,0.29400,0.94900,1.00000" } },
          { "appearance" : "dark", "value" : { "solid" : "srgb:0.82000,0.75000,1.00000,1.00000" } },
          { "appearance" : "tinted", "value" : { "solid" : "srgb:1.00000,1.00000,1.00000,1.00000" } } ] } ],
      "shadow" : { "kind" : "neutral", "opacity" : 0.5 }, "specular" : true, "translucency" : { "enabled" : false, "value" : 0.5 } },
    { "layers" : [ { "name" : "disc", "image-name" : "disc.svg", "glass" : true } ],
      "shadow" : { "kind" : "neutral", "opacity" : 0.5 }, "specular" : true, "translucency" : { "enabled" : true, "value" : 0.4 } },
    { "layers" : [ { "name" : "background", "image-name" : "background.png", "glass" : false,
        "opacity-specializations" : [ { "value" : 1 }, { "appearance" : "dark", "value" : 0.3 }, { "appearance" : "tinted", "value" : 0 } ] } ],
      "shadow" : { "kind" : "none", "opacity" : 0.5 }, "specular" : false, "translucency" : { "enabled" : false, "value" : 0.5 } }
  ],
  "supported-platforms" : { "squares" : [ "macOS" ] }
}
"""
try Data(json.utf8).write(to: doc.appendingPathComponent("icon.json"))
