import Foundation

// Sahada sağlamlık için ek kurallar: otomatik kot ızgarası, köşeye yapışma, şeritle ölçek düzeltmesi,
// konseptte yeni obje adaylarını bulma. Hepsi saf hesap; testlerle sınanır.

/// Yürürken toplanan ARKit özellik noktalarından zemin kotu ızgarası.
/// Kural: bir hücrenin kotu, içine düşen noktaların ortancasıdır; ama yalnızca elle ölçülen zemine
/// (köşe + kot noktaları) `tolerans` kadar yakın noktalar sayılır — çalı, duvar, mobilya üstündeki noktalar elenir.
/// Az noktalı hücre (gürültülü) kullanılmaz. Böylece otomatik kot, elle ölçümü bozmaz, sadece aradaki boşlukları doldurur.
public enum KotIzgarasi {
    public static func olustur(bulut: [Nokta], sinir: [Nokta], elle: [Nokta],
                               hucre: Double = 0.5, tolerans: Double = 0.25, enAzNokta: Int = 6) -> [Nokta] {
        guard sinir.count >= 3, !elle.isEmpty, hucre > 0 else { return [] }
        var kovalar = [String: [Double]]()
        var merkezler = [String: (Double, Double)]()
        for p in bulut {
            guard ZeminAgi.icinde(p.x, p.z, sinir) else { continue }
            let beklenen = ZeminAgi.yukseklik(p.x, p.z, elle)
            guard abs(p.y - beklenen) <= tolerans else { continue }
            let i = Int((p.x / hucre).rounded(.down)), j = Int((p.z / hucre).rounded(.down))
            let k = "\(i)_\(j)"
            kovalar[k, default: []].append(p.y)
            merkezler[k] = ((Double(i) + 0.5) * hucre, (Double(j) + 0.5) * hucre)
        }
        var sonuc: [Nokta] = []
        for (k, ys) in kovalar where ys.count >= enAzNokta {
            let s = ys.sorted()
            let ortanca = s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
            let (x, z) = merkezler[k]!
            // Elle ölçülen bir noktanın hücresiyse elle ölçüm kazanır.
            if elle.contains(where: { abs($0.x - x) < hucre / 2 && abs($0.z - z) < hucre / 2 }) { continue }
            sonuc.append(Nokta(x, ortanca, z))
        }
        return sonuc.sorted { ($0.x, $0.z) < ($1.x, $1.z) }
    }
}

/// Köşeye yapışma: duvar/bordür gibi dikey yüzeyin zeminle kesiştiği çizgiye (ve iki çizginin köşesine).
public enum Yapisma {
    public struct DikeyDuzlem {
        public let nokta: Nokta
        public let normal: Nokta   // yatay birim vektör
        public init(nokta: Nokta, normal: Nokta) {
            self.nokta = nokta
            var n = normal
            n.y = 0
            self.normal = birim(n)
        }
    }

    public enum Tur: Equatable { case yok, cizgi, kose }

    /// Nişangâh bir duvar dibine `esik` kadar yakınsa o çizgiye, iki duvar dibinin kesişimine yakınsa köşeye taşınır.
    public static func yapistir(_ p: Nokta, duzlemler: [DikeyDuzlem], esik: Double = 0.12) -> (Nokta, Tur) {
        let yakinlar = duzlemler
            .map { d -> (DikeyDuzlem, Double) in (d, ic(p - d.nokta, d.normal)) }
            .filter { abs($0.1) <= esik }
            .sorted { abs($0.1) < abs($1.1) }
        guard let ilk = yakinlar.first else { return (p, .yok) }
        // İki farklı yönlü duvar: köşe (yatay düzlemde iki çizginin kesişimi).
        for ikinci in yakinlar.dropFirst() {
            let n1 = ilk.0.normal, n2 = ikinci.0.normal
            let det = n1.x * n2.z - n1.z * n2.x
            guard abs(det) > 0.5 else { continue } // yaklaşık dik değilse köşe sayma
            let c1 = ic(ilk.0.nokta, n1), c2 = ic(ikinci.0.nokta, n2)
            let x = (c1 * n2.z - c2 * n1.z) / det
            let z = (n1.x * c2 - n2.x * c1) / det
            let k = Nokta(x, p.y, z)
            if Olcum.yatayMesafe(k, p) <= esik * 1.5 { return (k, .kose) }
        }
        return (p - ilk.0.normal * ilk.1, .cizgi)
    }
}

