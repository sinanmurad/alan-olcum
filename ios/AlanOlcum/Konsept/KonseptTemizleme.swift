import AlanCekirdek
import CoreGraphics
import Foundation

/// Konsept görselinden, sahaya konan yüksek objelerin (ağaç, saksı, çeşme…) bölgesini siler ve
/// çevresindeki zeminle doldurur. Böylece zemin katmanına "yayılmış ağaç" düşmez, metraj da onu
/// malzeme saymaz; objenin kendisi 3B modelle gösterilir. Maske objenin konseptte boyandığı yerdedir
/// (sahada taşınsa da orada kalır); sahada sonradan eklenen objeler konseptte olmadığı için maskelenmez.
enum KonseptTemizleme {
    /// Objenin kaba yarıçapı (maske için; biraz cömert).
    static func yaricap(_ o: OlcumKaydi.KayitliObje) -> Double {
        let grup = Kutuphane.oge(o.tur)?.grup
        if grup == String(localized: "Ağaç") { return max(0.4, o.boy * 0.4) }
        return max(0.2, o.boy * 0.5)
    }

    static func boyaliYer(_ o: OlcumKaydi.KayitliObje) -> Nokta? {
        guard let k = o.konseptKonumu else { return Nokta(o.x, o.y, o.z) }
        return k.count == 3 ? Nokta(k[0], k[1], k[2]) : nil
    }

    static func temiz(_ g: CGImage, kamera: FotoKamerasi, objeler: [OlcumKaydi.KayitliObje], enBoy: Int = 1600) -> CGImage {
        let bolgeler = objeler.compactMap { o -> ObjeMaskesi.Bolge? in
            guard let taban = boyaliYer(o) else { return nil }
            return ObjeMaskesi.bolge(kamera: kamera, taban: taban, boy: o.boy, yaricap: yaricap(o))
        }
        guard !bolgeler.isEmpty else { return g }
        let o = min(1, Double(enBoy) / Double(max(g.width, g.height)))
        let w = max(1, Int(Double(g.width) * o)), h = max(1, Int(Double(g.height) * o))
        var tampon = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &tampon, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return g }
        ctx.interpolationQuality = .high
        ctx.draw(g, in: CGRect(x: 0, y: 0, width: w, height: h))
        // Tampon satırları yukarıdan aşağı (v aşağı) dizilir.
        var maske = [Bool](repeating: false, count: w * h)
        for b in bolgeler {
            let x0 = Int(b.u0 * Double(w)), x1 = min(w, Int((b.u1 * Double(w)).rounded(.up)))
            let y0 = Int(b.v0 * Double(h)), y1 = min(h, Int((b.v1 * Double(h)).rounded(.up)))
            guard x1 > x0, y1 > y0 else { continue }
            for y in y0..<y1 { for x in x0..<x1 { maske[y * w + x] = true } }
        }
        var p = [Float](repeating: 0, count: w * h * 3)
        for i in 0..<(w * h) { for j in 0..<3 { p[i * 3 + j] = Float(tampon[i * 4 + j]) / 255 } }
        Dolgu.doldur(&p, w: w, h: h, kanal: 3, maske: maske)
        for i in 0..<(w * h) where maske[i] {
            for j in 0..<3 { tampon[i * 4 + j] = UInt8(max(0, min(255, (p[i * 3 + j] * 255).rounded()))) }
        }
        guard let ctx2 = CGContext(data: &tampon, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                   space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let sonuc = ctx2.makeImage() else { return g }
        return sonuc
    }
}
