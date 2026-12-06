import XCTest
@testable import AlanCekirdek

/// Uçtan uca akış: ölçülen sınır → ana zemin → yol çiz → alan çiz → metraj → teklif toplamı.
final class AkisTests: XCTestCase {
    // Gerçek "Ssss" ölçümüne benzer içbükey 6 köşeli sınır (plan, metre)
    let sinir: [Bolge.N2] = [(0.3, 0), (4.56, 0), (4.0, 4.3), (0.55, 3.75), (0.7, 1.55), (0, 1.35)]

    /// Parmak izi taklidi: titreşimli, sık noktalı
    func titrek(_ c: [Bolge.N2], adim: Double = 0.03) -> [Bolge.N2] {
        var o: [Bolge.N2] = []
        var n = 0
        for i in 0..<(c.count - 1) {
            let a = c[i], b = c[i + 1]
            let l = ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot()
            let k = max(1, Int(l / adim))
            for j in 0..<k {
                let t = Double(j) / Double(k)
                n += 1
                let s = (n % 2 == 0 ? 0.012 : -0.012)
                o.append((a.x + (b.x - a.x) * t + s, a.y + (b.y - a.y) * t - s))
            }
        }
        o.append(c[c.count - 1])
        return o
    }

    func testUctanUca() {
        let toplam = Bolge.alan(sinir)
        // 1) Ana zemin: tüm sınır
        var bolgeler: [[Bolge.N2]] = [sinir]
        var adlar = ["Porselen 60×60"]

        // 2) Yol: P1-P2 kenarından arkaya doğru, 1 m genişlik
        let yol = Cizim.yol(iz: titrek([(2.4, -0.3), (2.3, 2.0), (2.2, 4.5)]), genislik: 1.0, sinir: sinir)
        XCTAssertEqual(yol.count, 1, "yol tek parça olmalı")
        let yolAlani = yol.map(Bolge.alan).reduce(0, +)
        XCTAssertEqual(yolAlani, 4.15, accuracy: 0.6, "yol ≈ uzunluk × 1 m")
        XCTAssertLessThan(yol[0].count, 40, "el çizimi az köşeli olmalı (tutamak yığını olmasın)")
        bolgeler += yol; adlar += yol.map { _ in "Kilit parke" }

        // 3) Alan: sol arkada çember çizilir, sınır dışına taşan kısım kesilir
        let cember = titrek(Bolge.daire((1.0, 3.0), r: 0.9, n: 40) + [Bolge.daire((1.0, 3.0), r: 0.9, n: 40)[0]])
        let cim = Cizim.alan(iz: cember, sinir: sinir)
        XCTAssertEqual(cim.count, 1)
        XCTAssertLessThan(cim[0].count, 40)
        XCTAssertTrue(cim[0].allSatisfy { Bolge.icinde($0, sinir) || Bolge.cizgiyeUzaklik($0, sinir + [sinir[0]]) < 0.12 },
                      "çim sınırın içinde")
        bolgeler += cim; adlar += cim.map { _ in "Rulo çim" }

        // 4) Görünen alanlar: üstteki alttakini örter; toplam = sınır alanı
        let gorunen = Bolge.gorunurAlanlar(sinir: sinir, bolgeler: bolgeler)
        XCTAssertEqual(gorunen.prefix(bolgeler.count).reduce(0, +), toplam, accuracy: 0.35)

        // 5) Metraj ve teklif
        let girdi = bolgeler.indices.map { Metraj.Girdi(ad: adlar[$0], alan: gorunen[$0], cevre: Bolge.cevre(bolgeler[$0])) }
        var kalem = Metraj.kalemler(girdi, objeler: ["Zeytin ağacı", "Zeytin ağacı"])
        XCTAssertEqual(kalem.map(\.ad), ["Porselen 60×60", "Kilit parke", "Rulo çim", "Zeytin ağacı"])
        XCTAssertEqual(kalem[3].miktar, 2)
        let fiyat = ["Porselen 60×60": 850.0, "Kilit parke": 420, "Rulo çim": 180, "Zeytin ağacı": 3500]
        for i in kalem.indices { kalem[i].birimFiyat = fiyat[kalem[i].ad]! }
        let o = Teklif.ozet(kalem, iscilikYuzde: 0, kdvYuzde: 20)
        let beklenen = kalem.reduce(0) { $0 + $1.tutar }
        XCTAssertEqual(o.araToplam, beklenen, accuracy: 0.01)
        XCTAssertEqual(o.genelToplam, beklenen * 1.2, accuracy: 0.05)
    }

