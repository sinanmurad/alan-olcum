import Foundation

// Çıktılar (sistem tarifi, bölüm 5): kotlu plan, DXF ve hafriyat/dolgu hesabı.
// Plan koordinatı: kuşbakışı, metre. Başlangıç P1; u ekseni P1→P2 yönünde; v ekseni u'nun 90° solunda.
// Kot = sıfır noktasına (±0.00) göre yükseklik.

public struct PlanNoktasi: Equatable {
    public let ad: String
    public let u: Double
    public let v: Double
    public let kot: Double

    public init(ad: String, u: Double, v: Double, kot: Double) {
        self.ad = ad
        self.u = u
        self.v = v
        self.kot = kot
    }
}

public struct Plan {
    public let sinir: [PlanNoktasi]
    public let kotNoktalari: [PlanNoktasi]
    public let sifir: PlanNoktasi?
    public let kapali: Bool
    /// Yürürken toplanan otomatik kotlar: zemin tahmininde kullanılır, planda tek tek yazılmaz.
    public let otoKotlar: [PlanNoktasi]
    private let idw: YerelIDW

    /// Dünya noktalarını (ARKit: metre, Y yukarı) plana çevirir.
    /// `olcek`: şeritle ölçek düzeltmesi katsayısı (1 = düzeltme yok); P1 etrafında uygulanır.
    public init(sinir: [(String, Nokta)], kotNoktalari: [(String, Nokta)], sifir: Nokta?, kapali: Bool,
                otoKotlar: [Nokta] = [], olcek: Double = 1) {
        let sifirY = sifir?.y ?? sinir.first?.1.y ?? 0
        let o = sinir.first?.1 ?? Nokta(0, 0, 0)
        // Kuşbakışı görünüm: X = x, Y = −z (yukarıdan bakınca ayna görüntüsü olmaz).
        var t = (1.0, 0.0)
        if sinir.count >= 2 {
            let d = sinir[1].1 - o
            let l = (d.x * d.x + d.z * d.z).squareRoot()
            if l > 1e-6 { t = (d.x / l, -d.z / l) }
        }
        let n = (-t.1, t.0)
        func cevir(_ ad: String, _ p: Nokta) -> PlanNoktasi {
            let X = (p.x - o.x) * olcek, Y = -(p.z - o.z) * olcek
            return PlanNoktasi(ad: ad, u: X * t.0 + Y * t.1, v: X * n.0 + Y * n.1, kot: (p.y - sifirY) * olcek)
        }
        self.sinir = sinir.map { cevir($0.0, $0.1) }
        self.kotNoktalari = kotNoktalari.map { cevir($0.0, $0.1) }
        self.sifir = sifir.map { cevir("±0.00", $0) }
        self.kapali = kapali
        self.otoKotlar = otoKotlar.map { cevir("", $0) }
        // Kot tahmini plan koordinatında (u, v) yapılır: u → x, v → z yerine geçer.
        idw = YerelIDW((self.sinir + self.kotNoktalari + self.otoKotlar).map { Nokta($0.u, $0.kot, $0.v) })
    }

    public var tumNoktalar: [PlanNoktasi] { sinir + kotNoktalari + (sifir.map { [$0] } ?? []) }

    /// (minU, minV, maxU, maxV)
    public var kutu: (Double, Double, Double, Double) {
        let p = tumNoktalar
        guard !p.isEmpty else { return (0, 0, 1, 1) }
        return (p.map(\.u).min()!, p.map(\.v).min()!, p.map(\.u).max()!, p.map(\.v).max()!)
    }

    /// Kenarlar: (başlangıç, bitiş, yatay uzunluk).
    public var kenarlar: [(PlanNoktasi, PlanNoktasi, Double)] {
        guard sinir.count >= 2 else { return [] }
        var k: [(PlanNoktasi, PlanNoktasi, Double)] = []
        for i in 1..<sinir.count { k.append((sinir[i - 1], sinir[i], Plan.mesafe(sinir[i - 1], sinir[i]))) }
        if kapali && sinir.count >= 3 { k.append((sinir[sinir.count - 1], sinir[0], Plan.mesafe(sinir[sinir.count - 1], sinir[0]))) }
        return k
    }

    public var alan: Double {
        guard kapali, sinir.count >= 3 else { return 0 }
        var t = 0.0
        for i in 0..<sinir.count {
            let a = sinir[i], b = sinir[(i + 1) % sinir.count]
            t += a.u * b.v - b.u * a.v
        }
        return abs(t) / 2
    }

    public var cevre: Double { kenarlar.reduce(0) { $0 + $1.2 } }

    static func mesafe(_ a: PlanNoktasi, _ b: PlanNoktasi) -> Double {
        ((b.u - a.u) * (b.u - a.u) + (b.v - a.v) * (b.v - a.v)).squareRoot()
    }

    /// (u, v) noktası sınır çokgeninin içinde mi (ışın yöntemi)?
    public func icinde(_ u: Double, _ v: Double) -> Bool {
        var ic = false
        var j = sinir.count - 1
        for i in 0..<sinir.count {
            let a = sinir[i], b = sinir[j]
            if (a.v > v) != (b.v > v), u < (b.u - a.u) * (v - a.v) / (b.v - a.v) + a.u { ic.toggle() }
            j = i
        }
        return ic
    }

