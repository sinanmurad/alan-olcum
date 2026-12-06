import Foundation

// KATMAN 0 · Halihazır ve altyapı hesapları (ekransız, test edilir).
//  • Arazi: ölçülen kotlardan eğim düzlemi, su akış yönü, en alçak kenar.
//  • Altyapi: zemin hazırlığı (stabilize, kum, bitkisel toprak, geotekstil), drenaj, sulama, aydınlatma metrajı.
//  • DXF.katmanli: Netcad / AutoCAD için HALIHAZIR, PROJE, ALTYAPI katmanlı çizim.
// Tüm koordinatlar plan düzleminde (u, v) metre: P1 başlangıç, u ekseni P1→P2.

public enum Arazi {
    public struct Analiz {
        public let enAlcak: Double
        public let enYuksek: Double
        /// Ortalama eğim, yüzde (düzleme en küçük kareler uydurulur).
        public let egimYuzde: Double
        /// Suyun aktığı yön (plan, birim vektör). Eğim %0,3'ün altındaysa nil (düz kabul edilir).
        public let akis: Kesim.N2?
        /// Suyun toplandığı sınır kenarı (P_i → P_i+1), en alçak ortalama kotlu kenar.
        public let enAlcakKenar: Int?
    }

    /// `kot(u, v)`: zemin kotu tahmini (ör. `Plan.zeminKotu`). Alan `hucre` ızgarasıyla örneklenir.
    public static func analiz(sinir: [Kesim.N2], hucre: Double = 0.25, kot: (Double, Double) -> Double) -> Analiz? {
        guard sinir.count >= 3 else { return nil }
        var ornek: [(Double, Double, Double)] = []
        for p in Kesim.parcalar(sinir, hucre: hucre) where p.alan > 1e-6 {
            ornek.append((p.merkez.x, p.merkez.y, kot(p.merkez.x, p.merkez.y)))
        }
        for q in sinir { ornek.append((q.x, q.y, kot(q.x, q.y))) }
        guard ornek.count >= 3 else { return nil }
        // z = a·u + b·v + c  (normal denklemler)
        var s = [[Double]](repeating: [0, 0, 0], count: 3), r = [0.0, 0, 0]
        for (u, v, z) in ornek {
            let x = [u, v, 1.0]
            for i in 0..<3 { r[i] += x[i] * z; for j in 0..<3 { s[i][j] += x[i] * x[j] } }
        }
        let k = Homografi.coz(s, r) ?? [0, 0, 0]
        let a = k[0], b = k[1]
        let egim = (a * a + b * b).squareRoot() * 100
        let kotlar = ornek.map(\.2)
        // Ölçüm hassasiyeti ~±1 cm: kot farkı 3 cm'nin altında ya da eğim %0,5'in altındaysa zemin düz sayılır
        let duz = egim < 0.5 || (kotlar.max()! - kotlar.min()!) < 0.03
        let akis: Kesim.N2? = duz ? nil : (-a / (egim / 100), -b / (egim / 100))
        var kenar: Int?
        var enAz = Double.infinity
        for i in sinir.indices {
            let p = sinir[i], q = sinir[(i + 1) % sinir.count]
            var t = 0.0
            for j in 0...4 { let f = Double(j) / 4; t += kot(p.x + (q.x - p.x) * f, p.y + (q.y - p.y) * f) }
            if t < enAz { enAz = t; kenar = i }
        }
        return Analiz(enAlcak: kotlar.min()!, enYuksek: kotlar.max()!, egimYuzde: egim,
                      akis: akis, enAlcakKenar: akis == nil ? nil : kenar)
    }
}

extension Arazi {
    /// Kot farkını basamaklara böler: basamak yüksekliği en çok 17 cm (rahat basamak 15–17 cm).
    public static func basamak(fark: Double) -> (adet: Int, yukseklik: Double)? {
        guard fark >= 0.12 else { return nil }
        let n = max(1, Int((fark / 0.17).rounded(.up)))
        return (n, fark / Double(n))
    }

    /// Sert zemin döşeme eğimi önerisi (%): suyu en alçak kenara atmak için en az %1,5, ideal %2.
    public static let doseme = 2.0
}

public enum Altyapi {
    /// Zemin türü: zemin hazırlığı ve sulama buna göre çıkar.
    public enum Zemin: String { case sert, cim, yatak, cakil, ahsap, diger }

