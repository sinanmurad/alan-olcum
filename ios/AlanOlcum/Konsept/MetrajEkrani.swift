import AlanCekirdek
import SwiftUI

/// Konsepten metraj (sistem tarifi, onaylanan karar): konseptteki renkler kümelenir, her küme bir malzemeye
/// adlanır (yanlışı kullanıcı düzeltir), ölçülen zemin hücreleri izdüşümle kümelere düşer → malzeme başına m²
/// ve malzeme sınır uzunlukları (ör. çim–taş yol sınırı ≈ bordür metresi).
struct MetrajEkrani: View {
    let klasor: URL
    let fotoAdi: String

    static let malzemeler = [String(localized: "Çim"), String(localized: "Taş / döşeme"), String(localized: "Çakıl"),
                             String(localized: "Ahşap deck"), String(localized: "Su / havuz"), String(localized: "Bitki tarhı"),
                             String(localized: "Toprak"), String(localized: "Beton"), String(localized: "Yok say")]
    /// Kış bahçesi / teras / balkon malzemeleri (aynı sıra anlamı: 0 yeşil, 1 gri döşeme, 2 taneli, 3 ahşap, 4 su, 5 bitki, 6 tekstil, 7 açık zemin).
    static let kisMalzemeler = [String(localized: "Suni çim"), String(localized: "Seramik / karo"), String(localized: "Çakıl / dekoratif taş"),
                                String(localized: "Ahşap deck"), String(localized: "Su öğesi"), String(localized: "Bitki / saksı alanı"),
                                String(localized: "Halı / kilim"), String(localized: "Mermer / açık zemin"), String(localized: "Yok say")]
    static var yokSay: String { malzemeler.last! }
    private var liste: [String] { kayit?.projeTuru == .kisBahcesi ? Self.kisMalzemeler : Self.malzemeler }

    @State private var kayit: OlcumKaydi?
    @State private var merkezler: [Kumeleme.Renk] = []
    @State private var adlar: [String] = []
    @State private var hucreler: [Nokta] = []
    @State private var alanlar: [Double] = []
    @State private var indeksler: [(Int, Int)] = []
    @State private var etiketler: [Int] = []       // hücre → küme (−1: fotoğrafta görünmüyor)
    @State private var hucreAlani = 0.0
    @State private var hucreBoyu = 0.25
    @State private var olcekKatsayisi = 1.0
    @State private var hata: String?
    @State private var paylasilan: PaylasimDosyasi?

