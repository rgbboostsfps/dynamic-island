import CoreGraphics
import ImageIO
import SwiftUI

/// A small copy of the album picture and an accent color taken from it.
nonisolated struct Artwork: Equatable, Sendable {
    let image: CGImage
    let tint: Tint

    struct Tint: Equatable, Sendable {
        var hue, saturation, brightness: Double
        static let neutral = Tint(hue: 0, saturation: 0, brightness: 0.9)
        var color: Color { Color(hue: hue, saturation: saturation, brightness: brightness) }
    }

    init(image: CGImage, tint: Tint) {
        self.image = image
        self.tint = tint
    }

    init?(data: Data) {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 160,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        self.init(image: image, tint: Self.tint(of: image))
    }

    /// The strongest hue in the picture, made bright enough to read on black.
    static func tint(of image: CGImage) -> Tint {
        let side = 24
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return .neutral }

        // Twelve groups of similar hues, weighted by how colorful each pixel is.
        var groups = [(weight: Double, hue: Double, saturation: Double)](repeating: (0, 0, 0), count: 12)
        for start in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[start]) / 255, g = Double(pixels[start + 1]) / 255, b = Double(pixels[start + 2]) / 255
            let high = max(r, g, b), range = high - min(r, g, b)
            guard range > 0.08 else { continue }
            let sixth = high == r ? (g - b) / range : high == g ? 2 + (b - r) / range : 4 + (r - g) / range
            let hue = (sixth / 6 + 1).truncatingRemainder(dividingBy: 1)
            let group = min(Int(hue * 12), 11)
            groups[group].weight += range
            groups[group].hue += hue * range
            groups[group].saturation += range / high * range
        }
        guard let best = groups.max(by: { $0.weight < $1.weight }), best.weight > Double(side * side) * 0.01 else {
            return .neutral
        }
        return Tint(hue: best.hue / best.weight, saturation: min(best.saturation / best.weight, 0.75), brightness: 0.95)
    }
}
