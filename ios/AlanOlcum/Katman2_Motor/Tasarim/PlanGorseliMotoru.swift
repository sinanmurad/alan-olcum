import AlanCekirdek
import CoreGraphics
import UIKit

/// KATMAN 2 · Kuşbakışı tasarım görseli (GPT vb.) → ölçülen plana oturtma.
/// Kullanıcı görselde sınır köşelerine (P1…Pn) dokunur; plan ↔ görsel eşlemesi `Homografi` ile kurulur.
/// Görsel plana göre düzeltilir (kuşbakışı, gerçek ölçek) ve Proje ekranında altlık olur.
enum PlanGorseliMotoru {
    static let dosyaAdi = "plan_gorseli.jpg"

    /// Plan noktası → görseldeki yer (0…1).
    static func esleme(_ k: OlcumKaydi) -> Homografi? {
        guard let g = k.planGorseli else { return nil }
        let e = Bolge.Eksen(sinir: k.sinir)
        let plan = k.sinir.map { e.plana($0.x, $0.z) }
        let uv: [Kesim.N2] = g.koseler.filter { $0.count == 2 }.map { ($0[0], $0[1]) }
        guard uv.count == plan.count else { return nil }
        return Homografi(plan, uv)
    }

    /// Fotoğraf yönünü düzeltip CGImage verir (PhotosPicker'dan gelen görseller dönük olabilir).
    static func dik(_ img: UIImage) -> CGImage? {
        if img.imageOrientation == .up, let c = img.cgImage { return c }
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        return UIGraphicsImageRenderer(size: img.size, format: f).image { _ in img.draw(at: .zero) }.cgImage
    }

    /// Kayıttaki görsel, planın sınır kutusuna kuşbakışı düzeltilmiş olarak (satır 0 = planın en büyük y'si).
    struct Duzeltilmis {
        let gorsel: CGImage
        let minx: Double, miny: Double, maxx: Double, maxy: Double
    }

    static func duzelt(_ k: OlcumKaydi, klasor: URL, enUzun: Int = 900) -> Duzeltilmis? {
        guard let g = k.planGorseli, let H = esleme(k),
              let ui = UIImage(contentsOfFile: klasor.appendingPathComponent(g.dosya).path), let img = dik(ui) else { return nil }
        let e = Bolge.Eksen(sinir: k.sinir)
        let s = k.sinir.map { e.plana($0.x, $0.z) }
        guard let x0 = s.map(\.x).min(), let x1 = s.map(\.x).max(), let y0 = s.map(\.y).min(), let y1 = s.map(\.y).max(),
              x1 > x0, y1 > y0 else { return nil }
        let olcek = Double(enUzun) / max(x1 - x0, y1 - y0)
        let W = max(1, Int((x1 - x0) * olcek)), Hh = max(1, Int((y1 - y0) * olcek))
        guard let kaynak = Pikseller(img) else { return nil }
        var hedef = [UInt8](repeating: 0, count: W * Hh * 4)
        for j in 0..<Hh {
            let y = y1 - (Double(j) + 0.5) / olcek
            for i in 0..<W {
                let x = x0 + (Double(i) + 0.5) / olcek
                guard let q = H.uygula((x, y)), q.x >= 0, q.x < 1, q.y >= 0, q.y < 1 else { continue }
                let si = (Int(q.y * Double(kaynak.h)) * kaynak.w + Int(q.x * Double(kaynak.w))) * 4
                let di = (j * W + i) * 4
                hedef[di] = kaynak.b[si]; hedef[di + 1] = kaynak.b[si + 1]; hedef[di + 2] = kaynak.b[si + 2]; hedef[di + 3] = 255
            }
        }
        guard let cikti = Pikseller.gorsel(hedef, w: W, h: Hh) else { return nil }
        return Duzeltilmis(gorsel: cikti, minx: x0, miny: y0, maxx: x1, maxy: y1)
    }

    /// RGBA8 piksel tamponu.
    struct Pikseller {
        let b: [UInt8]
        let w: Int, h: Int

        init?(_ img: CGImage) {
            let w = img.width, h = img.height
            guard w > 0, h > 0 else { return nil }
            self.w = w; self.h = h
            var t = [UInt8](repeating: 0, count: w * h * 4)
            let ok = t.withUnsafeMutableBytes { p -> Bool in
                guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                        space: CGColorSpaceCreateDeviceRGB(),
                                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
                c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
                return true
            }
            guard ok else { return nil }
            b = t
        }

        static func gorsel(_ t: [UInt8], w: Int, h: Int) -> CGImage? {
            var kopya = t
            return kopya.withUnsafeMutableBytes { p -> CGImage? in
                guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                        space: CGColorSpaceCreateDeviceRGB(),
                                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
                return c.makeImage()
            }
        }
    }
}
