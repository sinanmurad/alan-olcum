import AlanCekirdek
import Foundation

/// Halihazırdaki mevcut öge türleri.
enum MevcutTur: String, CaseIterable, Identifiable {
    case agac, duvar, rogar, kapi, merdiven, diger
    var id: String { rawValue }
    var ad: String {
        switch self {
        case .agac: return String(localized: "Ağaç (kalacak)")
        case .duvar: return String(localized: "Duvar / çit")
        case .rogar: return String(localized: "Rögar / kapak")
        case .kapi: return String(localized: "Kapı / giriş")
        case .merdiven: return String(localized: "Merdiven / basamak")
        case .diger: return String(localized: "Diğer")
        }
    }
    var kisaAd: String {
        switch self {
        case .agac: return String(localized: "Ağaç")
        case .duvar: return String(localized: "Duvar")
        case .rogar: return String(localized: "Rögar")
        case .kapi: return String(localized: "Kapı")
        case .merdiven: return String(localized: "Merdiven")
        case .diger: return String(localized: "Diğer")
        }
    }
    var simge: String {
        switch self {
        case .agac: return "tree"
        case .duvar: return "rectangle.split.3x1"
        case .rogar: return "circle.grid.cross"
        case .kapi: return "door.left.hand.open"
        case .merdiven: return "stairs"
        case .diger: return "mappin"
        }
    }
    /// Duvar iki (ya da daha çok) noktayla çizilir; diğerleri tek nokta.
    var cizgi: Bool { self == .duvar }
}

/// KATMAN 2 · Projenin tüm hesapları tek yerde: plan koordinatı, arazi analizi, altyapı, teklif kalemleri, DXF.
/// Plan koordinatı `Plan` ile aynıdır (P1 başlangıç, u ekseni P1→P2, şerit ölçeği uygulanmış).
enum ProjeHesap {
    static func planCevir(_ k: OlcumKaydi) -> (Double, Double) -> Bolge.N2 {
        let e = Bolge.Eksen(sinir: k.sinir)
        let o = k.olcekKatsayisi ?? 1
        return { x, z in let p = e.plana(x, z); return (p.x * o, p.y * o) }
    }

    static func sinir(_ k: OlcumKaydi) -> [Bolge.N2] {
        let c = planCevir(k)
        return k.sinir.map { c($0.x, $0.z) }
    }

    static func analiz(_ k: OlcumKaydi) -> Arazi.Analiz? {
        let p = k.plan
        guard p.kapali, p.sinir.count >= 3 else { return nil }
        return Arazi.analiz(sinir: p.sinir.map { ($0.u, $0.v) }, kot: { p.zeminKotu($0, $1) })
    }

    static func zemin(_ m: Malzeme) -> Altyapi.Zemin {
        switch m.id {
        case "cim_rulo", "cim_koyu", "dogal_zemin": return .cim
        case "malc", "toprak": return .yatak
        default: break
        }
        switch m.grup {
        case .karo, .tas, .beton: return .sert
        case .cakil: return .cakil
        case .ahsap: return .ahsap
        case .cim: return .yatak
        }
    }

    /// Bölgeler plan koordinatında, görünen alanlarıyla (üstteki alttakini örter).
    static func bolgeler(_ k: OlcumKaydi) -> [(ad: String, malzeme: Malzeme, cokgen: [Bolge.N2], alan: Double)] {
        let c = planCevir(k)
        let liste = k.bolgeler ?? []
        let cokgenler = liste.map { b in b.noktalar.filter { $0.count == 2 }.map { c($0[0], $0[1]) } }
        let alanlar = Bolge.gorunurAlanlar(sinir: sinir(k), bolgeler: cokgenler)
        return liste.indices.map { i in
            let m = Malzemeler.malzeme(liste[i].malzeme)
            return (m.tamAd(ebat: liste[i].ebatCm, renk: liste[i].renk), m, cokgenler[i], i < alanlar.count ? alanlar[i] : 0)
        }
    }