    /// Zemin kotunun (u, v) noktasındaki tahmini: ölçülen tüm kotlu noktalardan ters mesafe ağırlıklı ortalama.
    /// Bir ölçü noktasının 1 cm yakınındaysa onun kotu aynen alınır.
    public func zeminKotu(_ u: Double, _ v: Double) -> Double { idw.deger(u, v) }
}

/// Hafriyat ve dolgu: mevcut zemin ile hedef kot arasındaki hacim, sınır çokgeninin içinde.
public enum Hafriyat {
    public struct Sonuc: Equatable {
        public let kaziM3: Double
        public let dolguM3: Double
        public let alanM2: Double
        public let hucreM: Double
    }

    /// Alan `hucre` boyunda kare ızgaraya bölünür; her hücrenin merkezindeki zemin kotu hedefle karşılaştırılır.
    /// Doğruluk kot noktalarının sıklığına bağlıdır: zemini temsil eden yeterli nokta yoksa sonuç kaba olur.
    public static func hesapla(_ plan: Plan, hedefKot: Double, hucre: Double = 0.25) -> Sonuc? {
        guard plan.kapali, plan.sinir.count >= 3, hucre > 0 else { return nil }
        let (u0, v0, u1, v1) = (plan.sinir.map(\.u).min()!, plan.sinir.map(\.v).min()!, plan.sinir.map(\.u).max()!, plan.sinir.map(\.v).max()!)
        var kazi = 0.0, dolgu = 0.0, alan = 0.0
        let a = hucre * hucre
        var u = u0 + hucre / 2
        while u < u1 {
            var v = v0 + hucre / 2
            while v < v1 {
                if plan.icinde(u, v) {
                    let f = plan.zeminKotu(u, v) - hedefKot
                    if f > 0 { kazi += f * a } else { dolgu += -f * a }
                    alan += a
                }
                v += hucre
            }
            u += hucre
        }
        return Sonuc(kaziM3: kazi, dolguM3: dolgu, alanM2: alan, hucreM: hucre)
    }
}

/// AutoCAD'in açtığı en yalın DXF (R12, ASCII). Birim metre. Katmanlar: SINIR, KOT, SIFIR, ETIKET.
public enum DXF {
    /// DXF yazısı: ± → %%p, eksi işareti → '-', diğer ASCII dışı harfler (ö, ç, ş…) → \U+XXXX.
    public static func metinDXF(_ m: String) -> String {
        var r = ""
        for ch in m.replacingOccurrences(of: "±", with: "%%p").replacingOccurrences(of: "−", with: "-").unicodeScalars {
            if ch.isASCII { r.unicodeScalars.append(ch) } else { r += String(format: "\\U+%04X", ch.value) }
        }
        return r
    }

    public static func yaz(_ plan: Plan, baslik: String) -> String {
        var s: [String] = []
        func g(_ kod: Int, _ deger: String) { s.append(String(kod)); s.append(deger) }
        func sayi(_ x: Double) -> String { String(format: "%.4f", x) }
        func cizgi(_ a: PlanNoktasi, _ b: PlanNoktasi, katman: String) {
            g(0, "LINE"); g(8, katman)
            g(10, sayi(a.u)); g(20, sayi(a.v)); g(30, "0.0")
            g(11, sayi(b.u)); g(21, sayi(b.v)); g(31, "0.0")
        }
        func yazi(_ u: Double, _ v: Double, _ metin: String, katman: String, boy: Double = 0.12) {
            g(0, "TEXT"); g(8, katman)
            g(10, sayi(u)); g(20, sayi(v)); g(30, "0.0")
            g(40, sayi(boy)); g(1, metinDXF(metin))
        }
        func daire(_ p: PlanNoktasi, katman: String) {
            g(0, "CIRCLE"); g(8, katman)
            g(10, sayi(p.u)); g(20, sayi(p.v)); g(30, "0.0"); g(40, "0.0300")
        }

        g(0, "SECTION"); g(2, "ENTITIES")
        for (a, b, l) in plan.kenarlar {
            cizgi(a, b, katman: "SINIR")
            yazi((a.u + b.u) / 2, (a.v + b.v) / 2 + 0.08, String(format: "%.2f", l), katman: "ETIKET")
        }
        for p in plan.sinir {
            daire(p, katman: "SINIR")
            yazi(p.u + 0.06, p.v - 0.18, "\(p.ad) \(Zemin.kotMetni(p.kot))", katman: "KOT", boy: 0.10)
        }
        for p in plan.kotNoktalari {
            daire(p, katman: "KOT")
            yazi(p.u + 0.06, p.v + 0.06, "\(p.ad) \(Zemin.kotMetni(p.kot))", katman: "KOT", boy: 0.10)
        }
        if let z = plan.sifir {
            daire(z, katman: "SIFIR")
            yazi(z.u + 0.06, z.v + 0.06, "±0.00", katman: "SIFIR", boy: 0.12)
        }
        let (u0, v0, _, _) = plan.kutu
        yazi(u0, v0 - 0.6, baslik, katman: "ETIKET", boy: 0.2)
        if plan.kapali {
            yazi(u0, v0 - 0.9, String(format: "Alan %.2f m2  Cevre %.2f m", plan.alan, plan.cevre), katman: "ETIKET", boy: 0.14)
        }
        g(0, "ENDSEC"); g(0, "EOF")
        return s.joined(separator: "\n") + "\n"
    }
}
