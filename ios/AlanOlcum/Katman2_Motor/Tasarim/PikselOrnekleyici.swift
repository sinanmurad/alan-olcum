import AlanCekirdek
import CoreGraphics
import Foundation

/// Görseli küçültüp piksel rengini okur (0…1 RGB, 3×3 ortalama).
struct PikselOrnekleyici {
    let w: Int, h: Int
    let veri: [UInt8]

    init?(_ g: CGImage, enBoy: Int) {
        let o = min(1, Double(enBoy) / Double(max(g.width, g.height)))
        w = max(1, Int(Double(g.width) * o)); h = max(1, Int(Double(g.height) * o))
        var tampon = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &tampon, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.draw(g, in: CGRect(x: 0, y: 0, width: w, height: h))
        veri = tampon
    }

    func renk(u: Double, v: Double) -> Kumeleme.Renk {
        let x = min(w - 1, max(0, Int(u * Double(w)))), y = min(h - 1, max(0, Int(v * Double(h))))
        var t = Kumeleme.Renk.zero
        var n = 0.0
        for dy in -1...1 { for dx in -1...1 {
            let xx = min(w - 1, max(0, x + dx)), yy = min(h - 1, max(0, y + dy))
            let i = (yy * w + xx) * 4
            t += Kumeleme.Renk(Double(veri[i]), Double(veri[i + 1]), Double(veri[i + 2])) / 255
            n += 1
        } }
        return t / n
    }
}
