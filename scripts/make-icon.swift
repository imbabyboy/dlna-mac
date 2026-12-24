// Renders an SVG into a macOS .iconset folder (all sizes, rendered from vector so each one is crisp).
// Usage: swift make-icon.swift <icon.svg> <out.iconset>   then: iconutil -c icns <out.iconset>
import AppKit

let args = CommandLine.arguments
guard args.count >= 3, let svg = NSImage(contentsOf: URL(fileURLWithPath: args[1])) else {
    FileHandle.standardError.write("usage: make-icon.swift <icon.svg> <out.iconset>\n".data(using: .utf8)!)
    exit(1)
}

func render(_ px: Int, to url: URL) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    svg.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let outDir = URL(fileURLWithPath: args[2])
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    render(base, to: outDir.appendingPathComponent("icon_\(base)x\(base).png"))
    render(base * 2, to: outDir.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
