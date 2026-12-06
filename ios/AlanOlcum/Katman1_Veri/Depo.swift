import Foundation
import AlanCekirdek
import ARKit

/// Kayıtlı ölçümler: Documents/Taramalar/<tarih>/ altında olcum.json, kareler.jsonl ve kareler/.
struct TaramaOzeti: Identifiable {
    let klasor: URL
    let ad: String
    let ozet: String
    var id: String { klasor.path }
}

/// Telefonda kaydedilen ölçüm dosyası (olcum.json). Ölçüm hattı bu biçimi okur.
struct OlcumKaydi: Codable {
    struct KayitliNokta: Codable {
        let ad: String
        let x: Double
        let y: Double
        let z: Double
        var kot: Double? = nil // sıfır noktasına (±0.00) göre, metre
    }

    struct KayitliKenar: Codable {
        let ad: String
        let yatayM: Double
        let seritM: Double?
        let durum: String?
    }

    /// Ölçüm sırasında çekilen, konumu ve açısı bilinen fotoğraf (fotograflar/F1.jpg, dik çevrilmiş).
    struct KayitliFoto: Codable, Identifiable {
        let ad: String
        let dosya: String
        let kameraDunya: [Double]
        let ic: [Double]
        let genislik: Double
        let yukseklik: Double
        var donus: Int? = nil   // eski kayıtlarda yok: 90 (dik) sayılır
        var id: String { ad }
        var kamera: FotoKamerasi { FotoKamerasi(dunya: kameraDunya, ic: ic, genislik: genislik, yukseklik: yukseklik, donus: donus ?? 90) }
    }

    /// ChatGPT'de üretilip yüklenen konsept (konsept/F1.jpg, fotoğrafla aynı boyda ve hizada).
    struct KayitliKonsept: Codable {
        let foto: String
        var dosya: String
        var hizalandi: Bool
        var kumeRenkleri: [[Double]]? = nil
        var kumeAdlari: [String]? = nil
        var hamDosya: String? = nil
        /// Kullanıcının seçimi: otomatik hizalanmış görsel mi, sadece boyutu eşitlenmiş mi.
        var hizalamaKullan: Bool? = nil
        var etkinDosya: String { (hizalamaKullan ?? hizalandi) ? dosya : (hamDosya ?? dosya) }
    }

    /// Kütüphaneden sahaya konan yüksek obje (ağaç, pergola…). Konum dünya koordinatında, zemine oturur.
    struct KayitliObje: Codable, Identifiable {
        var id: String
        var tur: String
        var x: Double
        var y: Double
        var z: Double
        var boy: Double
        var aci: Double = 0
        /// Konsept görselinde objenin boyandığı yer (zemin dokusundan silinecek bölge, dünya [x, y, z]).
        /// nil: eski kayıt (objenin yeri sayılır, ilk taşımada sabitlenir); []: sahada eklendi, konseptte yok.
        var konseptKonumu: [Double]? = nil
    }

    /// Tasarım bölgesi: planda çizilen alan + malzemesi. Köşeler dünya [x, z] (ölçümle aynı koordinat).
    /// Listede sonra gelen bölge öncekinin üstünde görünür.
    struct KayitliBolge: Codable, Identifiable {
        var id: String
        var malzeme: String
        var noktalar: [[Double]]
        var ebatCm: [Double]? = nil      // karo/plak için [en, boy]
        var renk: String? = nil          // malzemenin renk seçeneği
        var yukseklik: Double? = nil     // yükseltilmiş yatak / basamak (m); nil = zemin seviyesi
        var bordur: String? = nil        // kenar bordürü malzemesi (nil = yok)
        var ad: String? = nil
        /// Yol çiziminden geldiyse: orta çizgi (dünya [x, z]), genişlik (m) ve aynı yolun parçalarını bağlayan grup.
        /// Genişlik sonradan yazılınca bölge bu çizgiden yeniden üretilir. Eski kayıtlarda yok.
        var yolCizgisi: [[Double]]? = nil
        var yolGenislik: Double? = nil
        var yolGrubu: String? = nil
    }

    static func durumMetni(_ d: Dogrulama) -> String {
        switch d {
        case .dogrulandi: return "dogrulandi"
        case .sinirda: return "sinirda"
        case .asildi: return "asildi"
        }
    }

