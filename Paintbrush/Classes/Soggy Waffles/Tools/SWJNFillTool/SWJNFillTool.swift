//
//  SWJNFillTool.swift
//  Paintbrush
//
//  Paint bucket: floods the clicked area with the current color (option uses
//  the background color).
//

import Cocoa

@objcMembers class SWJNFillTool : SWJNTool {
    /// How far (0 to 255, per channel) a pixel may be from the clicked one and
    /// still be filled. Enough to swallow soft edges from text and the airbrush.
    private static let tolerance: Int32 = 32

    override func performDraw(from point: CGPoint,
                              on mainBitmap: NSBitmapImageRep, and bufferBitmap: NSBitmapImageRep,
                              for mouseEvent: SWJNMouseEvent) -> NSBezierPath? {
        guard mouseEvent == .down else { return nil }

        let width = mainBitmap.pixelsWide, height = mainBitmap.pixelsHigh
        let x = point.x.int
        // The view is flipped, the bitmap data is not
        let row = height - point.y.int - 1
        guard x >= 0, row >= 0, x < width, row < height,
              let color = premultipliedBytes(flags.contains(.option) ? backgroundColor : foregroundColor),
              let pixels = mainBitmap.bitmapData else {
            return nil
        }

        // Clicking an area that already has this color does nothing
        let seed = pixels + row * mainBitmap.bytesPerRow + x * 4
        if (0..<4).allSatisfy({ seed[$0] == color[$0] }) { return nil }

        document.handleUndo(withImageData: nil, frame: .zero)

        var fx: Int32 = 0, fy: Int32 = 0, fw: Int32 = 0, fh: Int32 = 0
        // Read again: restoring the undo snapshot draws into the bitmap
        guard let data = mainBitmap.bitmapData,
              SWJNFloodFill(data, mainBitmap.bytesPerRow, Int32(width), Int32(height),
                            Int32(x), Int32(row), color, Self.tolerance, &fx, &fy, &fw, &fh) != 0 else {
            return nil
        }

        // Back to view coordinates for the redraw
        redrawRect = NSRect(x: CGFloat(fx), y: CGFloat(height - Int(fy + fh)),
                            width: CGFloat(fw), height: CGFloat(fh))
        savedRect = .zero
        return nil
    }

    /// `color` as premultiplied 8 bit RGBA, matching the canvas bitmaps.
    private func premultipliedBytes(_ color: NSColor) -> [UInt8]? {
        guard let rgb = color.usingColorSpace(.deviceRGB) else { return nil }
        let alpha = rgb.alphaComponent
        func byte(_ value: CGFloat) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
        return [byte(rgb.redComponent * alpha), byte(rgb.greenComponent * alpha),
                byte(rgb.blueComponent * alpha), byte(alpha)]
    }

    nonisolated override var description: String {
        "Fill"
    }
}
