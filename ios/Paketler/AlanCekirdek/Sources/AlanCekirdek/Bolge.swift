import Foundation

/// Tasarım bölgeleri (karo, çim, çakıl…): plan düzleminde çokgenler. Plan ekseni ölçümdeki gibi:
/// P1 başlangıç, u ekseni P1→P2 yönünde, v ekseni ona dik (yukarıdan bakınca sola).
public enum Bolge {
    public typealias N2 = Kesim.N2

    public struct Eksen {
        public let o: N2, u: N2, v: N2

        public init(sinir: [Nokta]) {
            let a = sinir.first ?? Nokta(0, 0, 0)
            let b = sinir.count > 1 ? sinir[1] : a + Nokta(1, 0, 0)
            var dx = b.x - a.x, dz = b.z - a.z
            let l = max((dx * dx + dz * dz).squareRoot(), 1e-9)
            dx /= l; dz /= l
            o = (a.x, a.z); u = (dx, dz); v = (dz, -dx)
        }

        public func plana(_ x: Double, _ z: Double) -> N2 {
            let d = (x - o.x, z - o.y)
            return (d.0 * u.x + d.1 * u.y, d.0 * v.x + d.1 * v.y)
        }

        public func dunyaya(_ p: N2) -> (x: Double, z: Double) {
            (o.x + u.x * p.x + v.x * p.y, o.y + u.y * p.x + v.y * p.y)
        }
    }

    // MARK: - Temel geometri

    public static func alan(_ p: [N2]) -> Double { abs(Kesim.alanIsareti(p)) }

    public static func cevre(_ p: [N2], kapali: Bool = true) -> Double {
        guard p.count > 1 else { return 0 }
        var t = 0.0
        for i in 0..<(kapali ? p.count : p.count - 1) {
            let a = p[i], b = p[(i + 1) % p.count]
            t += ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot()
        }
        return t
    }

    public static func icinde(_ q: N2, _ c: [N2]) -> Bool {
        var ic = false
        var j = c.count - 1
        for i in 0..<c.count {
            let a = c[i], b = c[j]
            if (a.y > q.y) != (b.y > q.y), q.x < (b.x - a.x) * (q.y - a.y) / (b.y - a.y) + a.x { ic.toggle() }
            j = i
        }
        return ic
    }

    public static func saatTersi(_ p: [N2]) -> [N2] { Kesim.alanIsareti(p) >= 0 ? p : p.reversed() }

