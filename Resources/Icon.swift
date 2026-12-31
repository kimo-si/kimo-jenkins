import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
guard let logo = NSImage(contentsOfFile: CommandLine.arguments[2]) else { fatalError("无法读取 Jenkins 图标") }
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0),
            let context = NSGraphicsContext(bitmapImageRep: bitmap)
        else { exit(1) }
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        context.cgContext.scaleBy(x: CGFloat(pixels) / 512, y: CGFloat(pixels) / 512)
        let tile = NSBezierPath(
            roundedRect: NSRect(x: 40, y: 40, width: 432, height: 432), xRadius: 100, yRadius: 100)
        NSGradient(starting: NSColor(white: 0.93, alpha: 1), ending: .white)?.draw(in: tile, angle: 90)
        let height: CGFloat = 384
        let width = height * logo.size.width / logo.size.height
        logo.draw(in: NSRect(x: (512 - width) / 2, y: (512 - height) / 2, width: width, height: height))
        let filename = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])?.write(to: folder.appending(path: filename))
        NSGraphicsContext.current = nil
    }
}
