import Foundation

/// GPT malzeme listesindeki bir kalemi 3B kütüphane modeline eşler (dürüst eşleme: karşılığı yoksa nil).
/// Türkçe ünsüz yumuşaması için kökler kullanılır: ağac/ağaç, koltu(k/ğu), dire(k/ği), kütü(k/ğü).
public enum DonatiEsleme {
    /// Sıra önemli: özel adlar genel sözcüklerden önce. Boş model = bilerek eşlenmez (ör. çıplak saksı: bitkinin kendi saksısıdır).
    static let tablo: [(String, String)] = [
        ("zeytin", "zeytin"), ("palmiye", "palmiye"), ("mazı", "mazi"), ("servi", "mazi"), ("göknar", "ph_goknar"),
        ("para ağac", "ph_pachira"), ("pachira", "ph_pachira"),
        ("lavanta", "lavanta"), ("eğrelti", "ph_egrelti"), ("sukulent", "ph_saksi_bitki_4"), ("sarkıcı", "ph_saksi_bitki_4"),
        ("kalatya", "ph_calathea"), ("calathea", "ph_calathea"), ("antoryum", "ph_anthurium"), ("anthurium", "ph_anthurium"),
        ("ortanca", "cali"), ("gül", "cali"), ("şimşir", "cali"), ("çalı", "cali"),
        ("ağac", "ph_kucuk_agac"), ("ağaç", "ph_kucuk_agac"), ("fidan", "ph_kucuk_agac"),
        ("tarh", "ph_saksi_kutu_3"), ("saksı", ""),
        ("şezlong", "sezlong"), ("bank", "ph_bank"), ("masa takım", "ph_masa_takimi"), ("bistro", "ph_masa_takimi"),
        ("fener", "ph_lamba_2"), ("aydınlatma dire", "ph_lamba_1"), ("bolar", "aydinlatma_bolar"),
        ("çeşme", "cesme"), ("pergola", "pergola"), ("kaya", "ph_kaya"), ("kütü", "ph_kutuk"),
        ("bitki", "ph_saksi_bitki_2"),
    ]

    public static func model(_ ad: String) -> String? {
        let a = ad.lowercased(with: Locale(identifier: "tr_TR"))
        guard let m = tablo.first(where: { gecer(a, $0.0) })?.1, !m.isEmpty else { return nil }
        return m
    }

    /// Kısa kökler (≤3 harf, ör. "gül") yalnız sözcük başında sayılır: "örgülü" gül değildir.
    static func gecer(_ a: String, _ kok: String) -> Bool {
        if kok.count > 3 { return a.contains(kok) }
        var i = a.startIndex
        while let r = a.range(of: kok, range: i..<a.endIndex) {
            if r.lowerBound == a.startIndex || !a[a.index(before: r.lowerBound)].isLetter { return true }
            i = a.index(after: r.lowerBound)
        }
        return false
    }

    /// Kalem adında yazılı boy (m): "100–120 cm" → 1.2, "1,5 m" → 1.5. Yazılı değilse nil.
    public static func yaziliBoy(_ ad: String) -> Double? {
        let a = ad.lowercased(with: Locale(identifier: "tr_TR"))
        let sayi = { (s: Substring) -> [Double] in
            s.split { !"0123456789.,".contains($0) }.compactMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
        }
        if let r = a.range(of: "cm"), let m = sayi(a[..<r.lowerBound]).suffix(2).max(), m > 0, m < 3000 { return m / 100 }
        if let r = a.range(of: " m"), r.upperBound == a.endIndex || !a[r.upperBound].isLetter,
           let m = sayi(a[..<r.lowerBound]).suffix(2).max(), m > 0, m < 30 { return m }
        return nil
    }

    /// Yazılı boy yokken GPT kalemleri için gerçekçi varsayılan (kütüphanenin büyük varsayılanlarından küçük olanlar).
    public static func varsayilanBoy(_ ad: String, model: String) -> Double? {
        let a = ad.lowercased(with: Locale(identifier: "tr_TR"))
        if model == "ph_lamba_2", !a.contains("direk") { return 0.45 }         // yer feneri
        if model == "cali", a.contains("ortanca") || a.contains("gül") { return 0.6 }
        return nil
    }
}
