import AlanCekirdek
import Foundation

/// GPT malzeme listesindeki adetli kalemleri (ağaç, bitki, saksı, fener, oturma) 3B kütüphane modellerine eşler.
/// Usta, plana oturmuş GPT görselinin üstünde her kalemin yerine dokunur; model o noktaya, zemin kotunda,
/// kalemin yazılı boyunda konur. Böylece 3B'de ve AR'da görseldeki bitkiler/mobilya gerçek hacimli durur.
enum GptDonati {
    static let onEk = "gpt_"

    struct Aday: Identifiable, Hashable {
        let id: String          // listedeki sıra
        let ad: String          // GPT'nin yazdığı ad
        let tur: String         // kütüphane modeli
        let boy: Double         // m
        let adet: Int
    }

    /// Ad → model. Sıra önemli: özel bitki adları genel sözcüklerden ("saksı", "ağaç", "bitki") önce.
    private static let esleme: [(String, String)] = [
        ("zeytin", "zeytin"), ("palmiye", "palmiye"), ("mazı", "mazi"), ("servi", "mazi"), ("göknar", "ph_goknar"),
        ("lavanta", "lavanta"), ("eğrelti", "ph_egrelti"), ("sukulent", "ph_saksi_bitki_4"), ("sarkıcı", "ph_saksi_bitki_4"),
        ("kalatya", "ph_calathea"), ("calathea", "ph_calathea"), ("antoryum", "ph_anthurium"), ("anthurium", "ph_anthurium"),
        ("para ağacı", "ph_pachira"), ("ortanca", "cali"), ("gül", "cali"), ("şimşir", "cali"), ("çalı", "cali"),
        ("tarh", "ph_saksi_kutu_3"), ("saksı", "ph_saksi_bitki_1"), ("ağaç", "ph_kucuk_agac"), ("fidan", "ph_kucuk_agac"),
        ("bitki", "ph_saksi_bitki_2"), ("şezlong", "sezlong"), ("bank", "ph_bank"), ("koltuk", "ph_masa_takimi"),
        ("sandalye", "ph_masa_takimi"), ("masa", "ph_masa_takimi"), ("fener", "ph_lamba_2"), ("direk", "ph_lamba_1"),
        ("bolar", "aydinlatma_bolar"), ("çeşme", "cesme"), ("pergola", "pergola"), ("kaya", "ph_kaya"), ("kütük", "ph_kutuk"),
    ]

    static func model(_ ad: String) -> String? {
        let a = ad.lowercased(with: Locale(identifier: "tr_TR"))
        return esleme.first { a.contains($0.0) }?.1
    }

    /// "100–120 cm" → 1.2 m; yazılı boy yoksa modelin varsayılanı. Kütüphanenin izin verdiği aralıkta kalır.
    static func boy(_ ad: String, tur: String) -> Double {
        guard let o = Kutuphane.oge(tur) else { return 1 }
        var en: Double?
        if let r = ad.range(of: "cm", options: .caseInsensitive) {
            let once = ad[..<r.lowerBound]
            let sayilar = once.split { !"0123456789.,".contains($0) }.compactMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
            if let m = sayilar.suffix(2).max(), m > 0 { en = m / 100 }
        } else if let r = ad.range(of: " m", options: .caseInsensitive) {
            let once = ad[..<r.lowerBound]
            if let son = once.split(separator: " ").last, let m = Double(son.replacingOccurrences(of: ",", with: ".")), m > 0, m < 20 { en = m }
        }
        return min(max(en ?? o.varsayilanBoy, o.enAz), o.enCok)
    }

    private static func adetli(_ birim: String) -> Bool {
        let b = birim.lowercased(with: Locale(identifier: "tr_TR")).trimmingCharacters(in: .whitespaces)
        return b.contains("adet") || b.contains("tane") || b.contains("set") || b.contains("takım") || b == "ad" || b == "ad."
    }

    static func adaylar(_ k: OlcumKaydi) -> [Aday] {
        (k.gptMalzemeleri ?? []).enumerated().compactMap { i, g in
            guard adetli(g.birim), let t = model(g.ad) else { return nil }
            return Aday(id: "\(i)", ad: g.ad, tur: t, boy: boy(g.ad, tur: t), adet: min(max(Int(g.miktar.rounded()), 1), 30))
        }
    }

    static func kok(_ a: Aday) -> String { "\(onEk)\(a.id)_" }

    static func yerlesen(_ objeler: [OlcumKaydi.KayitliObje], _ a: Aday) -> Int {
        objeler.filter { $0.id.hasPrefix(kok(a)) }.count
    }

    /// Plan noktasındaki (u, v) dünya konumu, ölçülen zemin kotunda.
    private static func dunya(_ k: OlcumKaydi, _ p: Bolge.N2) -> (x: Double, y: Double, z: Double) {
        let w = Bolge.Eksen(sinir: k.sinir).dunyaya(p)
        return (w.x, BolgeKatmani.zemin(k).deger(w.x, w.z), w.z)
    }

    static func obje(_ k: OlcumKaydi, _ a: Aday, plan p: Bolge.N2) -> OlcumKaydi.KayitliObje {
        let w = dunya(k, p)
        return OlcumKaydi.KayitliObje(id: kok(a) + UUID().uuidString, tur: a.tur, x: w.x, y: w.y, z: w.z, boy: a.boy,
                                      aci: Double.random(in: 0..<360), konseptKonumu: [])
    }

    static func tasi(_ k: OlcumKaydi, _ o: OlcumKaydi.KayitliObje, plan p: Bolge.N2) -> OlcumKaydi.KayitliObje {
        let w = dunya(k, p)
        var y = o
        y.x = w.x; y.y = w.y; y.z = w.z
        return y
    }
}