    func testYolGenisligiSonradanDegisir() {
        // Aynı orta çizgiden 1 m ve 1,5 m yol: alan genişlikle orantılı büyür
        let merkez = Cizim.yumusat(titrek([(2.4, -0.3), (2.3, 2.0), (2.2, 4.5)]))
        let a1 = Cizim.yol(iz: merkez, genislik: 1.0, sinir: sinir, yumusatilsin: false).map(Bolge.alan).reduce(0, +)
        let a15 = Cizim.yol(iz: merkez, genislik: 1.5, sinir: sinir, yumusatilsin: false).map(Bolge.alan).reduce(0, +)
        XCTAssertEqual(a15 / a1, 1.5, accuracy: 0.12)
        XCTAssertEqual(Cizim.uzunluk([(0, 0), (3, 4), (3, 6)]), 7, accuracy: 1e-9)
    }

    func testYolSinirDisindaysaBos() {
        XCTAssertTrue(Cizim.yol(iz: [(10, 10), (12, 12)], genislik: 1, sinir: sinir).isEmpty)
    }

    func testFotodanIsaretleme() {
        // Kuşbakışı "fotoğraf": u = x/5, v = 1 − y/5. Sağ yarı işaretlenir → x > 2.5 kısmı
        let b = Cizim.fotodan(sinir: sinir, uv: { ($0.x / 5, 1 - $0.y / 5) }, isaretli: { u, _ in u > 0.5 })
        XCTAssertEqual(b.count, 1)
        XCTAssertTrue(b[0].allSatisfy { $0.x >= 2.45 })
        XCTAssertGreaterThan(Bolge.alan(b[0]), 6)
        // Görünmeyen yer (uv nil) bölgeye girmez
        XCTAssertTrue(Cizim.fotodan(sinir: sinir, uv: { _ in nil }, isaretli: { _, _ in true }).isEmpty)
    }

    func testMetrajBordurVeYanYuz() {
        let k = Metraj.kalemler([Metraj.Girdi(ad: "Malç", alan: 2, cevre: 6, bordur: "Metal bordür", yukseklik: 0.3),
                                 Metraj.Girdi(ad: "Malç", alan: 1, cevre: 4)])
        XCTAssertEqual(k.map(\.ad), ["Malç", "Metal bordür", "Yükseltilmiş yatak / basamak yan yüzü"])
        XCTAssertEqual(k[0].miktar, 3)
        XCTAssertEqual(k[1].miktar, 6)
        XCTAssertEqual(k[2].miktar, 1.8, accuracy: 1e-9)
    }
}

final class HomografiTests: XCTestCase {
    func testPlanGorselEslemesi() {
        // Gerçek H ile üretilen "eğik kuşbakışı" görsel köşeleri; geri bulunmalı
        let gercek: [Double] = [0.12, 0.03, 0.08, -0.02, -0.15, 0.85, 0.01, 0.04]
        func uygula(_ p: Kesim.N2) -> Kesim.N2 {
            let w = gercek[6] * p.x + gercek[7] * p.y + 1
            return ((gercek[0] * p.x + gercek[1] * p.y + gercek[2]) / w, (gercek[3] * p.x + gercek[4] * p.y + gercek[5]) / w)
        }
        let plan: [Kesim.N2] = [(0.3, 0), (4.56, 0), (4.0, 4.3), (0.55, 3.75), (0.7, 1.55), (0, 1.35)]
        let uv = plan.map(uygula)
        guard let H = Homografi(plan, uv) else { return XCTFail("çözülmedi") }
        XCTAssertLessThan(H.hata(plan, uv), 1e-6)
        let q = H.uygula((2, 2))!, b = uygula((2, 2))
        XCTAssertEqual(q.x, b.x, accuracy: 1e-6)
        XCTAssertEqual(q.y, b.y, accuracy: 1e-6)
        // Ters yön de kurulur
        guard let T = Homografi(uv, plan) else { return XCTFail() }
        let p = T.uygula(b)!
        XCTAssertEqual(p.x, 2, accuracy: 1e-6)
        XCTAssertEqual(p.y, 2, accuracy: 1e-6)
    }

    func testAzNoktaReddedilir() {
        XCTAssertNil(Homografi([(0, 0), (1, 0), (1, 1)], [(0, 0), (1, 0), (1, 1)]))
    }
}

