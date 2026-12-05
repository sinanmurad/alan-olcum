import Foundation

// Konsepti sahaya oturtmanın merkezi algoritması (sistem tarifi, Saha 2):
//  1. Ölçümde çekilen her fotoğrafın kamera pozu ve iç parametreleri saklanır.
//  2. Ölçülen sınır + kotlardan zemin ağı (üçgenler) kurulur.
//  3. Ağın her köşesi, konseptin türediği fotoğrafa izdüşürülür → doku koordinatı.
//     Böylece konseptteki çim çimin yerine, yol yolun yerine düşer; ağ zemine yapışık
//     olduğu için her açıdan doğru görünür.

/// Fotoğraf çekildiği andaki kamera. ARKit kuralları:
/// kamera ekseni x sağ, y yukarı, z geri (kamera −z'ye bakar); iç parametreler ham sensör (yatay) görüntüsüne göredir.
/// Kaydedilen fotoğraf, telefonun tutuluşuna göre dik çevrilir (`donus`, derece, saat yönü):
///   90 = telefon dik (varsayılan), 0 = yatay (ev tarafı sağda), 180 = yatay ters, 270 = dik ters.
public struct FotoKamerasi {
    public let dunya: [Double]   // kamera → dünya, sütun düzeninde 16 sayı
    public let ic: [Double]      // sütun düzeninde 9 sayı: fx=[0], fy=[4], cx=[6], cy=[7]
    public let genislik: Double  // sensör görüntüsü (yatay) genişliği, piksel
    public let yukseklik: Double
    public let donus: Int

    public init(dunya: [Double], ic: [Double], genislik: Double, yukseklik: Double, donus: Int = 90) {
        self.dunya = dunya
        self.ic = ic
        self.genislik = genislik
        self.yukseklik = yukseklik
        self.donus = ((donus % 360) + 360) % 360
    }

    var konum: Nokta { Nokta(dunya[12], dunya[13], dunya[14]) }
    var eksenX: Nokta { Nokta(dunya[0], dunya[1], dunya[2]) }
    var eksenY: Nokta { Nokta(dunya[4], dunya[5], dunya[6]) }
    var eksenZ: Nokta { Nokta(dunya[8], dunya[9], dunya[10]) }

    /// Yer çekimine göre fotoğrafın dik görünmesi için gereken dönüş (saat yönü, derece).
    public static func donusBul(dunya d: [Double]) -> Int {
        // Aşağı yön (dünya −Y) kamera eksenlerinde; görüntüde u = +x, v = −y yönündedir.
        let gx = -d[1], gy = -d[5]           // aşağı·x, aşağı·y
        let du = gx, dv = -gy                 // aşağı yönün görüntüdeki bileşenleri
        if abs(du) > abs(dv) { return du > 0 ? 90 : 270 } // zemin sağda → saat yönünde 90°
        return dv > 0 ? 0 : 180
    }

    /// Dünya noktasının dik fotoğraftaki yeri, 0…1 (u sağa, v aşağı). Kameranın arkasındaysa nil.
    public func portreUV(_ p: Nokta) -> (Double, Double)? {
        let d = p - konum
        let x = AlanCekirdek.ic(d, eksenX), y = AlanCekirdek.ic(d, eksenY), z = AlanCekirdek.ic(d, eksenZ)
        guard z < -0.01 else { return nil }
        let us = self.ic[0] * x / -z + self.ic[6]        // sensör pikseli
        let vs = self.ic[4] * -y / -z + self.ic[7]
        let W = genislik, H = yukseklik
        switch donus {
        case 0: return (us / W, vs / H)
        case 180: return ((W - us) / W, (H - vs) / H)
        case 270: return (vs / H, (W - us) / W)
        default: return ((H - vs) / H, us / W)          // 90: u' = H − v, v' = u
        }
    }