    static func lambalar(_ k: OlcumKaydi) -> [Bolge.N2] {
        let c = planCevir(k)
        return (k.objeler ?? []).filter { Kutuphane.oge($0.tur)?.grup == String(localized: "Aydınlatma") }.map { c($0.x, $0.z) }
    }

    static func ayar(_ k: OlcumKaydi) -> Altyapi.Ayar {
        let a = k.altyapi ?? varsayilanAyar(k)
        return .init(zeminHazirligi: a.zeminHazirligi, drenaj: a.drenaj, sulama: a.sulama, aydinlatma: a.aydinlatma)
    }

    /// İlk açılış: bahçede tüm işler açık; kış bahçesi / teras / balkonda kapalı (kullanıcı açar).
    static func varsayilanAyar(_ k: OlcumKaydi) -> OlcumKaydi.AltyapiKaydi {
        let b = k.projeTuru == .bahce
        return .init(zeminHazirligi: b, drenaj: b, sulama: b, aydinlatma: b, hedefKot: nil)
    }

    static func altyapi(_ k: OlcumKaydi, analiz an: Arazi.Analiz? = nil) -> Altyapi.Sonuc {
        let parcalar = bolgeler(k).map { Altyapi.Parca(zemin: zemin($0.malzeme), cokgen: $0.cokgen, alan: $0.alan) }
        return Altyapi.hesapla(sinir: sinir(k), bolgeler: parcalar, lambalar: lambalar(k), analiz: an ?? analiz(k), ayar: ayar(k))
    }

    /// Hafriyat (hedef kot girildiyse).
    static func hafriyat(_ k: OlcumKaydi) -> Hafriyat.Sonuc? {
        guard let h = k.altyapi?.hedefKot else { return nil }
        return Hafriyat.hesapla(k.plan, hedefKot: h)
    }

    /// Teklifin tüm kalemleri: proje (bölgeler, donatı) + altyapı + hafriyat + GPT'nin verdiği bitki/donatı adetleri.
    static func kalemler(_ k: OlcumKaydi) -> [Teklif.Kalem] {
        var l = BolgeEditoru.kalemler(k)
        // Altyapı yalnız 3 · Altyapı adımında seçimler kaydedildiyse teklife girer
        if k.altyapi != nil { l += altyapi(k).kalemler }
        if let h = hafriyat(k) {
            let y = { (v: Double) in (v * 100).rounded() / 100 }
            if h.kaziM3 > 0.004 { l.append(.init(ad: String(localized: "Hafriyat (kazı, hedef kota)"), miktar: y(h.kaziM3), birim: "m³", birimFiyat: 0)) }
            if h.dolguM3 > 0.004 { l.append(.init(ad: String(localized: "Dolgu (hedef kota)"), miktar: y(h.dolguM3), birim: "m³", birimFiyat: 0)) }
        }
        // GPT listesi: yüzeyler (m²) ölçülen bölgelerden gelir; listeden yalnız adet ve metre kalemleri eklenir.
        let adlar = Set(l.map { $0.ad.lowercased() })
        for g in k.gptMalzemeleri ?? [] where g.birim != "m²" && g.birim != "m³" && !adlar.contains(g.ad.lowercased()) {
            l.append(.init(ad: g.ad, miktar: g.miktar, birim: g.birim, birimFiyat: 0))
        }
        return l
    }

    /// Netcad / AutoCAD için katmanlı DXF.
    static func dxf(_ k: OlcumKaydi) -> String {
        let c = planCevir(k)
        var ek = DXF.Ek()
        ek.mevcut = (k.mevcut ?? []).map { m in
            (ad: MevcutTur(rawValue: m.tur)?.kisaAd ?? m.tur, noktalar: m.noktalar.filter { $0.count == 2 }.map { c($0[0], $0[1]) })
        }
        ek.bolgeler = bolgeler(k).map { (ad: $0.ad, cokgen: $0.cokgen, alan: $0.alan) }
        ek.donati = (k.objeler ?? []).map { (ad: Kutuphane.oge($0.tur)?.ad ?? $0.tur, yer: c($0.x, $0.z)) }
        ek.altyapi = altyapi(k)
        return DXF.katmanli(k.plan, baslik: k.ad, ek: ek)
    }
}
