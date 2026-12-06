import AlanCekirdek
import SwiftUI
import UIKit

/// Fiyat teklifi: metrajdaki kalemler × birim fiyat (telefonda saklanır, bir kez girilir), işçilik, KDV → markalı PDF.
struct TeklifEkrani: View {
    let klasor: URL
    let fotoAdi: String
    let baslangic: [Teklif.Kalem]

    @AppStorage("firmaAdi") private var firmaAdi = "Bahçem Peyzaj"
    @AppStorage("firmaIletisim") private var firmaIletisim = ""
    @AppStorage("iscilikYuzde") private var iscilikYuzde = 0.0
    @AppStorage("kdvYuzde") private var kdvYuzde = 20.0
    @AppStorage("teklifGecerlilik") private var gecerlilik = 15
    @State private var musteri = ""
    @State private var kalemler: [Teklif.Kalem] = []
    @State private var fiyatMetni: [String] = []   // yazılırken anında okunur (son yazılan fiyat kaybolmasın)
    @FocusState private var odak: Int?
    @State private var paylasilan: PaylasimDosyasi?
    @State private var hata: String?

    static let fiyatAnahtari = "birimFiyatlar"
    static func kayitliFiyatlar() -> [String: Double] {
        (UserDefaults.standard.dictionary(forKey: fiyatAnahtari) as? [String: Double]) ?? [:]
    }

    private var ozet: Teklif.Ozet { Teklif.ozet(kalemler, iscilikYuzde: iscilikYuzde, kdvYuzde: kdvYuzde) }

