import AlanCekirdek
import Foundation

/// KATMAN 2 · Bölgelere göre donatıyı kendiliğinden yerleştirir (sonra silinip değiştirilebilir):
///  • oturma alanı (karo, taş, ahşap; 4 m² üstü) → ortasına masa takımı
///  • bitki yatağı (malç, toprak) → kenardan 30 cm içeride, ~90 cm arayla çalı / lavanta
///  • yol → her 2,5 m'de bir, iki yana sırayla bolar aydınlatma
///  • çim (10 m² üstü) → kenarlardan en uzak noktaya bir ağaç
/// Otomatik konanların kimliği "oto_" ile başlar; yeniden çalışınca yalnız onlar yenilenir.
enum OtomatikDonati {
    static let onEk = "oto_"

    static func yerlestir(_ k: OlcumKaydi) -> [OlcumKaydi.KayitliObje] {
        let e = Bolge.Eksen(sinir: k.sinir)
        let sinir = k.sinir.map { e.plana($0.x, $0.z) }
        let zemin = BolgeKatmani.zemin(k)
        let bolgeler = k.bolgeler ?? []
        let planlar = bolgeler.map { b in b.noktalar.filter { $0.count == 2 }.map { e.plana($0[0], $0[1]) } }
        /// Noktada en üstte görünen bölge.
        func ustteki(_ p: Bolge.N2) -> Int? {
            guard Bolge.icinde(p, sinir) else { return nil }
            return planlar.indices.last { planlar[$0].count >= 3 && Bolge.icinde(p, planlar[$0]) }
        }
        func kenar(_ p: Bolge.N2, _ c: [Bolge.N2]) -> Double { Bolge.cizgiyeUzaklik(p, c + [c[0]]) }
        var l: [OlcumKaydi.KayitliObje] = []
        func koy(_ tur: String, _ p: Bolge.N2, aci: Double = 0) {
            let w = e.dunyaya(p)
            let boy = Kutuphane.oge(tur)?.varsayilanBoy ?? 1
            l.append(.init(id: onEk + UUID().uuidString, tur: tur, x: w.x, y: zemin.deger(w.x, w.z), z: w.z, boy: boy, aci: aci, konseptKonumu: []))
        }
        /// Çokgen içinde, kenardan en az `pay` uzaklıkta, `aralik` ızgarasındaki noktalar.
        func izgara(_ c: [Bolge.N2], _ i: Int, aralik: Double, pay: Double) -> [Bolge.N2] {
            guard let x0 = c.map(\.x).min(), let x1 = c.map(\.x).max(), let y0 = c.map(\.y).min(), let y1 = c.map(\.y).max() else { return [] }
            var o: [Bolge.N2] = []
            var y = y0 + aralik / 2
            var satir = 0
            while y < y1 {
                var x = x0 + aralik / 2 + (satir % 2 == 1 ? aralik / 2 : 0)
                while x < x1 {
                    let p: Bolge.N2 = (x, y)
                    if Bolge.icinde(p, c), kenar(p, c) >= pay, ustteki(p) == i { o.append(p) }
                    x += aralik
                }
                y += aralik
                satir += 1
            }
            return o
        }
        for (i, b) in bolgeler.enumerated() {
            let c = planlar[i]
            guard c.count >= 3 else { continue }
            let m = Malzemeler.malzeme(b.malzeme)
            let a = Bolge.alan(c)
            if let cizgi = b.yolCizgisi, let g = b.yolGenislik {
                guard b.yolGrubu == nil || bolgeler.firstIndex(where: { $0.yolGrubu == b.yolGrubu }) == i else { continue }
                let merkez = cizgi.filter { $0.count == 2 }.map { e.plana($0[0], $0[1]) }
                var gidilen = 1.0, taraf = 1.0
                for j in 1..<max(merkez.count, 1) {
                    let p = merkez[j - 1], q = merkez[j]
                    let dx = q.x - p.x, dy = q.y - p.y, uz = (dx * dx + dy * dy).squareRoot()
                    guard uz > 1e-6 else { continue }
                    var t = 0.0
                    while gidilen + (uz - t) >= 2.5 {
                        t += 2.5 - gidilen
                        gidilen = 0
                        let o = g / 2 + 0.25
                        let n: Bolge.N2 = (-dy / uz * o * taraf, dx / uz * o * taraf)
                        let yer: Bolge.N2 = (p.x + dx / uz * t + n.x, p.y + dy / uz * t + n.y)
                        if Bolge.icinde(yer, sinir) { koy("aydinlatma_bolar", yer) }
                        taraf = -taraf
                    }
                    gidilen += uz - t
                }
                continue
            }
            switch m.id {
            case "malc", "toprak":
                for (n, p) in izgara(c, i, aralik: 0.9, pay: 0.3).prefix(14).enumerated() { koy(n % 3 == 2 ? "lavanta" : "cali", p) }
            case "cim_rulo", "cim_koyu", "dogal_zemin":
                guard a >= 10 else { continue }
                if let en = izgara(c, i, aralik: 0.4, pay: 1.2).max(by: { kenar($0, c) < kenar($1, c) }) { koy("zeytin", en) }
            default:
                guard [.karo, .tas, .ahsap, .beton].contains(m.grup), a >= 4 else { continue }
                if let en = izgara(c, i, aralik: 0.3, pay: 1.0).max(by: { kenar($0, c) < kenar($1, c) }) { koy("ph_masa_takimi", en) }
            }
        }
        return l
    }
}