    var ad: String
    var tarih: Date
    var noktalar: [KayitliNokta]
    var kapali: Bool
    var cevreM: Double
    var alanM2: Double?
    var yatayAlanM2: Double?
    var kareSayisi: Int
    var cihaz: String
    var yatayCevreM: Double? = nil
    var sifir: KayitliNokta? = nil
    var zeminKilidi: Bool? = nil
    var kotNoktalari: [KayitliNokta]? = nil
    var kenarlar: [KayitliKenar]? = nil
    var fotograflar: [KayitliFoto]? = nil
    var konseptler: [KayitliKonsept]? = nil
    var objeler: [KayitliObje]? = nil
    /// Yürürken toplanan otomatik zemin kotları [x, y, z] (dünya, ham ARKit).
    var otoKotlar: [[Double]]? = nil
    /// Şeritle ölçek düzeltmesi (1 = yok). Ham koordinatlar değişmez; plan, metraj ve hafriyatta uygulanır.
    var olcekKatsayisi: Double? = nil
    /// Proje türü: "bahce" (varsayılan) ya da "kisBahcesi" (kış bahçesi, teras, balkon).
    var proje: String? = nil
    /// Köşe payı (m): köşeler bu kadar içeriden işaretlendi; sınır çıktılarda dışa kaydırılır.
    var kosePayi: Double? = nil
    /// Tasarım bölgeleri (karo, çim, çakıl…).
    var bolgeler: [KayitliBolge]? = nil
    /// Kuşbakışı tasarım görseli (GPT vb.): dosya ve sınır köşelerinin görseldeki yeri (0…1, P1…Pn sırasıyla).
    var planGorseli: PlanGorseli? = nil
    /// Halihazır: sahadaki mevcut ögeler (kalacak ağaç, duvar, rögar, kapı…); noktalar dünya [x, z].
    var mevcut: [KayitliMevcut]? = nil
    /// Altyapı seçimleri (zemin hazırlığı, drenaj, sulama, aydınlatma, hafriyat hedef kotu).
    var altyapi: AltyapiKaydi? = nil
    /// GPT'nin görselle verdiği malzeme listesi (bitki, donatı adetleri vb.).
    var gptMalzemeleri: [GptKalem]? = nil
    var koordinat = "ARKit dünya: metre, Y yukarı"

    struct KayitliMevcut: Codable, Identifiable {
        var id: String
        var tur: String
        var noktalar: [[Double]]
        var not: String? = nil
    }

    struct AltyapiKaydi: Codable, Equatable {
        var zeminHazirligi = true
        var drenaj = true
        var sulama = true
        var aydinlatma = true
        var hedefKot: Double? = nil
    }

    struct GptKalem: Codable, Equatable {
        var ad: String
        var miktar: Double
        var birim: String
    }

    struct PlanGorseli: Codable {
        var dosya: String
        var koseler: [[Double]]
    }
}

