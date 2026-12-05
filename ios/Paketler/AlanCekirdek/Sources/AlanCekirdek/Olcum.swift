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

    /// En yüksek ve en alçak nokta arası fark (metre).
    public static func kotFarki(_ p: [Nokta]) -> Double {
        guard let en = p.map(\.y).max(), let az = p.map(\.y).min() else { return 0 }
        return en - az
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
}
