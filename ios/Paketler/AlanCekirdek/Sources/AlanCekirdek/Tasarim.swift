import Foundation

// KATMAN 0 · Tasarım motoru (ekransız, test edilir).
// Ekrandaki her çizim aracı buraya iner: parmak izi → ölçülen sınırın içinde kalan bölge(ler).
// Metraj da buradan çıkar; ekran yalnızca gösterir.

public enum Cizim {
    /// Elle çizilen bölgelerin köşe sadeleştirme payı (m). El çizimi milimetrik değildir; köşe sayısı az kalsın.
    public static let elTolerans = 0.08

    /// Parmak titremesini alır: 3'lü kayan ortalama, sonra yakın noktalar atılır.
    public static func yumusat(_ iz: [Bolge.N2], enAz: Double = 0.05) -> [Bolge.N2] {
        guard iz.count > 2 else { return iz }
        var o: [Bolge.N2] = [iz[0]]
        for i in 1..<(iz.count - 1) {
            o.append(((iz[i - 1].x + iz[i].x + iz[i + 1].x) / 3, (iz[i - 1].y + iz[i].y + iz[i + 1].y) / 3))
        }
        o.append(iz[iz.count - 1])
        var s: [Bolge.N2] = [o[0]]
        for p in o.dropFirst() {
            let q = s[s.count - 1]
            if ((p.x - q.x) * (p.x - q.x) + (p.y - q.y) * (p.y - q.y)).squareRoot() >= enAz { s.append(p) }
        }
        if let l = o.last, s.count > 1, s[s.count - 1] != l { s.append(l) }
        return s
    }

    /// Kalemle çevresi çizilen alan: sınırın dışına taşan kısım kesilir.
    public static func alan(iz: [Bolge.N2], sinir: [Bolge.N2]) -> [[Bolge.N2]] {
        let c = yumusat(iz)
        guard c.count >= 3 else { return [] }
        return Bolge.izgaraBolgesi(sinir: sinir, tolerans: elTolerans) { Bolge.icinde($0, c) }
    }

    /// Ortasından çizgi çekilen yol (genişlik metre): uçlar yuvarlak, sınırla kesilir.
    public static func yol(iz: [Bolge.N2], genislik: Double, sinir: [Bolge.N2], yumusatilsin: Bool = true) -> [[Bolge.N2]] {
        let c = yumusatilsin ? yumusat(iz) : iz
        guard !c.isEmpty, genislik > 0 else { return [] }
        return Bolge.izgaraBolgesi(sinir: sinir, tolerans: elTolerans) { Bolge.cizgiyeUzaklik($0, c) <= genislik / 2 }
    }

    /// Kırık çizginin uzunluğu (m).
    public static func uzunluk(_ c: [Bolge.N2]) -> Double {
        guard c.count > 1 else { return 0 }
        var t = 0.0
        for i in 1..<c.count {
            let dx: Double = c[i].x - c[i - 1].x
            let dy: Double = c[i].y - c[i - 1].y
            t += (dx * dx + dy * dy).squareRoot()
        }
        return t
    }

    /// Fotoğrafın üstünde işaretlenen yer → plan bölgesi.
    /// `uv`: plan noktasının fotoğraftaki yeri (0…1, görünmüyorsa nil). `isaretli`: fotoğraftaki o yer işaretlendi mi.
    public static func fotodan(sinir: [Bolge.N2], uv: (Bolge.N2) -> (Double, Double)?,
                               isaretli: (Double, Double) -> Bool) -> [[Bolge.N2]] {
        Bolge.izgaraBolgesi(sinir: sinir, tolerans: elTolerans) { p in
            guard let (u, v) = uv(p), (0...1).contains(u), (0...1).contains(v) else { return false }
            return isaretli(u, v)
        }
    }

    /// 2B noktanın kırık çizgiye uzaklığı (fotoğraf koordinatında fırça için).
    public static func uzaklik(_ q: Bolge.N2, _ c: [Bolge.N2]) -> Double { Bolge.cizgiyeUzaklik(q, c) }
}

public enum Metraj {
    /// Bir bölgenin metraja giren bilgisi (alan: üstteki bölgelerin örttüğü düşülmüş, görünen alan).
    public struct Girdi {
        public let ad: String
        public let alan: Double
        public let cevre: Double
        public let bordur: String?
        public let yukseklik: Double
        public init(ad: String, alan: Double, cevre: Double, bordur: String? = nil, yukseklik: Double = 0) {
            self.ad = ad; self.alan = alan; self.cevre = cevre; self.bordur = bordur; self.yukseklik = yukseklik
        }
    }