    var body: some View {
        List {
            if let hata {
                Text(hata).foregroundStyle(.secondary)
            } else if merkezler.isEmpty {
                ProgressView("Konsept inceleniyor…")
            } else {
                Section {
                    ForEach(merkezler.indices, id: \.self) { i in
                        HStack {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color(red: merkezler[i].x, green: merkezler[i].y, blue: merkezler[i].z))
                                .frame(width: 36, height: 28)
                            Picker("", selection: Binding(get: { adlar[i] }, set: { adlar[i] = $0; kaydet() })) {
                                ForEach(liste, id: \.self) { Text($0).tag($0) }
                            }
                            .labelsHidden()
                            Spacer()
                            Text(Bicim.metrekare(toplamAlan { $0 == i }))
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Konseptteki renk grupları")
                } footer: {
                    Text("Her renk grubuna malzemesini seç. Aynı malzemeyi birden çok gruba verebilirsin; toplamlar birleşir. Gölge veya gökyüzü gibi grupları \"Yok say\" yap.")
                }
                Section("Metraj") {
                    ForEach(toplamlar, id: \.0) { ad, m2 in
                        HStack { Text(ad); Spacer(); Text(Bicim.metrekare(m2)).monospacedDigit() }
                    }
                    let gorunmeyen = toplamAlan { $0 < 0 }
                    if gorunmeyen > 0.01 {
                        HStack { Text("Fotoğrafta görünmeyen alan").foregroundStyle(.secondary); Spacer(); Text(Bicim.metrekare(gorunmeyen)).foregroundStyle(.secondary) }
                    }
                }
                if !sinirlar.isEmpty {
                    Section {
                        ForEach(sinirlar, id: \.0) { ad, m in
                            HStack { Text(ad); Spacer(); Text(Bicim.metre(m)).monospacedDigit() }
                        }
                    } header: {
                        Text("Malzeme sınırları")
                    } footer: {
                        Text("İki malzemenin buluştuğu çizginin uzunluğu (bordür, kenar taşı için). 25 cm ızgarayla ölçüldüğü için basamaklı çıkar; gerçek uzunluk biraz daha kısadır.")
                    }
                }
                Section {
                    NavigationLink {
                        TeklifEkrani(klasor: klasor, fotoAdi: fotoAdi, baslangic: teklifKalemleri)
                    } label: {
                        Label("Fiyat teklifi hazırla (PDF)", systemImage: "turkishlirasign.circle").font(.headline).foregroundStyle(.green)
                    }
                    Button { csvPaylas() } label: { Label("Metraj listesini paylaş (CSV)", systemImage: "tablecells") }
                }
            }
        }
        .navigationTitle("Metraj")
        .navigationBarTitleDisplayMode(.inline)
        .task { await hesapla() }
        .sheet(item: $paylasilan) { PaylasimSayfasi(dosya: $0.url) }
    }

    /// Koşula uyan hücre parçalarının toplam alanı (ölçek düzeltmesi dahil).
    private func toplamAlan(_ kosul: (Int) -> Bool) -> Double {
        zip(etiketler, alanlar).reduce(0) { kosul($1.0) ? $0 + $1.1 * hucreAlani : $0 }
    }

    private var toplamlar: [(String, Double)] {
        var t = [String: Double]()
        for (e, a) in zip(etiketler, alanlar) where e >= 0 && adlar[e] != Self.yokSay { t[adlar[e], default: 0] += a * hucreAlani }
        return t.sorted { $0.value > $1.value }
    }

    private var sinirlar: [(String, Double)] {
        let gorunen = zip(indeksler, etiketler).filter { $0.1 >= 0 && adlar[$0.1] != Self.yokSay }
        let s = Kumeleme.sinirUzunluklari(indeksler: gorunen.map(\.0), adlar: gorunen.map { adlar[$0.1] }, hucre: hucreBoyu)
        return s.map { ($0.key.replacingOccurrences(of: "|", with: " – "), $0.value * olcekKatsayisi) }.sorted { $0.1 > $1.1 }
    }

    /// Teklife giden kalemler: malzeme alanları, malzeme sınırları (bordür), sahaya konan objeler (adet).
    private var teklifKalemleri: [Teklif.Kalem] {
        var l = toplamlar.map { Teklif.Kalem(ad: $0.0, miktar: ($0.1 * 100).rounded() / 100, birim: "m²", birimFiyat: 0) }
        l += sinirlar.map { Teklif.Kalem(ad: String(localized: "Sınır") + " " + $0.0, miktar: ($0.1 * 100).rounded() / 100, birim: "m", birimFiyat: 0) }
        let objeler = Dictionary(grouping: kayit?.objeler ?? [], by: { Kutuphane.oge($0.tur)?.ad ?? $0.tur })
        l += objeler.keys.sorted().map { Teklif.Kalem(ad: $0, miktar: Double(objeler[$0]!.count), birim: String(localized: "adet"), birimFiyat: 0) }
        return l
    }

    private func hesapla() async {
        guard let k = try? Depo.oku(klasor) else { hata = String(localized: "Ölçüm okunamadı."); return }
        guard let foto = k.fotograflar?.first(where: { $0.ad == fotoAdi }),
              let kons = k.konseptler?.first(where: { $0.foto == fotoAdi }),
              let hamGorsel = UIImage(contentsOfFile: klasor.appendingPathComponent(kons.etkinDosya).path)?.cgImage
        else { hata = String(localized: "Önce bu fotoğraf için konsept yükle."); return }
        // Sahaya konan objelerin bölgesi zeminle doldurulur: ağaç, saksı malzeme sayılmaz.
        let gorsel = KonseptTemizleme.temiz(hamGorsel, kamera: foto.kamera, objeler: k.objeler ?? [])
        guard let ag = ZeminKatmani.ag(k) else { hata = String(localized: "Metraj için sınırın kapalı olması gerekir."); return }
        kayit = k
        let sonuc = await Task.detached { () -> ([Kumeleme.Renk], [Int]) in
            let ornek = PikselOrnekleyici(gorsel, enBoy: 640)
            let renkler: [Kumeleme.Renk?] = ag.hucreler.map { h in
                guard let (u, v) = foto.kamera.portreUV(h), (0...1).contains(u), (0...1).contains(v) else { return nil }
                return ornek?.renk(u: u, v: v)
            }
            let gorunen = renkler.compactMap { $0 }
            let m: [Kumeleme.Renk]
            if let kayitli = kons.kumeRenkleri, !kayitli.isEmpty {
                m = kayitli.map { Kumeleme.Renk($0[0], $0[1], $0[2]) }
            } else {
                m = Kumeleme.kOrtalama(gorunen, k: 6).merkezler
            }
            let e = renkler.map { r -> Int in
                guard let r else { return -1 }
                return m.indices.min { ((r - m[$0]) * (r - m[$0])).sum() < ((r - m[$1]) * (r - m[$1])).sum() } ?? -1
            }
            return (m, e)
        }.value
        hucreler = ag.hucreler
        let olcek = k.olcekKatsayisi ?? 1                 // şeritle ölçek düzeltmesi
        hucreAlani = olcek * olcek                         // parça alanlarına çarpan
        alanlar = ag.hucreAlanlari
        indeksler = ag.hucreIndeksleri
        hucreBoyu = ag.hucreBoyu
        olcekKatsayisi = olcek
        merkezler = sonuc.0
        etiketler = sonuc.1
        let l = k.projeTuru == .kisBahcesi ? Self.kisMalzemeler : Self.malzemeler
        adlar = kons.kumeAdlari?.count == merkezler.count ? kons.kumeAdlari! : merkezler.map { l[Self.tahminSirasi($0)] }
        if merkezler.isEmpty { hata = String(localized: "Ölçülen alan bu fotoğrafta görünmüyor.") }
        kaydet()
    }

    /// İlk tahmin: rengin tonuna göre malzeme sırası (kullanıcı düzeltir).
    static func tahminSirasi(_ r: Kumeleme.Renk) -> Int {
        let (R, G, B) = (r.x, r.y, r.z)
        if G > R * 1.12 && G > B * 1.12 { return 0 }                 // yeşil → çim
        if B > R * 1.15 && B > G * 1.0 { return 4 }                  // mavi → su
        if R > G * 1.15 && G > B * 1.1 { return 3 }                  // kahve/turuncu → ahşap
        let parlak = (R + G + B) / 3
        if abs(R - G) < 0.06 && abs(G - B) < 0.08 { return parlak > 0.55 ? 7 : 1 } // gri
        return 2
    }

    private func kaydet() {
        guard var k = kayit, var l = k.konseptler, let i = l.firstIndex(where: { $0.foto == fotoAdi }), !merkezler.isEmpty else { return }
        l[i].kumeRenkleri = merkezler.map { [$0.x, $0.y, $0.z] }
        l[i].kumeAdlari = adlar
        k.konseptler = l
        kayit = k
        try? Depo.kaydet(k, klasor: klasor)
    }

    private func csvPaylas() {
        var satirlar = ["Kalem;Miktar;Birim"]
        for (ad, m2) in toplamlar { satirlar.append("\(ad);\(String(format: "%.2f", m2));m2") }
        for (ad, m) in sinirlar { satirlar.append("Sınır \(ad);\(String(format: "%.2f", m));m") }
        let veri = Data(("\u{FEFF}" + satirlar.joined(separator: "\n")).utf8) // Excel Türkçe karakter için BOM
        let ad = (kayit?.dosyaAdi ?? "olcum") + " metraj.csv"
        if let url = try? Depo.geciciDosya(ad, veri) { paylasilan = PaylasimDosyasi(url: url) }
    }
}

/// Görseli küçültüp piksel rengini okur (0…1 RGB, 3×3 ortalama).
struct PikselOrnekleyici {
    let w: Int, h: Int
    let veri: [UInt8]

    init?(_ g: CGImage, enBoy: Int) {
        let o = min(1, Double(enBoy) / Double(max(g.width, g.height)))
        w = max(1, Int(Double(g.width) * o)); h = max(1, Int(Double(g.height) * o))
        var tampon = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &tampon, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.draw(g, in: CGRect(x: 0, y: 0, width: w, height: h))
        veri = tampon
    }

    func renk(u: Double, v: Double) -> Kumeleme.Renk {
        let x = min(w - 1, max(0, Int(u * Double(w)))), y = min(h - 1, max(0, Int(v * Double(h))))
        var t = Kumeleme.Renk.zero
        var n = 0.0
        for dy in -1...1 { for dx in -1...1 {
            let xx = min(w - 1, max(0, x + dx)), yy = min(h - 1, max(0, y + dy))
            let i = (yy * w + xx) * 4
            t += Kumeleme.Renk(Double(veri[i]), Double(veri[i + 1]), Double(veri[i + 2])) / 255
            n += 1
        } }
        return t / n
    }
}