    public struct Parca {
        public let zemin: Zemin
        public let cokgen: [Kesim.N2]
        public let alan: Double          // görünen alan (m²)
        public init(zemin: Zemin, cokgen: [Kesim.N2], alan: Double) { self.zemin = zemin; self.cokgen = cokgen; self.alan = alan }
    }

    public struct Ayar: Equatable {
        public var zeminHazirligi: Bool
        public var drenaj: Bool
        public var sulama: Bool
        public var aydinlatma: Bool
        public init(zeminHazirligi: Bool = true, drenaj: Bool = true, sulama: Bool = true, aydinlatma: Bool = true) {
            self.zeminHazirligi = zeminHazirligi; self.drenaj = drenaj; self.sulama = sulama; self.aydinlatma = aydinlatma
        }
    }

    public struct Sonuc {
        public var kalemler: [Teklif.Kalem] = []
        public var drenajHatti: [Kesim.N2] = []
        public var sprinkler: [Kesim.N2] = []
        public var damlaBolgeleri: [[Kesim.N2]] = []
        public var sulamaHatti: [Kesim.N2] = []
        public var kablo: [Kesim.N2] = []
    }

    /// Katman kalınlıkları (m) — piyasa uygulaması: sert zemin 15 cm stabilize + 5 cm kum/harç yatağı,
    /// çim 10 cm bitkisel toprak, bitki yatağı 30 cm bitkisel toprak, çakıl altı geotekstil (%10 bindirme).
    public static let stabilize = 0.15, kumYatagi = 0.05, cimToprak = 0.10, yatakToprak = 0.30

    public static func hesapla(sinir: [Kesim.N2], bolgeler: [Parca], lambalar: [Kesim.N2],
                               analiz: Arazi.Analiz?, ayar: Ayar) -> Sonuc {
        var s = Sonuc()
        func y(_ v: Double) -> Double { (v * 100).rounded() / 100 }
        func alan(_ z: Zemin) -> Double { bolgeler.filter { $0.zemin == z }.reduce(0) { $0 + $1.alan } }
        func ekle(_ ad: String, _ m: Double, _ b: String) { if m > 0.004 { s.kalemler.append(.init(ad: ad, miktar: y(m), birim: b, birimFiyat: 0)) } }

        if ayar.zeminHazirligi {
            let sert = alan(.sert)
            ekle("Kazı ve zemin tesviyesi (sert zemin altı)", sert * (stabilize + kumYatagi), "m³")
            ekle("Stabilize dolgu 15 cm (sıkıştırılmış)", sert * stabilize, "m³")
            ekle("Kum / harç yatağı 5 cm", sert * kumYatagi, "m³")
            ekle("Bitkisel toprak (çim altı 10 cm)", alan(.cim) * cimToprak, "m³")
            ekle("Bitkisel toprak (bitki yatağı 30 cm)", alan(.yatak) * yatakToprak, "m³")
            ekle("Geotekstil keçe (çakıl altı)", alan(.cakil) * 1.1, "m²")
            ekle("Deck alt konstrüksiyonu", alan(.ahsap), "m²")
        }
        if ayar.drenaj, let a = analiz, a.akis != nil, let i = a.enAlcakKenar, sinir.count >= 3 {
            let p = sinir[i], q = sinir[(i + 1) % sinir.count]
            s.drenajHatti = [p, q]
            let l = ((q.x - p.x) * (q.x - p.x) + (q.y - p.y) * (q.y - p.y)).squareRoot()
            ekle("Izgaralı drenaj kanalı (en alçak kenar)", l, "m")
            ekle("Drenaj bağlantı borusu Ø100", 3, "m")
        }
        if ayar.sulama {
            let cimler = bolgeler.filter { $0.zemin == .cim && $0.alan > 0.3 }
            let yataklar = bolgeler.filter { $0.zemin == .yatak && $0.alan > 0.2 }
            for b in cimler { s.sprinkler += sprinklerYerleri(b.cokgen) }
            s.damlaBolgeleri = yataklar.map(\.cokgen)
            ekle("Sprinkler başlığı (pop-up, ~3 m aralık)", Double(s.sprinkler.count), "adet")
            ekle("Damla sulama borusu (40 cm aralık)", yataklar.reduce(0) { $0 + $1.alan } / 0.4, "m")
            let merkezler = (cimler + yataklar).map { merkez($0.cokgen) }
            if !merkezler.isEmpty {
                s.sulamaHatti = enYakinYol(merkezler)
                ekle("Sulama ana hattı PE Ø25", uzunluk(s.sulamaHatti) + 2, "m")
                ekle("Sulama vanası / kontrol ünitesi", 1, "adet")
            }
        }
        if ayar.aydinlatma, !lambalar.isEmpty {
            s.kablo = enYakinYol(lambalar)
            let l = uzunluk(s.kablo) + 3
            ekle("Yer altı aydınlatma kablosu NYY 3×2,5", l, "m")
            ekle("Kablo koruma borusu (spiral)", l, "m")
        }
        return s
    }

