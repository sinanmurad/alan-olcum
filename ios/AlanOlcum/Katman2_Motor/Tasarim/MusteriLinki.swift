import AlanCekirdek
import Foundation
import UIKit

/// KATMAN 2 · Müşteriye link: tasarım (sınır, bölgeler, malzemeler, objeler, isteğe bağlı teklif) sıkıştırılıp
/// linkin # kısmına yazılır. Link GitHub Pages'teki görüntüleyiciyi açar (`gor/`): sunucu yok, veri hiçbir yere yüklenmez.
/// Müşteri telefonunun tarayıcısında 3B bahçede gezer (kuşbakışı / yürü / bölgeye git), teklifi görür.
enum MusteriLinki {
    static let adres = "https://sinanmurad.github.io/alan-olcum/gor/"

    static func link(_ k: OlcumKaydi, fiyatli: Bool, klasor: URL? = nil) -> URL? {
        let e = Bolge.Eksen(sinir: k.sinir)
        let o = k.olcekKatsayisi ?? 1
        func r(_ v: Double) -> Double { (v * 100).rounded() / 100 }
        func n(_ p: Bolge.N2) -> [Double] { [r(p.x * o), r(p.y * o)] }
        let sinir = k.sinir.map { n(e.plana($0.x, $0.z)) }
        var bolgeler: [[String: Any]] = []
        for b in k.bolgeler ?? [] {
            let m = Malzemeler.malzeme(b.malzeme)
            let ton = m.renk(b.renk).ton
            var d: [String: Any] = [
                "n": m.tamAd(ebat: b.ebatCm, renk: b.renk),
                "d": m.doku,
                "a": m.aralik,
                "t": [r(ton.0), r(ton.1), r(ton.2)],
                "p": b.noktalar.filter { $0.count == 2 }.map { n(e.plana($0[0], $0[1])) },
            ]
            if let kr = m.karo {
                let eb = m.ebat(b.ebatCm)
                if eb.count == 2 { d["k"] = [eb[0] / 100, eb[1] / 100, kr.derzTon, kr.sasirtmali ? 1 : 0] }
            }
            if let h = b.yukseklik, h > 0.015 { d["h"] = r(h) }
            if let bd = Malzemeler.bordur(b.bordur) { d["b"] = [r(bd.renk.0), r(bd.renk.1), r(bd.renk.2), bd.isik ? 1 : 0] }
            bolgeler.append(d)
        }
        let objeler: [[String: Any]] = (k.objeler ?? []).map { ob in
            let og = Kutuphane.oge(ob.tur)
            let p = n(e.plana(ob.x, ob.z))
            return ["k": tur(og), "n": og?.ad ?? ob.tur, "x": p[0], "y": p[1], "h": r(ob.boy)]
        }
        var veri: [String: Any] = ["v": 1, "a": k.ad, "s": sinir, "b": bolgeler, "o": objeler]
        let firma = UserDefaults.standard.string(forKey: "firmaAdi") ?? "Bahçem Peyzaj"
        veri["f"] = firma
        if fiyatli {
            let fiyat = TeklifEkrani.kayitliFiyatlar()
            let kalemler = ProjeHesap.kalemler(k).map { var x = $0; x.birimFiyat = fiyat[$0.ad] ?? 0; return x }
            let isc = UserDefaults.standard.object(forKey: "iscilikYuzde") as? Double ?? 0
            let kdv = UserDefaults.standard.object(forKey: "kdvYuzde") as? Double ?? 20
            let oz = Teklif.ozet(kalemler, iscilikYuzde: isc, kdvYuzde: kdv)
            veri["t"] = [
                "k": kalemler.map { [$0.ad, $0.miktar, $0.birim, $0.birimFiyat, $0.tutar] as [Any] },
                "ara": oz.araToplam, "isc": oz.iscilik, "kdv": oz.kdv, "top": oz.genelToplam, "kdvY": kdv,
            ]
        }
        // GPT görseli plana oturtulmuşsa: küçültülmüş JPEG linkin sonuna ("." ile) eklenir, görüntüleyici sınırın içine döşer.
        var gorselEki = ""
        if let klasor, let d = PlanGorseliMotoru.duzelt(k, klasor: klasor, enUzun: 900),
           let jpg = kucukJPEG(d.gorsel) {
            veri["g"] = [r(d.minx * o), r(d.miny * o), r(d.maxx * o), r(d.maxy * o)]
            gorselEki = "." + b64url(jpg)
        }
        guard let json = try? JSONSerialization.data(withJSONObject: veri),
              let sik = try? (json as NSData).compressed(using: .zlib) as Data else { return nil }
        return URL(string: adres + "#" + b64url(sik) + gorselEki)
    }

    static func b64url(_ d: Data) -> String {
        d.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    /// WhatsApp mesaj sınırına (65 bin karakter) rahat sığsın: ~40 bin karakteri geçmeyen en iyi boy/kalite.
    static func kucukJPEG(_ g: CGImage) -> Data? {
        for (kenar, kalite) in [(640.0, 0.6), (512.0, 0.55), (420.0, 0.5), (340.0, 0.45), (260.0, 0.4)] {
            let o = min(1, kenar / Double(max(g.width, g.height)))
            let boyut = CGSize(width: max(1, (Double(g.width) * o).rounded()), height: max(1, (Double(g.height) * o).rounded()))
            let bicim = UIGraphicsImageRendererFormat()
            bicim.scale = 1
            bicim.opaque = true
            let kucuk = UIGraphicsImageRenderer(size: boyut, format: bicim).image { _ in
                UIImage(cgImage: g).draw(in: CGRect(origin: .zero, size: boyut))
            }
            if let d = kucuk.jpegData(compressionQuality: kalite), d.count * 4 / 3 < 30_000 { return d }
        }
        return nil
    }

    /// Görüntüleyicinin çizeceği basit obje türü.
    static func tur(_ og: KutuphaneOgesi?) -> String {
        guard let og else { return "cali" }
        switch og.grup {
        case String(localized: "Ağaç"): return og.id == "mazi" || og.id == "ph_goknar" ? "servi" : (og.id == "palmiye" ? "palmiye" : "agac")
        case String(localized: "Aydınlatma"): return "lamba"
        case String(localized: "Mobilya"): return og.id == "ph_bank" ? "bank" : "masa"
        case String(localized: "Yapı"): return "pergola"
        case String(localized: "Peyzaj"): return og.id == "cesme" ? "cesme" : "kaya"
        case String(localized: "Saksı / tarh"): return "saksi"
        default: return "cali"
        }
    }
}
