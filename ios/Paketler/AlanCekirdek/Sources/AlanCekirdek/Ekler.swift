import Foundation

/// Fiyat teklifi: metraj × birim fiyat, işçilik ve KDV.
public enum Teklif {
    public struct Kalem: Equatable {
        public var ad: String
        public var miktar: Double
        public var birim: String
        public var birimFiyat: Double
        public init(ad: String, miktar: Double, birim: String, birimFiyat: Double) {
            self.ad = ad; self.miktar = miktar; self.birim = birim; self.birimFiyat = birimFiyat
        }
        public var tutar: Double { yuvarla(miktar * birimFiyat) }
    }

    public struct Ozet: Equatable {
        public let araToplam: Double
        public let iscilik: Double
        public let kdv: Double
        public let genelToplam: Double
    }

    /// İşçilik ara toplamın yüzdesi; KDV (ara toplam + işçilik) üzerinden.
    public static func ozet(_ kalemler: [Kalem], iscilikYuzde: Double, kdvYuzde: Double) -> Ozet {
        let ara = yuvarla(kalemler.reduce(0) { $0 + $1.tutar })
        let isc = yuvarla(ara * max(0, iscilikYuzde) / 100)
        let kdv = yuvarla((ara + isc) * max(0, kdvYuzde) / 100)
        return Ozet(araToplam: ara, iscilik: isc, kdv: kdv, genelToplam: yuvarla(ara + isc + kdv))
    }

    static func yuvarla(_ x: Double) -> Double { (x * 100).rounded() / 100 }
}

/// Bitki büyümesi (görsel tahmin): dikimdeki boya göre yıllar sonraki katsayı.
public enum Buyume {
    public static func katsayi(yillikArtis: Double, enFazla: Double, yil: Double) -> Double {
        min(max(1, enFazla), 1 + max(0, yillikArtis) * max(0, yil))
    }
}

/// Konsept görselinde, sahaya konan bir objenin kapladığı bölge (dik fotoğraf, 0…1).
public enum ObjeMaskesi {
    public struct Bolge: Equatable {
        public let u0: Double, v0: Double, u1: Double, v1: Double
    }

    /// Objenin kutusunun (taban merkezi, yarıçap, boy) köşelerinin izdüşümünü çevreleyen dikdörtgen.
    /// Kameranın arkasında ya da görüntünün dışındaysa nil.
    public static func bolge(kamera: FotoKamerasi, taban: Nokta, boy: Double, yaricap: Double, pay: Double = 0.01) -> Bolge? {
        var us: [Double] = [], vs: [Double] = []
        for dx in [-1.0, 0, 1] {
            for dz in [-1.0, 0, 1] {
                for y in [0.0, boy * 0.5, boy] {
                    if let (u, v) = kamera.portreUV(taban + Nokta(dx * yaricap, y, dz * yaricap)) { us.append(u); vs.append(v) }
                }
            }
        }
        guard let ua = us.min(), let ub = us.max(), let va = vs.min(), let vb = vs.max() else { return nil }
        let b = Bolge(u0: max(0, ua - pay), v0: max(0, va - pay), u1: min(1, ub + pay), v1: min(1, vb + pay))
        guard b.u1 > b.u0, b.v1 > b.v0 else { return nil }
        return b
    }
}

/// Maskelenen pikselleri çevresindeki renklerle doldurur (itme–çekme: çok çözünürlüklü ağırlıklı ortalama).
/// `p`: satır satır, piksel başına `kanal` sayı. Maskesiz pikseller değişmez.
public enum Dolgu {
    public static func doldur(_ p: inout [Float], w: Int, h: Int, kanal k: Int, maske: [Bool]) {
        guard w > 0, h > 0, p.count == w * h * k, maske.count == w * h, maske.contains(true) else { return }
        guard maske.contains(false) else { return }
        // Yalnız maskenin çevresi işlenir (maske kutusu + bir kutu boyu pay): büyük görüntüde hızlı.
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h { for x in 0..<w where maske[y * w + x] {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        } }
        let pay = max(maxX - minX + 1, maxY - minY + 1, 16)
        let x0 = max(0, minX - pay), x1 = min(w, maxX + 1 + pay), y0 = max(0, minY - pay), y1 = min(h, maxY + 1 + pay)
        if x1 - x0 < w || y1 - y0 < h {
            let cw = x1 - x0, ch = y1 - y0
            var cp = [Float](repeating: 0, count: cw * ch * k), cm = [Bool](repeating: false, count: cw * ch)
            for y in 0..<ch { for x in 0..<cw {
                let i = (y + y0) * w + (x + x0), o = y * cw + x
                cm[o] = maske[i]
                for j in 0..<k { cp[o * k + j] = p[i * k + j] }
            } }
            doldurTam(&cp, w: cw, h: ch, k: k, maske: cm)
            for y in 0..<ch { for x in 0..<cw where cm[y * cw + x] {
                let i = (y + y0) * w + (x + x0), o = y * cw + x
                for j in 0..<k { p[i * k + j] = cp[o * k + j] }
            } }
            return
        }
        doldurTam(&p, w: w, h: h, k: k, maske: maske)
    }