    /// Çokgen içinde ~3 m aralıklı sprinkler yerleri; küçük alanda tek başlık ortada.
    public static func sprinklerYerleri(_ c: [Kesim.N2], aralik: Double = 3) -> [Kesim.N2] {
        guard c.count >= 3, let x0 = c.map(\.x).min(), let x1 = c.map(\.x).max(),
              let y0 = c.map(\.y).min(), let y1 = c.map(\.y).max() else { return [] }
        var o: [Kesim.N2] = []
        let nx = max(1, Int(((x1 - x0) / aralik).rounded(.up))), ny = max(1, Int(((y1 - y0) / aralik).rounded(.up)))
        for j in 0..<ny { for i in 0..<nx {
            let p: Kesim.N2 = (x0 + (x1 - x0) * (Double(i) + 0.5) / Double(nx), y0 + (y1 - y0) * (Double(j) + 0.5) / Double(ny))
            if Bolge.icinde(p, c) { o.append(p) }
        } }
        if o.isEmpty { o = [merkez(c)] }
        return o
    }

    static func merkez(_ c: [Kesim.N2]) -> Kesim.N2 {
        let n = Double(max(c.count, 1))
        let m: Kesim.N2 = (c.map(\.x).reduce(0, +) / n, c.map(\.y).reduce(0, +) / n)
        return Bolge.icinde(m, c) ? m : c[0]
    }

    /// İlk noktadan başlayıp hep en yakına giden yol (kablo / boru güzergâhı tahmini).
    public static func enYakinYol(_ p: [Kesim.N2]) -> [Kesim.N2] {
        guard !p.isEmpty else { return [] }
        var kalan = p
        var yol = [kalan.removeFirst()]
        while !kalan.isEmpty {
            let s = yol[yol.count - 1]
            var en = 0
            var enD = Double.infinity
            for (i, q) in kalan.enumerated() {
                let d = (q.x - s.x) * (q.x - s.x) + (q.y - s.y) * (q.y - s.y)
                if d < enD { enD = d; en = i }
            }
            yol.append(kalan.remove(at: en))
        }
        return yol
    }

    public static func uzunluk(_ c: [Kesim.N2]) -> Double {
        guard c.count > 1 else { return 0 }
        var t = 0.0
        for i in 1..<c.count {
            let dx: Double = c[i].x - c[i - 1].x
            let dy: Double = c[i].y - c[i - 1].y
            t += (dx * dx + dy * dy).squareRoot()
        }
        return t
    }
}

extension DXF {
    /// Katmanlı çizim (R12): HALIHAZIR_SINIR, HALIHAZIR_KOT, HALIHAZIR_MEVCUT, PROJE_ZEMIN, PROJE_DONATI,
    /// ALTYAPI_DRENAJ, ALTYAPI_SULAMA, ALTYAPI_AYDINLATMA, ETIKET. Netcad ve AutoCAD açar; birim metre.
    public struct Ek {
        public var mevcut: [(ad: String, noktalar: [Kesim.N2])] = []
        public var bolgeler: [(ad: String, cokgen: [Kesim.N2], alan: Double)] = []
        public var donati: [(ad: String, yer: Kesim.N2)] = []
        public var altyapi: Altyapi.Sonuc?
        public init() {}
    }