final class MalzemeListesiTests: XCTestCase {
    func testGptListesi() {
        let metin = """
        İşte görselde kullandığım malzemeler:
        MALZEME LİSTESİ
        Malzeme adı | miktar | birim
        Porselen karo 60×60 açık gri | 8,40 | m²
        Rulo çim | 4.2 | m2
        Lavanta (Lavandula angustifolia) | 12 | adet
        Metal bordür | 6,5 | metre
        LİSTE SONU
        Başka bir şey ister misin?
        """
        let k = MalzemeListesi.coz(metin)
        XCTAssertEqual(k.map(\.ad), ["Porselen karo 60×60 açık gri", "Rulo çim", "Lavanta (Lavandula angustifolia)", "Metal bordür"])
        XCTAssertEqual(k.map(\.miktar), [8.4, 4.2, 12, 6.5])
        XCTAssertEqual(k.map(\.birim), ["m²", "m²", "adet", "m"])
    }

    func testSekmeliGptListesi() {
        // ChatGPT tablosu kopyalanınca: sütunlar sekme
        let metin = "MALZEME LİSTESİ\n\nMalzeme adı | miktar | birim\n\nTraverten doğal taş plak 40×60 cm\t2.12\tm²\n" +
            "Zeytin ağacı (Olea europaea), 100–120 cm\t1\tadet\nDekoratif bitki saksısı\t6\tadet\nMetal kenar profili\t5.81\tmetre\n\nLİSTE SONU"
        let k = MalzemeListesi.coz(metin)
        XCTAssertEqual(k.map(\.ad), ["Traverten doğal taş plak 40×60 cm", "Zeytin ağacı (Olea europaea), 100–120 cm", "Dekoratif bitki saksısı", "Metal kenar profili"])
        XCTAssertEqual(k.map(\.miktar), [2.12, 1, 6, 5.81])
        XCTAssertEqual(k.map(\.birim), ["m²", "adet", "adet", "m"])
        // Boşlukla ayrılmış hali de okunur
        XCTAssertEqual(MalzemeListesi.coz("Lavanta (Lavandula angustifolia) 1 adet").first?.ad, "Lavanta (Lavandula angustifolia)")
    }

    func testIsaretsizTablo() {
        let k = MalzemeListesi.coz("| Malç | 1.250,5 | m² |\n| Zeytin ağacı | 1 | adet |")
        XCTAssertEqual(k.count, 2)
        XCTAssertEqual(k[0].miktar, 1250.5)
    }
}

final class HalihazirAltyapiTests: XCTestCase {
    let kare: [Kesim.N2] = [(0, 0), (4, 0), (4, 3), (0, 3)]

    func testEgimVeSuYonu() {
        // v arttıkça 2 cm/m yükselir → %2 eğim, su v'nin azaldığı yöne (P1–P2 kenarına) akar
        guard let a = Arazi.analiz(sinir: kare, kot: { _, v in 0.02 * v }) else { return XCTFail() }
        XCTAssertEqual(a.egimYuzde, 2, accuracy: 0.05)
        XCTAssertEqual(a.akis!.y, -1, accuracy: 0.01)
        XCTAssertEqual(a.enAlcakKenar, 0)
        XCTAssertEqual(a.enYuksek - a.enAlcak, 0.06, accuracy: 0.001)
        // Düz zemin: akış yok
        XCTAssertNil(Arazi.analiz(sinir: kare, kot: { _, _ in 0 })?.akis)
        // Ölçüm gürültüsü (±1 cm) drenaj doğurmaz
        XCTAssertNil(Arazi.analiz(sinir: [(0, 0), (1.4, 0), (1.4, 1.4), (0, 1.4)], kot: { u, v in u > 0.7 ? 0.01 : -0.01 })?.akis)
        // Basamak: 34 cm → 2 × 17 cm; 10 cm basamak gerektirmez
        XCTAssertEqual(Arazi.basamak(fark: 0.34)?.adet, 2)
        XCTAssertEqual(Arazi.basamak(fark: 0.34)!.yukseklik, 0.17, accuracy: 1e-9)
        XCTAssertNil(Arazi.basamak(fark: 0.10))
    }