/// Şeritle ölçek düzeltmesi: büyük alanda telefonun birikmiş ölçek kayması, şeritle ölçülen kenarlardan düzeltilir.
/// s = Σ(şerit·ölçülen) / Σ(ölçülen²)  (en küçük kareler). Düzeltme ancak en az 2 kenar varsa ve
/// düzeltmeden sonra her kenar 3 cm içine giriyorsa uygulanır; aksi halde sorun ölçekte değil, o kenardadır.
public enum OlcekDuzeltme {
    public struct Sonuc: Equatable {
        public let katsayi: Double
        public let kalanlar: [Double]   // düzeltme sonrası (ölçülen·s − şerit)
        public let uygulanabilir: Bool
    }

    public static let enAzKenar = 2
    public static let enFazlaKalan = 0.03
    public static let enFazlaDegisim = 0.03 // %3'ten büyük ölçek hatası beklenmez → ölçüm hatası işareti

    public static func hesapla(olculen: [Double], serit: [Double]) -> Sonuc? {
        guard olculen.count == serit.count, !olculen.isEmpty else { return nil }
        let pay = zip(olculen, serit).reduce(0) { $0 + $1.0 * $1.1 }
        let payda = olculen.reduce(0) { $0 + $1 * $1 }
        guard payda > 0 else { return nil }
        let s = pay / payda
        let k = zip(olculen, serit).map { $0 * s - $1 }
        let uygun = olculen.count >= enAzKenar && k.allSatisfy { abs($0) <= enFazlaKalan } && abs(s - 1) <= enFazlaDegisim
        return Sonuc(katsayi: s, kalanlar: k, uygulanabilir: uygun)
    }

    /// Şerit farkının sebebi: köşe payı mı (her kenar sabit miktar kısa: noktalar köşenin içinden konmuş)
    /// yoksa ölçek kayması mı (fark kenar boyuyla orantılı)? İkisi aynı belirtiyi verir; hangisi şerit
    /// ölçülerini daha iyi açıklıyorsa o önerilir. Belirsizse köşe payı tercih edilir: ölçek düzeltmesi
    /// ölçülmeyen uzun kenarlara da yayılır, yanlışsa büyük hata yapar.
    public enum Oneri: Equatable {
        case yok
        case kosePayi(Double)   // metre (köşelere dik uzaklık); her kenar 2×pay uzar
        case olcek(Double)
    }

    public static func oneri(olculen: [Double], serit: [Double]) -> Oneri {
        guard olculen.count == serit.count, olculen.count >= enAzKenar else { return .yok }
        let farklar = zip(serit, olculen).map { $0 - $1 }
        let pay = farklar.reduce(0, +) / Double(farklar.count) / 2
        let payKalan = farklar.map { abs($0 - 2 * pay) }.max() ?? 0
        guard let o = hesapla(olculen: olculen, serit: serit) else { return .yok }
        let olcekKalan = o.kalanlar.map(abs).max() ?? 0
        if farklar.allSatisfy({ abs($0) <= Dogrulama.iyiSinir }) { return .yok } // zaten 3 cm içinde
        if payKalan <= enFazlaKalan, pay > 0.005, payKalan <= olcekKalan + 0.005 { return .kosePayi(pay) }
        if o.uygulanabilir { return .olcek(o.katsayi) }
        return .yok
    }

    /// Noktayı `merkez` etrafında ölçekler.
    public static func uygula(_ p: Nokta, merkez: Nokta, katsayi: Double) -> Nokta { merkez + (p - merkez) * katsayi }
}

/// Konseptte yeni obje adayları: fotoğraf ile konsept arasında belirgin renk farkı olan, dikey (boyu enine yakın
/// ya da büyük) bölgeler. Her bölgenin en alt orta noktası objenin zemine değdiği yer kabul edilir.
public enum ObjeAdayi {
    public struct Aday: Equatable {
        public let u: Double   // 0…1, taban noktası
        public let v: Double
        public let boyOrani: Double   // bölge yüksekliği / görüntü yüksekliği
    }