    /// Dik fotoğraftaki (0…1) bir noktadan geçen dünya ışını.
    public func isin(portreU u: Double, v: Double) -> (Nokta, Nokta) {
        let W = genislik, H = yukseklik
        let us: Double, vs: Double
        switch donus {
        case 0: us = u * W; vs = v * H
        case 180: us = W - u * W; vs = H - v * H
        case 270: us = W - v * W; vs = u * H
        default: us = v * W; vs = H - u * H
        }
        let x = (us - ic[6]) / ic[0]
        let y = -(vs - ic[7]) / ic[4]
        let yon = birim(eksenX * x + eksenY * y - eksenZ)
        return (konum, yon)
    }
}

/// Zemin ağı: sınır çokgeninin içi, kare ızgara hücreleri (iki üçgen), yükseklikler ölçülen kotlardan.
public struct ZeminAgi {
    public let noktalar: [Nokta]
    public let ucgenler: [UInt32]
    /// Her hücrenin merkezi (dünya) ve plan alanı; metrajda kullanılır.
    public let hucreler: [Nokta]
    public let hucreAlani: Double
    public let hucreBoyu: Double

    /// - Parameters:
    ///   - sinir: sınır köşeleri (dünya). Kapalı çokgen kabul edilir.
    ///   - kotlar: yüksekliği bilinen tüm noktalar (sınır + kot noktaları).
    public init(sinir: [Nokta], kotlar: [Nokta], hucre: Double = 0.25) {
        hucreBoyu = hucre
        hucreAlani = hucre * hucre
        guard sinir.count >= 3 else { noktalar = []; ucgenler = []; hucreler = []; return }
        let x0 = sinir.map(\.x).min()!, x1 = sinir.map(\.x).max()!
        let z0 = sinir.map(\.z).min()!, z1 = sinir.map(\.z).max()!
        let nx = Int(((x1 - x0) / hucre).rounded(.up)), nz = Int(((z1 - z0) / hucre).rounded(.up))
        let idw = YerelIDW(kotlar)
        var dizin = [Int: UInt32]()
        var n: [Nokta] = [], u: [UInt32] = [], h: [Nokta] = []
        func kose(_ i: Int, _ j: Int) -> UInt32 {
            let anahtar = i * (nz + 2) + j
            if let k = dizin[anahtar] { return k }
            let x = x0 + Double(i) * hucre, z = z0 + Double(j) * hucre
            n.append(Nokta(x, idw.deger(x, z), z))
            let k = UInt32(n.count - 1)
            dizin[anahtar] = k
            return k
        }
        for i in 0..<max(nx, 0) {
            for j in 0..<max(nz, 0) {
                let cx = x0 + (Double(i) + 0.5) * hucre, cz = z0 + (Double(j) + 0.5) * hucre
                guard ZeminAgi.icinde(cx, cz, sinir) else { continue }
                let a = kose(i, j), b = kose(i + 1, j), c = kose(i + 1, j + 1), d = kose(i, j + 1)
                // yukarıdan bakınca saat yönünün tersi (normal +Y)
                u += [a, d, c, a, c, b]
                h.append(Nokta(cx, idw.deger(cx, cz), cz))
            }
        }
        noktalar = n
        ucgenler = u
        hucreler = h
    }

    /// Ters mesafe ağırlıklı yükseklik (x-z düzleminde).
    public static func yukseklik(_ x: Double, _ z: Double, _ k: [Nokta]) -> Double {
        guard !k.isEmpty else { return 0 }
        var pay = 0.0, payda = 0.0
        for p in k {
            let d2 = (p.x - x) * (p.x - x) + (p.z - z) * (p.z - z)
            if d2 < 1e-4 { return p.y }
            pay += p.y / d2
            payda += 1 / d2
        }
        return pay / payda
    }

    public static func icinde(_ x: Double, _ z: Double, _ s: [Nokta]) -> Bool {
        var ic = false
        var j = s.count - 1
        for i in 0..<s.count {
            if (s[i].z > z) != (s[j].z > z), x < (s[j].x - s[i].x) * (z - s[i].z) / (s[j].z - s[i].z) + s[i].x { ic.toggle() }
            j = i
        }
        return ic
    }