    func testAltyapiMetraji() {
        let sert = Altyapi.Parca(zemin: .sert, cokgen: [(0, 0), (4, 0), (4, 1.5), (0, 1.5)], alan: 6)
        let cim = Altyapi.Parca(zemin: .cim, cokgen: [(0, 1.5), (4, 1.5), (4, 3), (0, 3)], alan: 6)
        let a = Arazi.analiz(sinir: kare, kot: { _, v in 0.02 * v })
        let s = Altyapi.hesapla(sinir: kare, bolgeler: [sert, cim], lambalar: [(0.5, 0.5), (3.5, 0.5), (2, 2.5)], analiz: a, ayar: .init())
        func m(_ ad: String) -> Double? { s.kalemler.first { $0.ad.hasPrefix(ad) }?.miktar }
        XCTAssertEqual(m("Stabilize")!, 0.9, accuracy: 1e-9)
        XCTAssertEqual(m("Kum")!, 0.3, accuracy: 1e-9)
        XCTAssertEqual(m("Bitkisel toprak (çim")!, 0.6, accuracy: 1e-9)
        XCTAssertEqual(m("Izgaralı drenaj")!, 4, accuracy: 1e-9)
        XCTAssertEqual(s.drenajHatti.count, 2)
        XCTAssertGreaterThanOrEqual(s.sprinkler.count, 2)
        XCTAssertTrue(s.sprinkler.allSatisfy { Bolge.icinde($0, cim.cokgen) })
        XCTAssertNotNil(m("Yer altı aydınlatma"))
        // Kapatılan iş metraja girmez
        let k = Altyapi.hesapla(sinir: kare, bolgeler: [sert], lambalar: [], analiz: a, ayar: .init(zeminHazirligi: false, drenaj: false, sulama: false, aydinlatma: false))
        XCTAssertTrue(k.kalemler.isEmpty)
    }

    func testKatmanliDXF() {
        let plan = Plan(sinir: [("P1", Nokta(0, 0, 0)), ("P2", Nokta(4, 0, 0)), ("P3", Nokta(4, 0, -3)), ("P4", Nokta(0, 0, -3))],
                        kotNoktalari: [], sifir: nil, kapali: true)
        var ek = DXF.Ek()
        ek.mevcut = [(ad: "Ağaç", noktalar: [(1, 1)])]
        ek.bolgeler = [(ad: "Rulo çim", cokgen: [(0, 0), (2, 0), (2, 2)], alan: 2)]
        ek.altyapi = Altyapi.hesapla(sinir: [(0, 0), (4, 0), (4, 3), (0, 3)], bolgeler: [], lambalar: [(1, 1), (2, 2)], analiz: nil, ayar: .init())
        let d = DXF.katmanli(plan, baslik: "Deneme", ek: ek)
        for k in ["HALIHAZIR_SINIR", "HALIHAZIR_KOT", "HALIHAZIR_MEVCUT", "PROJE_ZEMIN", "ALTYAPI_AYDINLATMA"] { XCTAssertTrue(d.contains(k), k) }
        XCTAssertTrue(d.hasSuffix("EOF\n"))
    }
}

final class DonatiEslemeTests: XCTestCase {
    func testGptListesiEslemesi() {
        let l: [(String, String?)] = [
            ("Traverten doğal taş plak 40×60 cm", nil), ("Pembe ortanca", "cali"), ("Beyaz ortanca", "cali"),
            ("Zeytin ağacı (Olea europaea), 100–120 cm", "zeytin"), ("Eğrelti otu", "ph_egrelti"), ("Lavanta", "lavanta"),
            ("Sarkıcı yeşil bitki", "ph_saksi_bitki_4"), ("Dekoratif bitki saksısı", nil), ("Hasır örgülü bahçe koltuğu", nil),
            ("Yuvarlak ahşap yan sehpa", nil), ("Dekoratif bahçe feneri", "ph_lamba_2"), ("Dekoratif mum", nil),
            ("Metal kenar profili", nil), ("Akçaağacı fidanı", "ph_kucuk_agac"), ("Aydınlatma direği", "ph_lamba_1"),
        ]
        for (ad, m) in l { XCTAssertEqual(DonatiEsleme.model(ad), m, ad) }
    }
    func testYaziliBoy() {
        XCTAssertEqual(DonatiEsleme.yaziliBoy("Zeytin ağacı (Olea europaea), 100–120 cm") ?? 0, 1.2, accuracy: 1e-9)
        XCTAssertEqual(DonatiEsleme.yaziliBoy("Servi 1,5 m") ?? 0, 1.5, accuracy: 1e-9)
        XCTAssertNil(DonatiEsleme.yaziliBoy("Lavanta"))
        XCTAssertNil(DonatiEsleme.yaziliBoy("Pembe ortanca"))
        XCTAssertEqual(DonatiEsleme.varsayilanBoy("Dekoratif bahçe feneri", model: "ph_lamba_2"), 0.45)
    }
}