    /// - Parameters:
    ///   - fark: w×h ızgarada her hücrenin renk farkı (0…1), satır satır (üstten alta).
    public static func bul(fark: [Double], w: Int, h: Int, esik: Double = 0.18, enAzAlan: Double = 0.004,
                           enAzDikeylik: Double = 0.8) -> [Aday] {
        guard fark.count == w * h, w > 0, h > 0 else { return [] }
        var isaret = fark.map { $0 >= esik }
        var adaylar: [Aday] = []
        for bas in 0..<(w * h) where isaret[bas] {
            var yigin = [bas]
            isaret[bas] = false
            var x0 = w, x1 = 0, y0 = h, y1 = 0, n = 0
            var altX = 0.0, altN = 0
            var hucreler: [Int] = []
            while let c = yigin.popLast() {
                let x = c % w, y = c / w
                hucreler.append(c)
                n += 1
                x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
                for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let nx = x + dx, ny = y + dy
                    guard nx >= 0, nx < w, ny >= 0, ny < h else { continue }
                    let k = ny * w + nx
                    if isaret[k] { isaret[k] = false; yigin.append(k) }
                }
            }
            let alan = Double(n) / Double(w * h)
            let bw = Double(x1 - x0 + 1), bh = Double(y1 - y0 + 1)
            guard alan >= enAzAlan, bh / bw >= enAzDikeylik else { continue }
            for c in hucreler where c / w >= y1 - max(1, Int(bh * 0.1)) {
                altX += Double(c % w)
                altN += 1
            }
            let u = (altX / Double(max(altN, 1)) + 0.5) / Double(w)
            adaylar.append(Aday(u: u, v: (Double(y1) + 1) / Double(h), boyOrani: bh / Double(h)))
        }
        return adaylar.sorted { $0.boyOrani > $1.boyOrani }
    }
}

/// Hızlı ters mesafe ağırlıklı kot tahmini: noktalar 1 m'lik hücrelere dizinlenir, sorgu yalnızca yakın
/// hücrelere bakar (binlerce otomatik kot noktasında da telefonda akıcı kalsın diye).
public struct YerelIDW {
    private let x: [Double], z: [Double], y: [Double]
    private let dizin: [Int64: [Int]]
    private let boy: Double

    public init(_ noktalar: [Nokta], hucre: Double = 1.0) {
        x = noktalar.map(\.x); z = noktalar.map(\.z); y = noktalar.map(\.y)
        boy = hucre
        var d = [Int64: [Int]]()
        for (i, p) in noktalar.enumerated() { d[YerelIDW.anahtar(p.x, p.z, hucre), default: []].append(i) }
        dizin = d
    }

    static func anahtar(_ x: Double, _ z: Double, _ h: Double) -> Int64 {
        (Int64((x / h).rounded(.down)) << 32) ^ (Int64((z / h).rounded(.down)) & 0xFFFF_FFFF)
    }

    /// (x, z) noktasındaki kot. En az 4 komşu bulunana kadar arama halkası büyür (en çok 6 m), bulunamazsa tüm noktalar.
    public func deger(_ px: Double, _ pz: Double) -> Double {
        guard !x.isEmpty else { return 0 }
        let ci = Int64((px / boy).rounded(.down)), cj = Int64((pz / boy).rounded(.down))
        var secilen: [Int] = []
        var r: Int64 = 1
        while r <= 6 {
            secilen.removeAll(keepingCapacity: true)
            for i in (ci - r)...(ci + r) { for j in (cj - r)...(cj + r) {
                if let l = dizin[(i << 32) ^ (j & 0xFFFF_FFFF)] { secilen += l }
            } }
            if secilen.count >= 4 { break }
            r += 1
        }
        if secilen.count < 4 { secilen = Array(x.indices) }
        var pay = 0.0, payda = 0.0
        for i in secilen {
            let d2 = (x[i] - px) * (x[i] - px) + (z[i] - pz) * (z[i] - pz)
            if d2 < 1e-4 { return y[i] }
            pay += y[i] / d2
            payda += 1 / d2
        }
        return pay / payda
    }
}
