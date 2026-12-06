import AlanCekirdek
import SwiftUI

/// ADIM 3 · Altyapı: projenin altına girecek işler, ölçülen arazi ve çizilen bölgelerden hesaplanır.
///  • Zemin hazırlığı: sert zemin altı kazı, stabilize, kum yatağı; çim ve yatak için bitkisel toprak; çakıl altı geotekstil
///  • Drenaj: suyun toplandığı (en alçak) kenara ızgaralı kanal
///  • Sulama: çime sprinkler, bitki yatağına damla, ana hat
///  • Aydınlatma: lambalar arası yer altı kablosu
///  • Hafriyat: hedef kot girilirse kazı / dolgu
/// Hepsi metraja ve teklife girer; planda ayrı renkte görünür.
struct AltyapiEkrani: View {
    let klasor: URL
    @State private var kayit: OlcumKaydi?
    @State private var veri: HalihazirCizim.Veri?
    @State private var sonuc: Altyapi.Sonuc?
    @State private var hafriyat: Hafriyat.Sonuc?
    @State private var hedefMetin = ""
    @State private var hata: String?

    private var ayar: OlcumKaydi.AltyapiKaydi { kayit.map { $0.altyapi ?? ProjeHesap.varsayilanAyar($0) } ?? .init() }

    var body: some View {
        List {
            if let v = veri {
                Section {
                    GeometryReader { geo in
                        let d = PlanDonusum(plan: v.plan, boyut: geo.size)
                        Canvas { ctx, _ in HalihazirCizim.ciz(ctx, v, d) }
                    }
                    .frame(height: 360)
                    .listRowInsets(EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6))
                    lejant
                }
                if let an = v.analiz {
                    Section {
                        HStack { Text("Kot farkı"); Spacer(); Text(String(format: "%.0f cm", (an.enYuksek - an.enAlcak) * 100)).monospacedDigit().foregroundStyle(.secondary) }
                        HStack { Text("Mevcut eğim"); Spacer(); Text(String(format: "%%%.1f", an.egimYuzde)).monospacedDigit().foregroundStyle(.secondary) }
                        Text(egimOnerisi(an, v.plan)).font(.subheadline)
                        if let b = Arazi.basamak(fark: an.enYuksek - an.enAlcak) {
                            Text(String(format: String(localized: "Kot farkı yürüme hattında aşılacaksa: %d basamak × %.0f cm, ya da rampa."), b.adet, b.yukseklik * 100))
                                .font(.subheadline)
                        }
                    } header: {
                        Text("Kot ve eğim (ölçülen arazi)")
                    }
                }
                Section {
                    Toggle(isOn: baglama(\.zeminHazirligi)) { Label("Zemin hazırlığı (kazı, stabilize, kum, toprak)", systemImage: "square.3.layers.3d.down.right") }
                    Toggle(isOn: baglama(\.drenaj)) { Label("Drenaj (en alçak kenara kanal)", systemImage: "drop") }
                    Toggle(isOn: baglama(\.sulama)) { Label("Sulama (sprinkler, damla, ana hat)", systemImage: "sprinkler.and.droplets") }
                    Toggle(isOn: baglama(\.aydinlatma)) { Label("Aydınlatma kablosu", systemImage: "lightbulb") }
                } header: {
                    Text("Yapılacak altyapı işleri")
                } footer: {
                    Text(dipnot)
                }
                if kayit?.projeTuru == .bahce {
                Section {
                    HStack {
                        Text("Hedef kot")
                        Spacer()
                        TextField("ör. -0.10", text: $hedefMetin)
                            .keyboardType(.numbersAndPunctuation)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 120)
                            .onSubmit { hedefKaydet() }
                    }
                    if let h = hafriyat {
                        satir("Kazı", String(format: "%.2f m³", h.kaziM3))
                        satir("Dolgu", String(format: "%.2f m³", h.dolguM3))
                        satir("Net", String(format: "%+.2f m³", h.dolguM3 - h.kaziM3) + (h.dolguM3 >= h.kaziM3 ? " (toprak getirilecek)" : " (toprak atılacak)"))
                    }
                } header: {
                    Text("Tesviye: hafriyat / dolgu")
                } footer: {
                    Text("Bitmiş zeminin kotunu yaz (±0.00'a göre, metre), klavyede Bitti'ye bas. Boş bırakırsan hesaplanmaz.")
                }
                }
                Section {
                    let l = (sonuc?.kalemler ?? []) + hafriyatKalemleri
                    if l.isEmpty {
                        Text("Hesaplanacak altyapı yok. 2 · Proje'de bölge çiz ya da yukarıdan işleri aç.").foregroundStyle(.secondary)
                    }
                    ForEach(Array(l.enumerated()), id: \.offset) { _, k in
                        HStack {
                            Text(k.ad)
                            Spacer()
                            Text("\(Bicim.sayi(k.miktar)) \(k.birim)").monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Altyapı metrajı (teklife girer)")
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle("3 · Altyapı")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: yukle)
        .alert("Hata", isPresented: Binding(get: { hata != nil }, set: { if !$0 { hata = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(hata ?? "") }
    }

    private func egimOnerisi(_ a: Arazi.Analiz, _ p: Plan) -> String {
        guard a.akis != nil, let i = a.enAlcakKenar, p.sinir.count > 1 else {
            return String(format: String(localized: "Zemin düz ölçüldü: sert zemini %%%.0f eğimle tek bir kenara (gidere / bahçeye) yönlendir."), Arazi.doseme)
        }
        let k = "\(p.sinir[i].ad)–\(p.sinir[(i + 1) % p.sinir.count].ad)"
        return String(format: String(localized: "Döşeme eğimi %%%.0f, su %@ kenarına (kanal burada)."), Arazi.doseme, k)
    }

    private var dipnot: String {
        var s = String(localized: "Katmanlar: sert zemin 15 cm stabilize + 5 cm kum; çim 10 cm, bitki yatağı 30 cm bitkisel toprak; çakıl altı geotekstil.")
        if veri?.analiz?.akis == nil { s += " " + String(localized: "Arazi düz ölçüldü: drenaj kanalı önerilmez.") }
        return s
    }

    private var lejant: some View {
        HStack(spacing: 12) {
            lejantOge(.blue, "Drenaj")
            lejantOge(.cyan, "Sulama")
            lejantOge(.yellow, "Kablo")
            lejantOge(.purple, "Fotoğraf")
        }
        .font(.caption)
    }

    private func lejantOge(_ r: Color, _ ad: LocalizedStringKey) -> some View {
        HStack(spacing: 4) { Circle().fill(r).frame(width: 9, height: 9); Text(ad) }
    }

    private var hafriyatKalemleri: [Teklif.Kalem] {
        guard let h = hafriyat else { return [] }
        var l: [Teklif.Kalem] = []
        if h.kaziM3 > 0.004 { l.append(.init(ad: String(localized: "Hafriyat (kazı, hedef kota)"), miktar: h.kaziM3, birim: "m³", birimFiyat: 0)) }
        if h.dolguM3 > 0.004 { l.append(.init(ad: String(localized: "Dolgu (hedef kota)"), miktar: h.dolguM3, birim: "m³", birimFiyat: 0)) }
        return l
    }

    private func satir(_ a: String, _ b: String) -> some View {
        HStack { Text(a); Spacer(); Text(b).monospacedDigit().foregroundStyle(.secondary) }
    }

    private func baglama(_ yol: WritableKeyPath<OlcumKaydi.AltyapiKaydi, Bool>) -> Binding<Bool> {
        Binding(get: { ayar[keyPath: yol] }, set: { yeni in
            guard var k = kayit else { return }
            var a = k.altyapi ?? ProjeHesap.varsayilanAyar(k)
            a[keyPath: yol] = yeni
            k.altyapi = a
            kaydet(k)
        })
    }

    private func hedefKaydet() {
        guard var k = kayit else { return }
        var a = k.altyapi ?? ProjeHesap.varsayilanAyar(k)
        let t = hedefMetin.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "−", with: "-").trimmingCharacters(in: .whitespaces)
        a.hedefKot = t.isEmpty ? nil : Double(t)
        if !t.isEmpty, a.hedefKot == nil { hata = String(localized: "Kot sayı olmalı, ör. -0.10"); return }
        k.altyapi = a
        kaydet(k)
    }

    private func kaydet(_ k: OlcumKaydi) {
        do { try Depo.kaydet(k, klasor: klasor); yukle() } catch { hata = error.localizedDescription }
    }

    private func yukle() {
        guard var k = try? Depo.oku(klasor) else { hata = String(localized: "Ölçüm okunamadı."); return }
        if k.altyapi == nil {                    // ilk açılış: varsayılan işler kaydedilir (adım tamamlandı sayılır)
            k.altyapi = ProjeHesap.varsayilanAyar(k)
            try? Depo.kaydet(k, klasor: klasor)
        }
        kayit = k
        if hedefMetin.isEmpty, let h = k.altyapi?.hedefKot { hedefMetin = String(format: "%.2f", h) }
        let kk = k
        Task {
            let (v, s, h) = await Task.detached { () -> (HalihazirCizim.Veri, Altyapi.Sonuc, Hafriyat.Sonuc?) in
                var v = HalihazirCizim.veri(kk, bolgelerle: true)
                let a = ProjeHesap.analiz(kk)
                v.analiz = a
                let s = ProjeHesap.altyapi(kk, analiz: a)
                v.altyapi = s
                return (v, s, ProjeHesap.hafriyat(kk))
            }.value
            veri = v
            sonuc = s
            hafriyat = h
        }
    }
}