    /// Aynı malzeme tek kalemde toplanır; bordür metre, yükseltilmiş yan yüzü m², objeler adet.
    public static func kalemler(_ g: [Girdi], objeler: [String] = [], yanYuzAdi: String = "Yükseltilmiş yatak / basamak yan yüzü",
                                adet: String = "adet") -> [Teklif.Kalem] {
        func y(_ v: Double) -> Double { (v * 100).rounded() / 100 }
        var m2: [String: Double] = [:], sira: [String] = []
        var bordur: [String: Double] = [:]
        var yan = 0.0
        for b in g where b.alan > 0.005 {
            if m2[b.ad] == nil { sira.append(b.ad) }
            m2[b.ad, default: 0] += b.alan
            if let bd = b.bordur { bordur[bd, default: 0] += b.cevre }
            if b.yukseklik > 0.015 { yan += b.cevre * b.yukseklik }
        }
        var l = sira.map { Teklif.Kalem(ad: $0, miktar: y(m2[$0]!), birim: "m²", birimFiyat: 0) }
        l += bordur.keys.sorted().map { Teklif.Kalem(ad: $0, miktar: y(bordur[$0]!), birim: "m", birimFiyat: 0) }
        if yan > 0 { l.append(Teklif.Kalem(ad: yanYuzAdi, miktar: y(yan), birim: "m²", birimFiyat: 0)) }
        let sayi = Dictionary(grouping: objeler, by: { $0 })
        l += sayi.keys.sorted().map { Teklif.Kalem(ad: $0, miktar: Double(sayi[$0]!.count), birim: adet, birimFiyat: 0) }
        return l
    }
}

/// GPT'nin görselle birlikte verdiği ölçülü malzeme listesini okur.
/// Beklenen satır: "Malzeme adı | miktar | birim" (birim: m², m, adet). "MALZEME LİSTESİ" ile "LİSTE SONU" arası;
/// işaretler yoksa "|" içeren tüm satırlar okunur. Ondalık virgül ya da nokta olabilir.
public enum MalzemeListesi {
    public static func coz(_ metin: String) -> [Teklif.Kalem] {
        var satirlar = metin.components(separatedBy: .newlines)
        if let a = satirlar.firstIndex(where: { $0.uppercased().contains("MALZEME LİSTESİ") || $0.uppercased().contains("MALZEME LISTESI") }) {
            satirlar = Array(satirlar[(a + 1)...])
        }
        if let s = satirlar.firstIndex(where: { $0.uppercased().contains("LİSTE SONU") || $0.uppercased().contains("LISTE SONU") }) {
            satirlar = Array(satirlar[..<s])
        }
        var l: [Teklif.Kalem] = []
        for satir in satirlar {
            var p: [String]
            if satir.contains("|") {
                p = satir.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            } else {
                // Tablo kopyalanınca sütunlar sekme ya da boşluk olur: son iki parça miktar ve birim, kalanı ad
                let t = satir.split(whereSeparator: { $0 == "\t" || $0 == " " }).map(String.init).filter { !$0.isEmpty }
                guard t.count >= 3, sayi(t[t.count - 2]) != nil else { continue }
                p = [t.dropLast(2).joined(separator: " "), t[t.count - 2], t[t.count - 1]]
            }
            guard p.count >= 3 else { continue }
            let ad = p[0].trimmingCharacters(in: CharacterSet(charactersIn: "-*• ").union(.whitespaces))
            guard !ad.isEmpty, ad.lowercased() != "malzeme", ad.lowercased() != "malzeme adı",
                  let miktar = sayi(p[1]), miktar > 0 else { continue }
            l.append(Teklif.Kalem(ad: ad, miktar: miktar, birim: birim(p[2]), birimFiyat: 0))
        }
        return l
    }

    static func sayi(_ s: String) -> Double? {
        guard s.contains(where: \.isNumber) else { return nil }
        var t = s.filter { "0123456789.,".contains($0) }
        if t.contains(",") { t = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") }
        return Double(t)
    }

    static func birim(_ s: String) -> String {
        let b = s.lowercased().replacingOccurrences(of: " ", with: "")
        if b.hasPrefix("m2") || b.hasPrefix("m²") || b.contains("metrekare") { return "m²" }
        if b.hasPrefix("m3") || b.hasPrefix("m³") { return "m³" }
        if b == "m" || b.hasPrefix("mt") || b.contains("metre") { return "m" }
        if b.contains("adet") || b.contains("tane") || b == "ad" { return "adet" }
        return s.trimmingCharacters(in: .whitespaces)
    }
}
