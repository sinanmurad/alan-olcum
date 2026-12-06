import CoreGraphics
import Foundation
import UIKit

/// Zemin malzemesi kataloğu. Dokular CC0 (Poly Haven, ambientCG); karo/plak dokuları seçilen ebatta
/// telefonda üretilir: 60×60 seçersen derzler gerçekten 60 cm arayla çıkar.
struct Malzeme: Identifiable {
    enum Grup: String, CaseIterable, Identifiable {
        case karo = "Karo ve plak"
        case tas = "Taş döşeme"
        case cim = "Çim ve bitki"
        case cakil = "Çakıl ve kum"
        case ahsap = "Ahşap"
        case beton = "Beton"
        var id: String { rawValue }
        var ad: String { String(localized: String.LocalizationValue(rawValue)) }
    }

    struct Renk {
        let ad: String
        let ton: (Double, Double, Double)   // çarpan (1 = dokunun kendi rengi)
    }

    struct Karo {
        let ebatlar: [[Double]]            // cm [en, boy]
        let derzMm: Double
        let derzTon: Double                 // 0 siyah … 1 beyaz
        let sasirtmali: Bool                // ahşap görünümlü: sıralar yarım kaydırılır
    }

    let id: String
    let ad: String
    let grup: Grup
    let doku: String                        // paket içindeki .jpg adı
    let aralik: Double                      // dokunun bir kopyası kaç metre (karo değilse)
    var karo: Karo? = nil
    var renkler: [Renk] = [Renk(ad: String(localized: "Doğal"), ton: (1, 1, 1))]

    func renk(_ ad: String?) -> Renk { renkler.first { $0.ad == ad } ?? renkler[0] }
    func ebat(_ cm: [Double]?) -> [Double] { cm ?? karo?.ebatlar.first ?? [] }

    /// Teklif ve listelerde görünen tam ad: "Porselen karo 60×60 · Açık gri".
    func tamAd(ebat: [Double]?, renk: String?) -> String {
        var s = ad
        if karo != nil { let e = self.ebat(ebat); if e.count == 2 { s += " \(Int(e[0]))×\(Int(e[1]))" } }
        let r = self.renk(renk)
        if renkler.count > 1 { s += " · " + r.ad }
        return s
    }
}

struct Bordur: Identifiable {
    let id: String
    let ad: String
    let genislik: Double    // m
    let yukseklik: Double   // zeminden yükselen kısım (m)
    let renk: (Double, Double, Double)
    let isik: Bool
}

enum Malzemeler {
    private static let porselenRenk: [Malzeme.Renk] = [
        .init(ad: String(localized: "Açık gri"), ton: (1.55, 1.55, 1.55)),
        .init(ad: String(localized: "Antrasit"), ton: (0.62, 0.62, 0.65)),
        .init(ad: String(localized: "Bej"), ton: (1.75, 1.55, 1.25)),
        .init(ad: String(localized: "Beyaz"), ton: (2.05, 2.05, 2.0)),
        .init(ad: String(localized: "Kum rengi"), ton: (1.6, 1.4, 1.05)),
        .init(ad: String(localized: "Orta gri"), ton: (1.05, 1.05, 1.07)),
    ]