enum Depo {
    static var kok: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Taramalar", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static func yeniKlasor() -> URL {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let d = kok.appendingPathComponent(f.string(from: Date()), isDirectory: true)
        try? FileManager.default.createDirectory(at: d.appendingPathComponent("kareler"), withIntermediateDirectories: true)
        return d
    }

    static func kaydet(_ k: OlcumKaydi, klasor: URL) throws {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        try e.encode(k).write(to: klasor.appendingPathComponent("olcum.json"), options: .atomic)
    }

    static let haritaDosyasi = "dunya.harita"

    /// ARKit dünya haritası: sahaya dönünce aynı koordinatlara oturmak için.
    static func haritaYaz(_ harita: ARWorldMap, klasor: URL) throws {
        let veri = try NSKeyedArchiver.archivedData(withRootObject: harita, requiringSecureCoding: true)
        try veri.write(to: klasor.appendingPathComponent(haritaDosyasi), options: .atomic)
    }

    static func haritaOku(_ klasor: URL) -> ARWorldMap? {
        guard let veri = try? Data(contentsOf: klasor.appendingPathComponent(haritaDosyasi)) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: ARWorldMap.self, from: veri)
    }

    static func oku(_ klasor: URL) throws -> OlcumKaydi {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try d.decode(OlcumKaydi.self, from: Data(contentsOf: klasor.appendingPathComponent("olcum.json")))
    }

    /// Geçici klasöre dosya yazar (paylaşım için).
    static func geciciDosya(_ ad: String, _ veri: Data) throws -> URL {
        let hedef = FileManager.default.temporaryDirectory.appendingPathComponent(ad)
        try? FileManager.default.removeItem(at: hedef)
        try veri.write(to: hedef, options: .atomic)
        return hedef
    }

    static func taramalar() -> [TaramaOzeti] {
        let fm = FileManager.default
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let klasorler = (try? fm.contentsOfDirectory(at: kok, includingPropertiesForKeys: nil)) ?? []
        return klasorler.sorted { $0.lastPathComponent > $1.lastPathComponent }.compactMap { k in
            guard let veri = try? Data(contentsOf: k.appendingPathComponent("olcum.json")),
                  let o = try? d.decode(OlcumKaydi.self, from: veri) else { return nil }
            var ozet = "\(o.noktalar.count) nokta · çevre \(Bicim.metre(o.yatayCevreM ?? o.cevreM))"
            if let a = o.yatayAlanM2 { ozet += " · \(Bicim.metrekare(a))" }
            ozet += " · \(o.kareSayisi) kare"
            return TaramaOzeti(klasor: k, ad: o.ad, ozet: ozet)
        }
    }

    /// Sadece ölçüm dosyası (birkaç KB): hızlı gönderim için.
    static func olcumDosyasi(_ klasor: URL) throws -> URL {
        let hedef = FileManager.default.temporaryDirectory.appendingPathComponent(klasor.lastPathComponent + "_olcum.json")
        try? FileManager.default.removeItem(at: hedef)
        try FileManager.default.copyItem(at: klasor.appendingPathComponent("olcum.json"), to: hedef)
        return hedef
    }

    /// Yedekten geri yükleme: seçilen klasör tek bir ölçüm (olcum.json içerir) ya da ölçümlerin klasörü
    /// (ör. yedek ZIP'i Dosyalar'da açılınca çıkan "Taramalar"). Aynı adlı ölçüm varsa atlanır (üzerine yazılmaz).
    /// Dönüş: (eklenen, atlanan).
    static func geriYukle(_ kaynak: URL) -> (Int, Int) {
        let fm = FileManager.default
        let erisim = kaynak.startAccessingSecurityScopedResource()
        defer { if erisim { kaynak.stopAccessingSecurityScopedResource() } }
        func olcumMu(_ u: URL) -> Bool { fm.fileExists(atPath: u.appendingPathComponent("olcum.json").path) }
        var adaylar: [URL] = []
        if olcumMu(kaynak) {
            adaylar = [kaynak]
        } else {
            let alt = (try? fm.contentsOfDirectory(at: kaynak, includingPropertiesForKeys: nil)) ?? []
            adaylar = alt.filter(olcumMu)
            // Bir kat daha içeride olabilir (Taramalar/<tarih>/)
            if adaylar.isEmpty { adaylar = alt.flatMap { ((try? fm.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? []).filter(olcumMu) } }
        }
        var eklenen = 0, atlanan = 0
        for a in adaylar {
            let hedef = kok.appendingPathComponent(a.lastPathComponent, isDirectory: true)
            if fm.fileExists(atPath: hedef.path) { atlanan += 1; continue }
            do { try fm.copyItem(at: a, to: hedef); eklenen += 1 } catch { atlanan += 1 }
        }
        return (eklenen, atlanan)
    }

    static func sil(_ klasor: URL) {
        try? FileManager.default.removeItem(at: klasor)
    }

    /// Klasörü ZIP'ler (sistemin kendi sıkıştırması, ek kütüphane yok).
    static func zip(_ klasor: URL) throws -> URL {
        var sonuc: URL?
        var hata: Error?
        var koordinasyonHatasi: NSError?
        NSFileCoordinator().coordinate(readingItemAt: klasor, options: .forUploading, error: &koordinasyonHatasi) { gecici in
            do {
                let hedef = FileManager.default.temporaryDirectory.appendingPathComponent(klasor.lastPathComponent + ".zip")
                try? FileManager.default.removeItem(at: hedef)
                try FileManager.default.copyItem(at: gecici, to: hedef)
                sonuc = hedef
            } catch {
                hata = error
            }
        }
        if let e = koordinasyonHatasi ?? hata { throw e }
        guard let s = sonuc else { throw CocoaError(.fileWriteUnknown) }
        return s
    }
}

enum ProjeTuru: String, CaseIterable, Identifiable {
    case bahce
    case kisBahcesi
    var id: String { rawValue }
    var ad: String {
        switch self {
        case .bahce: return String(localized: "Bahçe")
        case .kisBahcesi: return String(localized: "Kış bahçesi / teras / balkon")
        }
    }
}

extension OlcumKaydi {
    var projeTuru: ProjeTuru { ProjeTuru(rawValue: proje ?? "") ?? .bahce }

    /// Sınır köşeleri (dünya), köşe payı uygulanmış. Plan, metraj ve sahada gösterim bunu kullanır.
    var sinir: [Nokta] {
        let p = noktalar.map { Nokta($0.x, $0.y, $0.z) }
        guard kapali, let pay = kosePayi, pay != 0 else { return p }
        return Olcum.disaKaydir(p, pay: pay)
    }
}
