import Foundation
import AlanCekirdek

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
    var koordinat = "ARKit dünya: metre, Y yukarı"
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