    static let hepsi: [Malzeme] = [
        .init(id: "porselen", ad: String(localized: "Porselen karo"), grup: .karo, doku: "beton", aralik: 2,
              karo: .init(ebatlar: [[60, 60], [60, 120], [80, 80], [100, 100], [45, 45], [40, 40], [30, 60], [30, 30], [120, 120]],
                          derzMm: 3, derzTon: 0.45, sasirtmali: false),
              renkler: porselenRenk),
        .init(id: "dogal_tas", ad: String(localized: "Doğal taş plak (traverten)"), grup: .karo, doku: "bej_taban", aralik: 2,
              karo: .init(ebatlar: [[40, 60], [60, 60], [30, 60], [40, 40]], derzMm: 5, derzTon: 0.6, sasirtmali: true),
              renkler: [.init(ad: String(localized: "Traverten"), ton: (1.15, 1.08, 0.98)),
                        .init(ad: String(localized: "Açık"), ton: (1.35, 1.3, 1.22)),
                        .init(ad: String(localized: "Gri"), ton: (0.95, 0.97, 1.0))]),
        .init(id: "ahsap_porselen", ad: String(localized: "Ahşap görünümlü porselen"), grup: .karo, doku: "deck_mese", aralik: 1,
              karo: .init(ebatlar: [[20, 120], [15, 90], [20, 160]], derzMm: 2, derzTon: 0.3, sasirtmali: true),
              renkler: [.init(ad: String(localized: "Meşe"), ton: (1, 1, 1)),
                        .init(ad: String(localized: "Ceviz"), ton: (0.7, 0.6, 0.52)),
                        .init(ad: String(localized: "Gri ahşap"), ton: (0.9, 0.95, 1.05))]),
        .init(id: "granit", ad: String(localized: "Granit plak (koyu)"), grup: .karo, doku: "granit", aralik: 2.4),
        .init(id: "traverten", ad: String(localized: "Traverten / mermer döşeme"), grup: .karo, doku: "traverten", aralik: 2),
        .init(id: "kilit_parke", ad: String(localized: "Kilit parke"), grup: .tas, doku: "kilit_parke", aralik: 1.1,
              renkler: [.init(ad: String(localized: "Kırmızı"), ton: (1, 1, 1)),
                        .init(ad: String(localized: "Gri"), ton: (0.75, 0.82, 0.9))]),
        .init(id: "desenli_tas", ad: String(localized: "Arnavut / desenli taş"), grup: .tas, doku: "desenli_tas", aralik: 1),
        .init(id: "cim_rulo", ad: String(localized: "Rulo çim"), grup: .cim, doku: "cim_rulo", aralik: 2),
        .init(id: "cim_koyu", ad: String(localized: "Çim (koyu yeşil)"), grup: .cim, doku: "cim_koyu", aralik: 2),
        .init(id: "malc", ad: String(localized: "Malç / bitki yatağı"), grup: .cim, doku: "malc", aralik: 2),
        .init(id: "toprak", ad: String(localized: "Toprak (ekim alanı)"), grup: .cim, doku: "toprak", aralik: 2),
        .init(id: "dogal_zemin", ad: String(localized: "Doğal zemin (çim-toprak)"), grup: .cim, doku: "dogal_zemin", aralik: 2),
        .init(id: "beyaz_cakil", ad: String(localized: "Beyaz çakıl"), grup: .cakil, doku: "beyaz_cakil", aralik: 1),
        .init(id: "dere_tasi", ad: String(localized: "Dere taşı"), grup: .cakil, doku: "dere_tasi", aralik: 1),
        .init(id: "micir", ad: String(localized: "Mıcır"), grup: .cakil, doku: "micir", aralik: 1),
        .init(id: "kum", ad: String(localized: "Kum"), grup: .cakil, doku: "kum", aralik: 3),
        .init(id: "deck_mese", ad: String(localized: "Ahşap deck (meşe)"), grup: .ahsap, doku: "deck_mese", aralik: 1.2),
        .init(id: "deck_koyu", ad: String(localized: "Ahşap deck (koyu)"), grup: .ahsap, doku: "deck_koyu", aralik: 1),
        .init(id: "beton", ad: String(localized: "Beton"), grup: .beton, doku: "beton", aralik: 2,
              renkler: [.init(ad: String(localized: "Gri"), ton: (1.3, 1.3, 1.3)),
                        .init(ad: String(localized: "Brüt"), ton: (1, 1, 1)),
                        .init(ad: String(localized: "Açık"), ton: (1.7, 1.68, 1.62))]),
    ]

    static let bordurler: [Bordur] = [
        .init(id: "metal", ad: String(localized: "Metal bordür"), genislik: 0.02, yukseklik: 0.06, renk: (0.16, 0.16, 0.17), isik: false),
        .init(id: "beton", ad: String(localized: "Beton bordür"), genislik: 0.10, yukseklik: 0.08, renk: (0.72, 0.71, 0.68), isik: false),
        .init(id: "tas", ad: String(localized: "Granit bordür"), genislik: 0.08, yukseklik: 0.06, renk: (0.33, 0.33, 0.35), isik: false),
        .init(id: "led", ad: String(localized: "LED şeritli bordür"), genislik: 0.03, yukseklik: 0.05, renk: (1.0, 0.82, 0.5), isik: true),
    ]

    static func malzeme(_ id: String) -> Malzeme { hepsi.first { $0.id == id } ?? hepsi[0] }
    static func bordur(_ id: String?) -> Bordur? { id.flatMap { i in bordurler.first { $0.id == i } } }
}

/// Malzeme dokusu üretimi (önbellekli). Dönüş: görüntü + bir kopyasının plandaki boyu (u, v metre).
enum DokuUretici {
    private static var onbellek: [String: (CGImage, (Double, Double))] = [:]
    private static let kilit = NSLock()

    static func gorsel(_ m: Malzeme, ebat: [Double]?, renk: String?) -> (CGImage, (Double, Double))? {
        let e = m.ebat(ebat)
        let anahtar = "\(m.id)|\(e)|\(renk ?? "")"
        kilit.lock(); defer { kilit.unlock() }
        if let v = onbellek[anahtar] { return v }
        guard let taban = yukle(m.doku) else { return nil }
        let ton = m.renk(renk).ton
        let sonuc: (CGImage, (Double, Double))?
        if let k = m.karo, e.count == 2 {
            sonuc = karo(taban: taban, enM: e[0] / 100, boyM: e[1] / 100, k: k, ton: ton)
        } else {
            sonuc = tonla(taban, ton).map { ($0, (m.aralik, m.aralik)) }
        }
        if let sonuc { onbellek[anahtar] = sonuc }
        return sonuc
    }

