import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
let matrix = [
    "011111",
    "110000",
    "110000",
    "011110",
    "000011",
    "000011",
    "111110"
]
let bayer = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
let paper = NSColor(srgbRed: 0.96, green: 0.97, blue: 0.99, alpha: 1)
let navy = NSColor(srgbRed: 0.08, green: 0.10, blue: 0.19, alpha: 1)
let teal = NSColor(srgbRed: 0.11, green: 0.72, blue: 0.65, alpha: 1)
let ember = NSColor(srgbRed: 0.86, green: 0.30, blue: 0.08, alpha: 1)

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                             bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                             colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
            fatalError("Could not allocate the icon bitmap.")
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(pixels) / 128, y: CGFloat(pixels) / 128)
        context.cgContext.clear(CGRect(x: 0, y: 0, width: 128, height: 128))
        paper.setFill()
        NSBezierPath(roundedRect: NSRect(x: 10, y: 10, width: 108, height: 108), xRadius: 24, yRadius: 24).fill()
        navy.setFill()
        NSBezierPath(roundedRect: NSRect(x: 24, y: 24, width: 80, height: 80), xRadius: 13, yRadius: 13).fill()
        teal.setFill()
        for row in 0..<4 {
            for column in 0..<16 where bayer[row][column % 4] < 9 - column / 2 {
                NSRect(x: 32 + column * 4, y: 29 + row * 4, width: 4, height: 4).fill()
            }
        }
        paper.setFill()
        for (row, line) in matrix.enumerated() {
            for (column, pixel) in line.enumerated() where pixel == "1" {
                NSRect(x: 46 + column * 6, y: 88 - row * 6, width: 6, height: 6).fill()
            }
        }
        ember.setFill()
        NSRect(x: 91, y: 89, width: 6, height: 6).fill()
        NSGraphicsContext.restoreGraphicsState()
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            fatalError("Could not encode the icon bitmap.")
        }
        let suffix = scale == 2 ? "@2x" : ""
        try png.write(to: directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