    /// Çokgenin dışbükey bir kırpıcıyla kesişimi (Sutherland–Hodgman). Konu içbükey olabilir.
    public static func kesisim(_ konu: [N2], disbukey kirpici: [N2]) -> [N2] {
        let k = saatTersi(kirpici)
        var cikti = konu
        guard k.count >= 3 else { return [] }
        for i in 0..<k.count {
            let a = k[i], b = k[(i + 1) % k.count]
            func ic(_ p: N2) -> Bool { (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) >= -1e-12 }
            func kes(_ p: N2, _ q: N2) -> N2 {
                let d1 = (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
                let d2 = (b.x - a.x) * (q.y - a.y) - (b.y - a.y) * (q.x - a.x)
                let t = d1 / (d1 - d2)
                return (p.x + (q.x - p.x) * t, p.y + (q.y - p.y) * t)
            }
            let girdi = cikti
            cikti = []
            guard !girdi.isEmpty else { break }
            var s = girdi.last!
            for e in girdi {
                if ic(e) {
                    if !ic(s) { cikti.append(kes(s, e)) }
                    cikti.append(e)
                } else if ic(s) {
                    cikti.append(kes(s, e))
                }
                s = e
            }
        }
        return cikti
    }

    // MARK: - Hazır şekiller

    /// Sınırın `kenar`. kenarı boyunca içe doğru `genislik` metrelik şerit (sınırla kırpılmış).
    public static func kenarSeridi(_ sinir: [N2], kenar i: Int, genislik w: Double) -> [N2] {
        let s = saatTersi(sinir)
        // saatTersi ters çevirdiyse kenar indeksini koru: aynı iki köşeyi bul
        let a0 = sinir[i % sinir.count], b0 = sinir[(i + 1) % sinir.count]
        var dx = b0.x - a0.x, dy = b0.y - a0.y
        let l = max((dx * dx + dy * dy).squareRoot(), 1e-9)
        dx /= l; dy /= l
        var n = (-dy, dx)                                    // sol normal
        let orta = ((a0.x + b0.x) / 2 + n.0 * 1e-3, (a0.y + b0.y) / 2 + n.1 * 1e-3)
        if !icinde(orta, s) { n = (dy, -dx) }                // içe bakan normal
        // Kenarı biraz uzat ki köşelerde boşluk kalmasın; kırpma sınırla yapılır.
        let ua = (a0.x - dx * w, a0.y - dy * w), ub = (b0.x + dx * w, b0.y + dy * w)
        let dortgen: [N2] = [ua, ub, (ub.0 + n.0 * w, ub.1 + n.1 * w), (ua.0 + n.0 * w, ua.1 + n.1 * w)]
        return kesisim(s, disbukey: dortgen)
    }

    public static func dikdortgen(_ a: N2, _ b: N2) -> [N2] {
        [(min(a.x, b.x), min(a.y, b.y)), (max(a.x, b.x), min(a.y, b.y)), (max(a.x, b.x), max(a.y, b.y)), (min(a.x, b.x), max(a.y, b.y))]
    }

    public static func daire(_ m: N2, r: Double, n: Int = 36) -> [N2] {
        (0..<n).map { k in let a = 2 * Double.pi * Double(k) / Double(n); return (m.x + r * cos(a), m.y + r * sin(a)) }
    }

    // MARK: - Metraj

    /// Her bölgenin görünen alanı (m²): listede sonra gelen bölge öncekinin üstündedir; sınır dışı sayılmaz.
    /// Son eleman: hiçbir bölgenin örtmediği alan. Örnekleme ile (en çok ~300 bin nokta).
    public static func gorunurAlanlar(sinir: [N2], bolgeler: [[N2]]) -> [Double] {
        var sonuc = [Double](repeating: 0, count: bolgeler.count + 1)
        guard sinir.count >= 3 else { return sonuc }
        let toplam = alan(sinir)
        let adim = max(0.01, (toplam / 300_000).squareRoot())
        let x0 = sinir.map(\.x).min()!, x1 = sinir.map(\.x).max()!
        let y0 = sinir.map(\.y).min()!, y1 = sinir.map(\.y).max()!
        let kutular = bolgeler.map { b -> (Double, Double, Double, Double) in
            b.isEmpty ? (1, 0, 1, 0) : (b.map(\.x).min()!, b.map(\.x).max()!, b.map(\.y).min()!, b.map(\.y).max()!)
        }
        var y = y0 + adim / 2
        while y < y1 {
            var x = x0 + adim / 2
            while x < x1 {
                let q = (x, y)
                if icinde(q, sinir) {
                    var hangi = bolgeler.count
                    for k in stride(from: bolgeler.count - 1, through: 0, by: -1) {
                        let kt = kutular[k]
                        if x >= kt.0, x <= kt.1, y >= kt.2, y <= kt.3, icinde(q, bolgeler[k]) { hangi = k; break }
                    }
                    sonuc[hangi] += adim * adim
                }
                x += adim
            }
            y += adim
        }
        // Örnekleme hatasını gerçek sınır alanına göre düzelt
        let say = sonuc.reduce(0, +)
        if say > 0 { sonuc = sonuc.map { $0 * toplam / say } }
        return sonuc
    }

    // MARK: - Hücrelerden çokgen (konsept önerisi için)

    /// Dolu ızgara hücrelerinin (i, j) dış konturları; delikler atılır. `h`: hücre boyu.
    public static func hucrelerdenCokgen(_ hucreler: Set<[Int]>, h: Double) -> [[N2]] {
        // Her dolu hücrenin, boş komşuya bakan kenarlarını saat tersi yönde topla.
        var kenarlar: [[Int]: [[Int]]] = [:]   // başlangıç köşesi -> bitiş köşeleri
        func ekle(_ a: [Int], _ b: [Int]) { kenarlar[a, default: []].append(b) }
        for c in hucreler {
            let i = c[0], j = c[1]
            if !hucreler.contains([i, j - 1]) { ekle([i, j], [i + 1, j]) }
            if !hucreler.contains([i + 1, j]) { ekle([i + 1, j], [i + 1, j + 1]) }
            if !hucreler.contains([i, j + 1]) { ekle([i + 1, j + 1], [i, j + 1]) }
            if !hucreler.contains([i - 1, j]) { ekle([i, j + 1], [i, j]) }
        }
        var sonuc: [[N2]] = []
        while let bas = kenarlar.keys.first(where: { !(kenarlar[$0]?.isEmpty ?? true) }) {
            var halka: [[Int]] = [bas]
            var su = bas
            while true {
                guard var l = kenarlar[su], !l.isEmpty else { break }
                let sonraki = l.removeFirst()
                kenarlar[su] = l
                if sonraki == bas { break }
                halka.append(sonraki)
                su = sonraki
                if halka.count > 100_000 { break }
            }
            // Doğrusal köşeleri at
            var sade: [[Int]] = []
            for k in 0..<halka.count {
                let p = halka[(k + halka.count - 1) % halka.count], q = halka[k], r = halka[(k + 1) % halka.count]
                if (q[0] - p[0]) * (r[1] - q[1]) - (q[1] - p[1]) * (r[0] - q[0]) != 0 { sade.append(q) }
            }
            let c = sade.map { (Double($0[0]) * h, Double($0[1]) * h) }
            if c.count >= 3, Kesim.alanIsareti(c) > 0 { sonuc.append(c) }
        }
        return sonuc
    }

    /// Izgarayla bölge üretimi: sınırın içinde ve `icerir` koşulunu sağlayan hücreler → sadeleştirilmiş çokgen(ler).
    /// Elle çizim (kement), yol (çizgi + genişlik) ve sınırla kırpma için ortak, içbükey sınırda da doğru.
    public static func izgaraBolgesi(sinir: [N2], h: Double = 0.1, tolerans: Double = 0.06, icerir: (N2) -> Bool) -> [[N2]] {
        guard sinir.count >= 3, h > 0 else { return [] }
        let x0 = sinir.map(\.x).min()!, y0 = sinir.map(\.y).min()!
        let w = Int(((sinir.map(\.x).max()! - x0) / h).rounded(.up)), hh = Int(((sinir.map(\.y).max()! - y0) / h).rounded(.up))
        guard w > 0, hh > 0, w * hh <= 2_000_000 else { return [] }
        var hucre = Set<[Int]>()
        for j in 0..<hh { for i in 0..<w {
            let c = (x0 + (Double(i) + 0.5) * h, y0 + (Double(j) + 0.5) * h)
            if icinde(c, sinir), icerir(c) { hucre.insert([i, j]) }
        } }
        return hucrelerdenCokgen(hucre, h: h)
            .map { sadelestir($0.map { (x0 + $0.x, y0 + $0.y) }, tolerans: tolerans) }
            .filter { alan($0) >= h * h * 4 }
    }

    /// Noktanın çoklu çizgiye en kısa uzaklığı.
    public static func cizgiyeUzaklik(_ q: N2, _ c: [N2]) -> Double {
        guard let f = c.first else { return .infinity }
        if c.count == 1 { return ((q.x - f.x) * (q.x - f.x) + (q.y - f.y) * (q.y - f.y)).squareRoot() }
        var en = Double.infinity
        for i in 0..<(c.count - 1) {
            let a = c[i], b = c[i + 1]
            let dx = b.x - a.x, dy = b.y - a.y, l2 = dx * dx + dy * dy
            let t = l2 > 0 ? max(0, min(1, ((q.x - a.x) * dx + (q.y - a.y) * dy) / l2)) : 0
            let px = a.x + dx * t - q.x, py = a.y + dy * t - q.y
            en = min(en, (px * px + py * py).squareRoot())
        }
        return en
    }

    /// Kapalı çokgeni sadeleştirir (Douglas–Peucker): `tolerans` metreden az sapan köşeler atılır.
    public static func sadelestir(_ c: [N2], tolerans t: Double) -> [N2] {
        guard c.count > 4 else { return c }
        func dp(_ p: [N2]) -> [N2] {
            guard p.count > 2 else { return p }
            let a = p.first!, b = p.last!
            let dx = b.x - a.x, dy = b.y - a.y, l = max((dx * dx + dy * dy).squareRoot(), 1e-12)
            var en = 0.0, k = 0
            for i in 1..<(p.count - 1) {
                let d = abs((p[i].x - a.x) * dy - (p[i].y - a.y) * dx) / l
                if d > en { en = d; k = i }
            }
            if en <= t { return [a, b] }
            let sol = dp(Array(p[0...k])), sag = dp(Array(p[k...]))
            return Array(sol.dropLast()) + sag
        }
        // En uzak iki köşeden ikiye böl (kapalı çokgen)
        var uzak = 0, enUzak = 0.0
        for i in 1..<c.count {
            let d = (c[i].x - c[0].x) * (c[i].x - c[0].x) + (c[i].y - c[0].y) * (c[i].y - c[0].y)
            if d > enUzak { enUzak = d; uzak = i }
        }
        let ilk = dp(Array(c[0...uzak])), ikinci = dp(Array(c[uzak...]) + [c[0]])
        let sonuc = Array(ilk.dropLast()) + Array(ikinci.dropLast())
        return sonuc.count >= 3 ? sonuc : c
    }

    /// Etiket ızgarasında çoğunluk süzgeci (3×3): tek tük gürültü hücrelerini komşularının etiketine çevirir.
    public static func cogunlukSuzgeci(_ e: [Int], w: Int, h: Int, gecis: Int = 2) -> [Int] {
        var a = e
        for _ in 0..<gecis {
            var b = a
            for y in 0..<h { for x in 0..<w where a[y * w + x] >= 0 {
                var say: [Int: Int] = [:]
                for dy in -1...1 { for dx in -1...1 {
                    let xx = x + dx, yy = y + dy
                    guard xx >= 0, yy >= 0, xx < w, yy < h else { continue }
                    let v = a[yy * w + xx]
                    if v >= 0 { say[v, default: 0] += 1 }
                } }
                if let en = say.max(by: { $0.value < $1.value }), en.value >= 5 { b[y * w + x] = en.key }
            } }
            a = b
        }
        return a
    }

    // MARK: - Döşeme ağı

    /// Bölgeyi doku aralığına hizalı küçük hücrelere böler; her hücrede doku koordinatı 0…1 kalır
    /// (doku tekrarına gerek yok). `doku`: dokunun bir kopyasının plan üzerindeki boyu (u, v metre).
    /// `yukseklik(x, z)`: dünya koordinatında zemin yüksekliği. Dönüş: dünya konumları, uv (v plan v yönünde), üçgen dizini.
    public static func ag(cokgen: [N2], eksen: Eksen, doku: (Double, Double), hucreEnFazla: Double = 0.5,
                          yukseklik: (Double, Double) -> Double) -> (konum: [SIMD3<Double>], uv: [SIMD2<Double>], dizin: [UInt32]) {
        guard cokgen.count >= 3, doku.0 > 0, doku.1 > 0 else { return ([], [], []) }
        let n = max(1, Int((max(doku.0, doku.1) / hucreEnFazla).rounded(.up)))
        let dokuUzayi = cokgen.map { ($0.x / doku.0, $0.y / doku.1) }
        var konum: [SIMD3<Double>] = [], uv: [SIMD2<Double>] = [], dizin: [UInt32] = []
        for p in Kesim.parcalar(dokuUzayi, hucre: 1 / Double(n)) {
            let ti = Double(Int((Double(p.i) / Double(n)).rounded(.down)))
            let tj = Double(Int((Double(p.j) / Double(n)).rounded(.down)))
            for q in p.ucgenler {
                let plan = (q.x * doku.0, q.y * doku.1)
                let d = eksen.dunyaya(plan)
                konum.append(SIMD3<Double>(d.x, yukseklik(d.x, d.z), d.z))
                uv.append(SIMD2<Double>(min(1, max(0, q.x - ti)), min(1, max(0, q.y - tj))))
                dizin.append(UInt32(konum.count - 1))
            }
        }
        return (konum, uv, dizin)
    }
}