    /// Düz renk dokusu (yan yüzler, bordür).
    static func duz(_ r: (Double, Double, Double)) -> CGImage? {
        let ctx = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        ctx?.setFillColor(CGColor(red: r.0, green: r.1, blue: r.2, alpha: 1))
        ctx?.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        return ctx?.makeImage()
    }

    /// Ekranda gösterim için ortalama renk.
    static func ortalamaRenk(_ m: Malzeme, renk: String?) -> UIColor {
        guard let (g, _) = gorsel(m, ebat: nil, renk: renk) else { return .gray }
        var p = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &p, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        ctx?.interpolationQuality = .medium
        ctx?.draw(g, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return UIColor(red: CGFloat(p[0]) / 255, green: CGFloat(p[1]) / 255, blue: CGFloat(p[2]) / 255, alpha: 1)
    }

    private static func yukle(_ ad: String) -> CGImage? {
        guard let u = Bundle.main.url(forResource: ad, withExtension: "jpg") else { return nil }
        return UIImage(contentsOfFile: u.path)?.cgImage
    }

    private static func baglam(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    }

    /// Renk çarpanı uygular (1'den büyük çarpan açar).
    private static func tonla(_ g: CGImage, _ t: (Double, Double, Double), boyut: Int = 1024) -> CGImage? {
        let w = min(boyut, g.width), h = min(boyut, g.height)
        guard let ctx = baglam(w, h) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(g, in: CGRect(x: 0, y: 0, width: w, height: h))
        if t == (1, 1, 1) { return ctx.makeImage() }
        guard let veri = ctx.data else { return nil }
        let p = veri.bindMemory(to: UInt8.self, capacity: w * h * 4)
        for i in 0..<(w * h) {
            p[i * 4] = UInt8(min(255, Double(p[i * 4]) * t.0))
            p[i * 4 + 1] = UInt8(min(255, Double(p[i * 4 + 1]) * t.1))
            p[i * 4 + 2] = UInt8(min(255, Double(p[i * 4 + 2]) * t.2))
        }
        return ctx.makeImage()
    }

    /// Seçilen ebatta karo dokusu: her karo tabandan farklı bir parça (doğal ton farkı), araya derz.
    private static func karo(taban: CGImage, enM: Double, boyM: Double, k: Malzeme.Karo, ton: (Double, Double, Double)) -> (CGImage, (Double, Double))? {
        guard enM > 0.02, boyM > 0.02, let renkli = tonla(taban, ton) else { return nil }
        let nx = max(2, Int((1.2 / enM).rounded(.up))), ny = max(2, Int((1.2 / boyM).rounded(.up)))
        let spanU = Double(nx) * enM, spanV = Double(ny) * boyM
        let ppm = 1024 / max(spanU, spanV)
        let W = max(64, Int(spanU * ppm)), H = max(64, Int(spanV * ppm))
        guard let ctx = baglam(W, H) else { return nil }
        ctx.interpolationQuality = .high
        let derz = max(1, k.derzMm / 1000 * ppm)
        ctx.setFillColor(CGColor(red: k.derzTon, green: k.derzTon, blue: k.derzTon, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
        let tw = enM * ppm, th = boyM * ppm
        // Taban dokusu 2 m kabul edilir: karo boyunda bir pencere kesilir.
        let tabanPpm = Double(renkli.width) / 2
        var tohum: UInt64 = 0x9E3779B97F4A7C15
        func rastgele() -> Double { tohum = tohum &* 6364136223846793005 &+ 1442695040888963407; return Double(tohum >> 11) / Double(1 << 53) }
        for j in 0..<ny {
            let kay = k.sasirtmali && j % 2 == 1 ? tw / 2 : 0
            for i in -1...nx {
                let x = Double(i) * tw + kay, y = Double(j) * th
                guard x < Double(W), x + tw > 0 else { continue }
                let cw = min(Double(renkli.width) - 1, enM * tabanPpm), ch = min(Double(renkli.height) - 1, boyM * tabanPpm)
                let ox = rastgele() * max(0, Double(renkli.width) - cw), oy = rastgele() * max(0, Double(renkli.height) - ch)
                guard let parca = renkli.cropping(to: CGRect(x: ox, y: oy, width: cw, height: ch)) else { continue }
                let hedef = CGRect(x: x + derz / 2, y: y + derz / 2, width: tw - derz, height: th - derz)
                // Kesintisiz döşeme için kenardan taşan karo öbür kenarda da çizilir.
                let sapma = (rastgele() - 0.5) * 0.12
                for dx in [0.0, -Double(W), Double(W)] {
                    ctx.draw(parca, in: hedef.offsetBy(dx: dx, dy: 0))
                    ctx.setFillColor(CGColor(gray: sapma > 0 ? 1 : 0, alpha: abs(sapma)))
                    ctx.fill(hedef.offsetBy(dx: dx, dy: 0))
                }
            }
        }
        guard let g = ctx.makeImage() else { return nil }
        return (g, (spanU, spanV))
    }
}