    /// Işının ağa ilk çarptığı nokta (Möller–Trumbore).
    public func kesisim(baslangic o: Nokta, yon d: Nokta) -> Nokta? {
        var enYakin = Double.infinity
        var i = 0
        while i + 2 < ucgenler.count {
            let a = noktalar[Int(ucgenler[i])], b = noktalar[Int(ucgenler[i + 1])], c = noktalar[Int(ucgenler[i + 2])]
            i += 3
            let e1 = b - a, e2 = c - a
            let p = capraz(d, e2)
            let det = AlanCekirdek.ic(e1, p)
            if abs(det) < 1e-12 { continue }
            let t0 = o - a
            let uu = AlanCekirdek.ic(t0, p) / det
            if uu < 0 || uu > 1 { continue }
            let q = capraz(t0, e1)
            let vv = AlanCekirdek.ic(d, q) / det
            if vv < 0 || uu + vv > 1 { continue }
            let t = AlanCekirdek.ic(e2, q) / det
            if t > 0, t < enYakin { enYakin = t }
        }
        return enYakin.isFinite ? o + d * enYakin : nil
    }
}

/// Konsepten metraj: konsept görselindeki renkler kümelenir (k-ortalama), her küme bir malzemeye adlanır,
/// her zemin hücresi izdüşümündeki renge göre bir kümeye düşer → malzeme başına m² ve sınır uzunlukları.
public enum Kumeleme {
    public typealias Renk = SIMD3<Double> // 0…1 RGB

    /// Basit, tekrarlanabilir k-ortalama (başlangıç: renk aralığına eşit dağılmış örnekler).
    public static func kOrtalama(_ renkler: [Renk], k: Int, tur: Int = 20) -> (merkezler: [Renk], etiketler: [Int]) {
        guard !renkler.isEmpty, k > 0 else { return ([], []) }
        let kk = min(k, renkler.count)
        let sirali = renkler.enumerated().sorted { $0.element.sum() < $1.element.sum() }
        var m: [Renk] = (0..<kk).map { sirali[(($0 * 2 + 1) * sirali.count) / (2 * kk)].element }
        var e = [Int](repeating: 0, count: renkler.count)
        for _ in 0..<tur {
            var degisti = false
            for (i, r) in renkler.enumerated() {
                var en = 0, enD = Double.infinity
                for (j, c) in m.enumerated() {
                    let d = ((r - c) * (r - c)).sum()
                    if d < enD { enD = d; en = j }
                }
                if e[i] != en { e[i] = en; degisti = true }
            }
            var top = [Renk](repeating: .zero, count: kk), say = [Int](repeating: 0, count: kk)
            for (i, r) in renkler.enumerated() { top[e[i]] += r; say[e[i]] += 1 }
            for j in 0..<kk where say[j] > 0 { m[j] = top[j] / Double(say[j]) }
            if !degisti { break }
        }
        return (m, e)
    }

    /// Izgarada komşu iki hücre farklı malzemedeyse aradaki kenar o iki malzemenin sınırıdır (ör. çim–taş yol = bordür).
    /// - Returns: [("A|B", metre)] — adlar alfabetik sıralı.
    public static func sinirUzunluklari(hucreler: [Nokta], adlar: [String], hucre: Double) -> [String: Double] {
        var harita = [String: String]()
        func anahtar(_ p: Nokta) -> String { "\(Int((p.x / hucre).rounded(.down)))_\(Int((p.z / hucre).rounded(.down)))" }
        func ij(_ p: Nokta) -> (Int, Int) { (Int((p.x / hucre).rounded(.down)), Int((p.z / hucre).rounded(.down))) }
        for (p, a) in zip(hucreler, adlar) { harita[anahtar(p)] = a }
        var sonuc = [String: Double]()
        for (p, a) in zip(hucreler, adlar) {
            let (i, j) = ij(p)
            for (di, dj) in [(1, 0), (0, 1)] {
                guard let b = harita["\(i + di)_\(j + dj)"], b != a else { continue }
                let k = [a, b].sorted().joined(separator: "|")
                sonuc[k, default: 0] += hucre
            }
        }
        return sonuc
    }
}
