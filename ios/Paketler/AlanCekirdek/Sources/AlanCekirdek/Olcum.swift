import Foundation

// Merkezi ölçüm algoritması: noktalar, mesafeler, çevre, alan ve tasarım yerleşimi.
// Koordinatlar ARKit dünya koordinatıdır: metre, Y ekseni yer çekimine ters (yukarı).

public typealias Nokta = SIMD3<Double>

@inlinable public func nokta(_ v: SIMD3<Float>) -> Nokta { Nokta(Double(v.x), Double(v.y), Double(v.z)) }

@inlinable public func ic(_ a: Nokta, _ b: Nokta) -> Double { (a * b).sum() }

@inlinable public func capraz(_ a: Nokta, _ b: Nokta) -> Nokta {
    Nokta(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

@inlinable public func uzunluk(_ a: Nokta) -> Double { ic(a, a).squareRoot() }

@inlinable public func birim(_ a: Nokta) -> Nokta {
    let u = uzunluk(a)
    return u > 0 ? a / u : a
}

public enum Olcum {
    /// İki nokta arası düz (3B) mesafe.
    public static func mesafe(_ a: Nokta, _ b: Nokta) -> Double { uzunluk(b - a) }

    /// İki nokta arası yatay mesafe (yer çekimine dik düzlemde).
    public static func yatayMesafe(_ a: Nokta, _ b: Nokta) -> Double {
        let d = b - a
        return (d.x * d.x + d.z * d.z).squareRoot()
    }

    /// Ardışık noktaların toplam uzunluğu; `kapali` ise son noktadan ilke de eklenir.
    public static func cevre(_ p: [Nokta], kapali: Bool) -> Double {
        guard p.count >= 2 else { return 0 }
        var t = 0.0
        for i in 1..<p.count { t += mesafe(p[i - 1], p[i]) }
        if kapali && p.count >= 3 { t += mesafe(p[p.count - 1], p[0]) }
        return t
    }

    /// Çokgenin alanı (Newell yöntemi). Noktalar eğimli bir düzlemde olsa da gerçek yüzey alanını verir.
    public static func alan(_ p: [Nokta]) -> Double {
        guard p.count >= 3 else { return 0 }
        var n = Nokta(0, 0, 0)
        for i in 0..<p.count { n += capraz(p[i], p[(i + 1) % p.count]) }
        return uzunluk(n) / 2
    }

    /// Çokgenin yatay izdüşüm alanı (plan alanı; metrajda çoğunlukla istenen).
    public static func yatayAlan(_ p: [Nokta]) -> Double {
        guard p.count >= 3 else { return 0 }
        var t = 0.0
        for i in 0..<p.count {
            let a = p[i], b = p[(i + 1) % p.count]
            t += a.x * b.z - b.x * a.z
        }
        return abs(t) / 2
    }

    /// Ardışık noktaların toplam yatay uzunluğu (plan çevresi; metrajda kullanılan).
    public static func yatayCevre(_ p: [Nokta], kapali: Bool) -> Double {
        guard p.count >= 2 else { return 0 }
        var t = 0.0
        for i in 1..<p.count { t += yatayMesafe(p[i - 1], p[i]) }
        if kapali && p.count >= 3 { t += yatayMesafe(p[p.count - 1], p[0]) }
        return t
    }

    /// Köşe payı: noktalar köşenin `pay` kadar içinden işaretlendiyse sınırı yatayda o kadar dışa kaydırır
    /// (her kenar kendine paralel `pay` kadar dışarı; köşeler iki kenarın kesişimi). Kotlar aynı kalır.
    public static func disaKaydir(_ p: [Nokta], pay: Double) -> [Nokta] {
        guard p.count >= 3, pay != 0 else { return p }
        var a = 0.0
        for i in 0..<p.count { let q = p[(i + 1) % p.count]; a += p[i].x * q.z - q.x * p[i].z }
        let yon = a >= 0 ? 1.0 : -1.0
        func normal(_ u: Nokta, _ v: Nokta) -> (Double, Double) {
            let dx = v.x - u.x, dz = v.z - u.z, l = max((dx * dx + dz * dz).squareRoot(), 1e-9)
            return (yon * dz / l, -yon * dx / l)
        }
        return (0..<p.count).map { i in
            let onceki = p[(i + p.count - 1) % p.count], v = p[i], sonraki = p[(i + 1) % p.count]
            let n1 = normal(onceki, v), n2 = normal(v, sonraki)
            let k = 1 + n1.0 * n2.0 + n1.1 * n2.1
            guard k > 0.1 else { return Nokta(v.x + pay * n2.0, v.y, v.z + pay * n2.1) } // çok sivri köşe
            return Nokta(v.x + pay * (n1.0 + n2.0) / k, v.y, v.z + pay * (n1.1 + n2.1) / k)
        }
    }

    /// En yüksek ve en alçak nokta arası fark (metre).
    public static func kotFarki(_ p: [Nokta]) -> Double {
        guard let en = p.map(\.y).max(), let az = p.map(\.y).min() else { return 0 }
        return en - az
    }
}

/// Kot ve zemin kuralları. Kot = noktanın sıfır noktasına (±0.00, ör. kapı eşiği) göre yüksekliği.
public enum Zemin {
    /// Kilitli zeminde, nişangâh gerçek yüzeyden bu kadar yukarıda kalırsa "önünde engel var" uyarısı verilir.
    public static let engelEsigi = 0.10
    /// Gerçek yatay yüzey kilit düzleminin bu kadar altındaysa (çukur, aşağı eğim) onu kullan.
    public static let esikAlcalma = 0.05
    /// Kilitli zeminde gerçek yatay yüzeyin kabul edildiği en büyük yükseklik farkı (eğimli bahçe).
    public static let egimSiniri = 0.35
    /// İlk noktaya bu yatay mesafeden yakınsa şekil o noktada kapanır.
    public static let kapanmaEsigi = 0.15
    /// Işının zemine bu mesafeden uzakta değmesi kabul edilmez (yanlış ölçüm riski).
    public static let enUzakIsin = 30.0

    public static func kot(_ p: Nokta, sifirY: Double) -> Double { p.y - sifirY }

    /// Kamera ışınının y = zeminY yatay düzlemini kestiği nokta. Işın düzleme paralelse,
    /// geriye bakıyorsa ya da çok uzaktaysa nil.
    public static func zemineIndir(baslangic o: Nokta, yon d: Nokta, zeminY: Double) -> Nokta? {
        guard abs(d.y) > 1e-6 else { return nil }
        let t = (zeminY - o.y) / d.y
        guard t > 0 else { return nil }
        let p = o + d * t
        guard uzunluk(p - o) <= enUzakIsin else { return nil }
        return p
    }

    /// Nişangâh ilk noktaya kapanma eşiğinden yakın mı (en az 3 nokta varken)?
    public static func kapanmayaYakin(_ nisan: Nokta, noktalar: [Nokta]) -> Bool {
        guard noktalar.count >= 3, let ilk = noktalar.first else { return false }
        return Olcum.yatayMesafe(nisan, ilk) <= kapanmaEsigi
    }

    /// Biçim: +0.35 / −0.20 / ±0.00
    public static func kotMetni(_ k: Double) -> String {
        let r = (k * 100).rounded() / 100
        if r == 0 { return "±0.00" }
        return (r > 0 ? "+" : "−") + String(format: "%.2f", abs(r))
    }
}

/// Şerit metreyle doğrulama: uygulamanın ölçtüğü kenar ile şerit ölçüsü karşılaştırılır.
public enum Dogrulama: Equatable {
    case dogrulandi(fark: Double)   // ≤ 3 cm
    case sinirda(fark: Double)      // 3–5 cm
    case asildi(fark: Double)       // > 5 cm: kenar tekrar ölçülmeli

    public static let iyiSinir = 0.03
    public static let enCokSinir = 0.05

    public init(olculen: Double, serit: Double) {
        let f = olculen - serit
        if abs(f) <= Dogrulama.iyiSinir { self = .dogrulandi(fark: f) }
        else if abs(f) <= Dogrulama.enCokSinir { self = .sinirda(fark: f) }
        else { self = .asildi(fark: f) }
    }
}

/// Tasarım yerleşimi: tasarımın başlangıç köşesi A noktasına, x ekseni A→B yönüne (yatay) oturur.
/// Tasarım dosyasında birim metre, Y yukarıdır. `ceyrek` 0...3: tasarımı A çevresinde 90°'lik adımlarla döndürür.
public struct Yerlesim: Equatable {
    public let orijin: Nokta
    public let x: Nokta
    public let y: Nokta
    public let z: Nokta

    public init?(a: Nokta, b: Nokta, ceyrek: Int = 0) {
        var yon = b - a
        yon.y = 0
        guard uzunluk(yon) > 0.05 else { return nil } // iki nokta çok yakın: yön belirsiz
        let yukari = Nokta(0, 1, 0)
        var x = birim(yon)
        for _ in 0..<(((ceyrek % 4) + 4) % 4) { x = capraz(yukari, x) } // yukarı eksen etrafında +90°
        orijin = a
        self.x = x
        y = yukari
        z = capraz(x, yukari)
    }

    /// Tasarım koordinatındaki bir noktayı dünyaya taşır.
    public func dunyaya(_ p: Nokta) -> Nokta { orijin + x * p.x + y * p.y + z * p.z }

    /// Sütun düzeninde 4×4 dönüşüm (simd_float4x4 sütunlarıyla aynı sıra).
    public var sutunlar: [[Double]] {
        [[x.x, x.y, x.z, 0], [y.x, y.y, y.z, 0], [z.x, z.y, z.z, 0], [orijin.x, orijin.y, orijin.z, 1]]
    }
}

/// Ölçüyü kullanıcıya göstermek için biçimleyici.
public enum Bicim {
    public static func metre(_ m: Double) -> String {
        m < 1 ? String(format: "%.1f cm", m * 100) : String(format: "%.2f m", m)
    }

    public static func metrekare(_ m2: Double) -> String { String(format: "%.2f m²", m2) }

    /// Miktar: tam sayıysa ondalıksız, değilse iki hane.
    public static func sayi(_ v: Double) -> String {
        abs(v - v.rounded()) < 0.005 ? String(Int(v.rounded())) : String(format: "%.2f", v)
    }
}