    var body: some View {
        Form {
            Section("Firma ve müşteri") {
                TextField("Firma adı", text: $firmaAdi)
                TextField("Firma iletişim (telefon, web)", text: $firmaIletisim)
                TextField("Müşteri adı", text: $musteri)
            }
            Section {
                ForEach(kalemler.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(kalemler[i].ad).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(Self.para(kalemler[i].tutar)).monospacedDigit()
                        }
                        HStack {
                            Text("\(Self.sayi(kalemler[i].miktar)) \(kalemler[i].birim) ×").foregroundStyle(.secondary)
                            TextField("Birim fiyat", text: Binding(get: { i < fiyatMetni.count ? fiyatMetni[i] : "" },
                                                                   set: { fiyatMetniDegisti(i, $0) }))
                                .keyboardType(.decimalPad)
                                .focused($odak, equals: i)
                                .frame(maxWidth: 110)
                                .textFieldStyle(.roundedBorder)
                            Text("₺/\(kalemler[i].birim)").foregroundStyle(.secondary)
                        }
                        .font(.footnote)
                    }
                }
                .onDelete { kalemler.remove(atOffsets: $0); fiyatMetni.remove(atOffsets: $0) }
            } header: {
                Text("Kalemler")
            } footer: {
                Text("Birim fiyatları bir kez gir; telefonda saklanır, sonraki tekliflerde kendiliğinden gelir. İstemediğin kalemi sola kaydırıp sil.")
            }
            Section("İşçilik ve vergi") {
                Stepper(value: $iscilikYuzde, in: 0...100, step: 5) { HStack { Text("İşçilik"); Spacer(); Text("%\(Int(iscilikYuzde))").monospacedDigit() } }
                Stepper(value: $kdvYuzde, in: 0...30, step: 1) { HStack { Text("KDV"); Spacer(); Text("%\(Int(kdvYuzde))").monospacedDigit() } }
                Stepper(value: $gecerlilik, in: 1...90) { HStack { Text("Geçerlilik"); Spacer(); Text("\(gecerlilik) gün").monospacedDigit() } }
            }
            Section("Toplam") {
                satir("Malzeme ve uygulama", ozet.araToplam)
                if ozet.iscilik > 0 { satir("İşçilik", ozet.iscilik) }
                satir("KDV", ozet.kdv)
                satir("Genel toplam", ozet.genelToplam).font(.headline)
            }
            Section {
                Button { pdfPaylas() } label: { Label("Teklif PDF'i oluştur ve paylaş", systemImage: "doc.richtext") }
                    .disabled(kalemler.isEmpty)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Bitti") { odak = nil } }
        }
        .navigationTitle("Fiyat teklifi")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard kalemler.isEmpty else { return }
            let f = Self.kayitliFiyatlar()
            kalemler = baslangic.map { var k = $0; k.birimFiyat = f[$0.ad] ?? 0; return k }
            fiyatMetni = kalemler.map { $0.birimFiyat == 0 ? "" : Self.sayi($0.birimFiyat) }
            if musteri.isEmpty { musteri = (try? Depo.oku(klasor))?.ad ?? "" }
        }
        .sheet(item: $paylasilan) { PaylasimSayfasi(dosya: $0.url) }
        .alert("Hata", isPresented: Binding(get: { hata != nil }, set: { if !$0 { hata = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(hata ?? "") }
    }

    private func satir(_ a: String, _ t: Double) -> some View {
        HStack { Text(a); Spacer(); Text(Self.para(t)).monospacedDigit() }
    }

    private func fiyatMetniDegisti(_ i: Int, _ m: String) {
        guard i < fiyatMetni.count else { return }
        fiyatMetni[i] = m
        var temiz = m.replacingOccurrences(of: " ", with: "")
        if temiz.contains(",") { temiz = temiz.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") } // 1.250,50
        fiyatAyarla(i, Double(temiz) ?? 0)
    }

    private func fiyatAyarla(_ i: Int, _ f: Double) {
        kalemler[i].birimFiyat = max(0, f)
        var d = Self.kayitliFiyatlar()
        d[kalemler[i].ad] = max(0, f)
        UserDefaults.standard.set(d, forKey: Self.fiyatAnahtari)
    }

    static func para(_ x: Double) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return (f.string(from: NSNumber(value: x)) ?? String(format: "%.2f", x)) + " ₺"
    }

    static func sayi(_ x: Double) -> String { String(format: "%.2f", x).replacingOccurrences(of: ".", with: ",") }

    private func pdfPaylas() {
        odak = nil
        let k = try? Depo.oku(klasor)
        // Teklife eklenecek görsel: plana oturtulmuş GPT görseli; yoksa çizilen projenin ölçülü planı
        var konsept: UIImage?
        if let g = k?.planGorseli { konsept = UIImage(contentsOfFile: klasor.appendingPathComponent(g.dosya).path) }
        if konsept == nil, let k, !(k.bolgeler ?? []).isEmpty { konsept = DisaAktarim.planGorseli(k, kalemler: kalemler) }
        let veri = TeklifPDF.olustur(firma: firmaAdi, iletisim: firmaIletisim, musteri: musteri, proje: k?.ad ?? "",
                                     kalemler: kalemler, ozet: ozet, iscilikYuzde: iscilikYuzde, kdvYuzde: kdvYuzde,
                                     gecerlilik: gecerlilik, konsept: konsept)
        do {
            let ad = (k?.dosyaAdi ?? "olcum") + " teklif.pdf"
            paylasilan = PaylasimDosyasi(url: try Depo.geciciDosya(ad, veri))
        } catch { hata = error.localizedDescription }
    }
}

enum TeklifPDF {
    static func olustur(firma: String, iletisim: String, musteri: String, proje: String, kalemler: [Teklif.Kalem],
                        ozet: Teklif.Ozet, iscilikYuzde: Double, kdvYuzde: Double, gecerlilik: Int, konsept: UIImage?) -> Data {
        let sayfa = CGRect(x: 0, y: 0, width: 595, height: 842) // A4, punto
        let kenar: CGFloat = 40
        let yesil = UIColor(red: 0.12, green: 0.42, blue: 0.24, alpha: 1)
        let r = UIGraphicsPDFRenderer(bounds: sayfa)
        return r.pdfData { ctx in
            ctx.beginPage()
            var y: CGFloat = kenar
            func yaz(_ m: String, _ font: UIFont, _ renk: UIColor = .black, x: CGFloat = kenar, genislik: CGFloat = 515, hiza: NSTextAlignment = .left) -> CGFloat {
                let p = NSMutableParagraphStyle(); p.alignment = hiza
                let a: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: renk, .paragraphStyle: p]
                let s = NSAttributedString(string: m, attributes: a)
                let h = ceil(s.boundingRect(with: CGSize(width: genislik, height: 1000), options: .usesLineFragmentOrigin, context: nil).height)
                s.draw(with: CGRect(x: x, y: y, width: genislik, height: h), options: .usesLineFragmentOrigin, context: nil)
                return h
            }
            func yeniSayfaGerekirse(_ h: CGFloat) { if y + h > sayfa.height - kenar { ctx.beginPage(); y = kenar } }

            y += yaz(firma, .boldSystemFont(ofSize: 22), yesil)
            if !iletisim.isEmpty { y += yaz(iletisim, .systemFont(ofSize: 10), .darkGray) }
            y += 14
            y += yaz(String(localized: "FİYAT TEKLİFİ"), .boldSystemFont(ofSize: 15))
            let tarih = Date().formatted(date: .long, time: .omitted)
            y += yaz(String(localized: "Müşteri:") + " \(musteri)    " + String(localized: "Proje:") + " \(proje)    " + String(localized: "Tarih:") + " \(tarih)",
                     .systemFont(ofSize: 10), .darkGray)
            y += 12
            if let konsept {
                let oran = konsept.size.width / max(konsept.size.height, 1)
                let h: CGFloat = 200, w = min(515, h * oran)
                konsept.draw(in: CGRect(x: kenar, y: y, width: w, height: h))
                y += h + 12
            }
            // Tablo
            let sutun: [CGFloat] = [kenar, 300, 380, 460]
            func tabloSatiri(_ a: String, _ b: String, _ c: String, _ d: String, kalin: Bool = false) {
                yeniSayfaGerekirse(18)
                let f: UIFont = kalin ? .boldSystemFont(ofSize: 10) : .systemFont(ofSize: 10)
                let h = yaz(a, f, x: sutun[0], genislik: 255)
                _ = yaz(b, f, x: sutun[1], genislik: 75, hiza: .right)
                _ = yaz(c, f, x: sutun[2], genislik: 75, hiza: .right)
                _ = yaz(d, f, x: sutun[3], genislik: 95, hiza: .right)
                y += max(h, 14) + 4
            }
            tabloSatiri(String(localized: "Kalem"), String(localized: "Miktar"), String(localized: "Birim fiyat"), String(localized: "Tutar"), kalin: true)
            UIColor.lightGray.setFill(); UIRectFill(CGRect(x: kenar, y: y - 2, width: 515, height: 0.5))
            for k in kalemler {
                tabloSatiri(k.ad, "\(TeklifEkrani.sayi(k.miktar)) \(k.birim)", TeklifEkrani.para(k.birimFiyat), TeklifEkrani.para(k.tutar))
            }
            UIColor.lightGray.setFill(); UIRectFill(CGRect(x: kenar, y: y, width: 515, height: 0.5))
            y += 8
            tabloSatiri(String(localized: "Malzeme ve uygulama"), "", "", TeklifEkrani.para(ozet.araToplam))
            if ozet.iscilik > 0 { tabloSatiri(String(localized: "İşçilik") + " (%\(Int(iscilikYuzde)))", "", "", TeklifEkrani.para(ozet.iscilik)) }
            tabloSatiri(String(localized: "KDV") + " (%\(Int(kdvYuzde)))", "", "", TeklifEkrani.para(ozet.kdv))
            tabloSatiri(String(localized: "GENEL TOPLAM"), "", "", TeklifEkrani.para(ozet.genelToplam), kalin: true)
            y += 16
            yeniSayfaGerekirse(60)
            y += yaz(String(localized: "Miktarlar sahada telefonla yapılan ölçümden (halihazır) ve bu ölçüye çizilen projeden hesaplanmıştır; uygulama öncesi kesin keşifle güncellenebilir.")
                     + " " + String(localized: "Teklif geçerlilik süresi:") + " \(gecerlilik) " + String(localized: "gün."),
                     .systemFont(ofSize: 9), .darkGray)
        }
    }
}
