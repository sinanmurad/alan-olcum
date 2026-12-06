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

    static func model(_ ad: String) -> String? { DonatiEsleme.model(ad).flatMap { Kutuphane.oge($0) != nil ? $0 : nil } }

    /// Yazılı boy aynen kullanılır (yalnız modelin üst sınırıyla kırpılır); yoksa gerçekçi varsayılan.
    static func boy(_ ad: String, tur: String) -> Double {
        guard let o = Kutuphane.oge(tur) else { return 1 }
        let b = DonatiEsleme.yaziliBoy(ad) ?? DonatiEsleme.varsayilanBoy(ad, model: tur) ?? o.varsayilanBoy
        return min(max(b, 0.1), o.enCok)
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

    /// Kütüphaneden elle seçilen model (GPT listesinde karşılığı olmayan koltuk, sehpa…): teklife kütüphane adıyla girer.
    static func elle(_ k: OlcumKaydi, tur: String, boy: Double, plan p: Bolge.N2) -> OlcumKaydi.KayitliObje {
        let w = dunya(k, p)
        return OlcumKaydi.KayitliObje(id: "el_" + UUID().uuidString, tur: tur, x: w.x, y: w.y, z: w.z, boy: boy,
                                      aci: Double.random(in: 0..<360), konseptKonumu: [])
    }

    static func tasi(_ k: OlcumKaydi, _ o: OlcumKaydi.KayitliObje, plan p: Bolge.N2) -> OlcumKaydi.KayitliObje {
        let w = dunya(k, p)
        var y = o
        y.x = w.x; y.y = w.y; y.z = w.z
        return y
    }
}