    public static func katmanli(_ plan: Plan, baslik: String, ek: Ek) -> String {
        var s: [String] = []
        func g(_ kod: Int, _ deger: String) { s.append(String(kod)); s.append(deger) }
        func sayi(_ x: Double) -> String { String(format: "%.4f", x) }
        func cizgi(_ a: Kesim.N2, _ b: Kesim.N2, _ katman: String) {
            g(0, "LINE"); g(8, katman)
            g(10, sayi(a.x)); g(20, sayi(a.y)); g(30, "0.0")
            g(11, sayi(b.x)); g(21, sayi(b.y)); g(31, "0.0")
        }
        func cokgen(_ c: [Kesim.N2], _ katman: String, kapali: Bool = true) {
            guard c.count >= 2 else { return }
            for i in 1..<c.count { cizgi(c[i - 1], c[i], katman) }
            if kapali, c.count >= 3 { cizgi(c[c.count - 1], c[0], katman) }
        }
        func yazi(_ p: Kesim.N2, _ metin: String, _ katman: String, boy: Double = 0.10) {
            g(0, "TEXT"); g(8, katman)
            g(10, sayi(p.x)); g(20, sayi(p.y)); g(30, "0.0")
            g(40, sayi(boy)); g(1, metinDXF(metin))
        }
        func daire(_ p: Kesim.N2, _ r: Double, _ katman: String) {
            g(0, "CIRCLE"); g(8, katman)
            g(10, sayi(p.x)); g(20, sayi(p.y)); g(30, "0.0"); g(40, sayi(r))
        }
        g(0, "SECTION"); g(2, "ENTITIES")
        // HALIHAZIR
        let sinir: [Kesim.N2] = plan.sinir.map { ($0.u, $0.v) }
        cokgen(sinir, "HALIHAZIR_SINIR", kapali: plan.kapali)
        for (a, b, l) in plan.kenarlar {
            yazi(((a.u + b.u) / 2, (a.v + b.v) / 2 + 0.08), String(format: "%.2f", l), "ETIKET")
        }
        for p in plan.sinir {
            daire((p.u, p.v), 0.03, "HALIHAZIR_KOT")
            yazi((p.u + 0.06, p.v - 0.18), "\(p.ad) \(Zemin.kotMetni(p.kot))", "HALIHAZIR_KOT")
        }
        for p in plan.kotNoktalari {
            daire((p.u, p.v), 0.03, "HALIHAZIR_KOT")
            yazi((p.u + 0.06, p.v + 0.06), "\(p.ad) \(Zemin.kotMetni(p.kot))", "HALIHAZIR_KOT")
        }
        if let z = plan.sifir {
            daire((z.u, z.v), 0.03, "HALIHAZIR_KOT")
            yazi((z.u + 0.06, z.v + 0.06), "±0.00", "HALIHAZIR_KOT", boy: 0.12)
        }
        for m in ek.mevcut {
            if m.noktalar.count == 1 {
                daire(m.noktalar[0], 0.15, "HALIHAZIR_MEVCUT")
            } else {
                cokgen(m.noktalar, "HALIHAZIR_MEVCUT", kapali: false)
            }
            if let p = m.noktalar.first { yazi((p.x + 0.18, p.y), m.ad, "HALIHAZIR_MEVCUT", boy: 0.08) }
        }
        // PROJE
        for b in ek.bolgeler {
            cokgen(b.cokgen, "PROJE_ZEMIN")
            let m = Altyapi.merkez(b.cokgen)
            yazi(m, "\(b.ad) \(String(format: "%.2f", b.alan)) m2", "PROJE_ZEMIN", boy: 0.08)
        }
        for d in ek.donati {
            daire(d.yer, 0.12, "PROJE_DONATI")
            yazi((d.yer.x + 0.15, d.yer.y), d.ad, "PROJE_DONATI", boy: 0.07)
        }
        // ALTYAPI
        if let a = ek.altyapi {
            cokgen(a.drenajHatti, "ALTYAPI_DRENAJ", kapali: false)
            if let p = a.drenajHatti.first { yazi((p.x, p.y - 0.15), "Izgarali drenaj kanali", "ALTYAPI_DRENAJ", boy: 0.08) }
            cokgen(a.sulamaHatti, "ALTYAPI_SULAMA", kapali: false)
            for p in a.sprinkler { daire(p, 0.05, "ALTYAPI_SULAMA"); daire(p, 1.5, "ALTYAPI_SULAMA") }
            for c in a.damlaBolgeleri { cokgen(c, "ALTYAPI_SULAMA") }
            cokgen(a.kablo, "ALTYAPI_AYDINLATMA", kapali: false)
        }
        let (u0, v0, _, _) = plan.kutu
        yazi((u0, v0 - 0.6), baslik, "ETIKET", boy: 0.2)
        if plan.kapali {
            yazi((u0, v0 - 0.9), String(format: "Alan %.2f m2  Cevre %.2f m", plan.alan, plan.cevre), "ETIKET", boy: 0.14)
        }
        g(0, "ENDSEC"); g(0, "EOF")
        return s.joined(separator: "\n") + "\n"
    }
}