    static func doldurTam(_ p: inout [Float], w: Int, h: Int, k: Int, maske: [Bool]) {
        // Seviye 0: önçarpımlı renk + ağırlık
        var renk = [[Float]](), agirlik = [[Float]](), boy = [(Int, Int)]()
        var c = p, a = maske.map { $0 ? Float(0) : 1 }
        for i in 0..<(w * h) where a[i] == 0 { for j in 0..<k { c[i * k + j] = 0 } }
        renk.append(c); agirlik.append(a); boy.append((w, h))
        // İtme: yarı çözünürlüğe topla
        while boy.last!.0 > 1 || boy.last!.1 > 1 {
            let (lw, lh) = boy.last!, cc = renk.last!, aa = agirlik.last!
            let nw = (lw + 1) / 2, nh = (lh + 1) / 2
            var nc = [Float](repeating: 0, count: nw * nh * k), na = [Float](repeating: 0, count: nw * nh)
            for y in 0..<nh { for x in 0..<nw {
                var at: Float = 0
                let o = y * nw + x
                for dy in 0...1 { for dx in 0...1 {
                    let xx = 2 * x + dx, yy = 2 * y + dy
                    guard xx < lw, yy < lh else { continue }
                    let i = yy * lw + xx
                    at += aa[i]
                    for j in 0..<k { nc[o * k + j] += cc[i * k + j] }   // önce toplam
                } }
                let yeni = min(1, at)
                na[o] = yeni
                if at > 0 { for j in 0..<k { nc[o * k + j] = nc[o * k + j] / at * yeni } }
            } }
            renk.append(nc); agirlik.append(na); boy.append((nw, nh))
        }
        // Çekme: en kaba seviyeden aşağı, eksik ağırlığı üst seviyenin (çift doğrusal) rengiyle tamamla
        var l = renk.count - 2
        while l >= 0 {
            let (lw, lh) = boy[l], (uw, uh) = boy[l + 1], ust = renk[l + 1], ua = agirlik[l + 1]
            for y in 0..<lh { for x in 0..<lw {
                let i = y * lw + x
                let eksik = 1 - agirlik[l][i]
                guard eksik > 0 else { continue }
                let fx = min(max((Float(x) + 0.5) / 2 - 0.5, 0), Float(uw - 1)), fy = min(max((Float(y) + 0.5) / 2 - 0.5, 0), Float(uh - 1))
                let x0 = Int(fx), y0 = Int(fy), x1 = min(x0 + 1, uw - 1), y1 = min(y0 + 1, uh - 1)
                let tx = fx - Float(x0), ty = fy - Float(y0)
                let o00 = y0 * uw + x0, o10 = y0 * uw + x1, o01 = y1 * uw + x0, o11 = y1 * uw + x1
                let w00 = (1 - tx) * (1 - ty), w10 = tx * (1 - ty), w01 = (1 - tx) * ty, w11 = tx * ty
                let b00 = ua[o00] > 0 ? 1 / ua[o00] : 0, b10 = ua[o10] > 0 ? 1 / ua[o10] : 0
                let b01 = ua[o01] > 0 ? 1 / ua[o01] : 0, b11 = ua[o11] > 0 ? 1 / ua[o11] : 0
                for j in 0..<k {
                    let deger = ust[o00 * k + j] * b00 * w00 + ust[o10 * k + j] * b10 * w10
                              + ust[o01 * k + j] * b01 * w01 + ust[o11 * k + j] * b11 * w11
                    renk[l][i * k + j] += eksik * deger
                }
                agirlik[l][i] = 1
            } }
            l -= 1
        }
        for i in 0..<(w * h) where maske[i] { for j in 0..<k { p[i * k + j] = renk[0][i * k + j] } }
    }
}
