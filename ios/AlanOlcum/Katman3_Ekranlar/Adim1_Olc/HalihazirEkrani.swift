import AlanCekirdek
import SwiftUI

/// ADIM 1 · Halihazır: ölçülen sınır ve kotlar, arazi yapısı (eğim, su yönü), sahadaki mevcut ögeler
/// (kalacak ağaç, duvar, rögar, kapı, merdiven) ve fotoğraflar (çekildikleri yerde, belge olarak).
/// Proje bu halihazırın üstüne çizilir.
struct HalihazirEkrani: View {
    let klasor: URL
    @State private var kayit: OlcumKaydi?
    @State private var veri: HalihazirCizim.Veri?
    @State private var ekle: MevcutTur?
    @State private var gecici: [Bolge.N2] = []
    @State private var secili: String?
    @State private var acikFoto: OlcumKaydi.KayitliFoto?
    @State private var hata: String?

    var body: some View {
        List {
            if let k = kayit, let v = veri {
                Section {
                    GeometryReader { geo in
                        let d = PlanDonusum(plan: v.plan, boyut: geo.size)
                        Canvas { ctx, _ in HalihazirCizim.ciz(ctx, v, d, secili: secili, gecici: gecici) }
                            .contentShape(Rectangle())
                            .onTapGesture { q in dokun(q, d) }
                    }
                    .frame(height: 380)
                    .listRowInsets(EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6))
                    mevcutAraclari
                } footer: {
                    Text(ipucu)
                }
                if !(k.mevcut ?? []).isEmpty {
                    Section("Mevcut durum") {
                        ForEach(k.mevcut ?? []) { m in
                            let t = MevcutTur(rawValue: m.tur)
                            Label(t?.ad ?? m.tur, systemImage: t?.simge ?? "mappin")
                                .foregroundStyle(m.id == secili ? .red : .primary)
                                .contentShape(Rectangle())
                                .onTapGesture { secili = secili == m.id ? nil : m.id }
                        }
                        .onDelete { mevcutSil($0) }
                    }
                }
                araziBolumu(k, v)
                fotoBolumu(k)
                duzeltmeBolumu(k)
            } else {
                ProgressView()
            }
        }
        .navigationTitle("1 · Halihazır")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: yukle)
        .sheet(item: $acikFoto) { f in fotoSayfasi(f) }
        .alert("Hata", isPresented: Binding(get: { hata != nil }, set: { if !$0 { hata = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(hata ?? "") }
    }

    private var ipucu: String {
        if let t = ekle {
            if t.cizgi { return gecici.isEmpty ? String(localized: "Duvarın başladığı yere dokun.") : String(localized: "Bittiği yere dokun. Köşe varsa sırayla dokun, sonra \"Bitti\".") }
            return String(localized: "Plana dokun:") + " " + t.kisaAd + " " + String(localized: "oraya konur.")
        }
        return String(localized: "Sahada kalacak ağaç, duvar, rögar, kapı gibi ögeleri ekle; proje bunların üstüne çizilir. Mor noktalar fotoğrafların çekildiği yer: dokun, aç.")
    }

    private var mevcutAraclari: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(MevcutTur.allCases) { t in
                    Button {
                        gecici = []
                        ekle = ekle == t ? nil : t
                    } label: {
                        Label(t.kisaAd, systemImage: t.simge)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(ekle == t ? Color.green.opacity(0.3) : Color(.tertiarySystemFill), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                if ekle?.cizgi == true, gecici.count >= 2 {
                    Button("Bitti") { duvarBitir() }.bold().buttonStyle(.borderedProminent)
                }
            }
        }
    }

    // MARK: - Bölümler

    @ViewBuilder private func araziBolumu(_ k: OlcumKaydi, _ v: HalihazirCizim.Veri) -> some View {
        let p = v.plan
        Section {
            satir("Alan", p.kapali ? Bicim.metrekare(p.alan) : "—")
            satir("Çevre", Bicim.metre(p.cevre))
            satir("Köşe", "\(p.sinir.count)")
            ForEach(Array(p.kenarlar.enumerated()), id: \.offset) { _, e in
                satir("\(e.0.ad)–\(e.1.ad)", Bicim.metre(e.2))
            }
            if let a = v.analiz {
                satir("Kot aralığı", "\(Zemin.kotMetni(a.enAlcak)) … \(Zemin.kotMetni(a.enYuksek))")
                satir("Ortalama eğim", String(format: "%%%.1f", a.egimYuzde))
                satir("Su yönü", suYonu(a, p))
            }
            satir("Kot noktası", "\(p.kotNoktalari.count) elle · \(p.otoKotlar.count) otomatik")
            if k.sifir == nil { Text("Sıfır noktası işaretlenmemiş: P1 ±0.00 sayıldı.").font(.footnote).foregroundStyle(.secondary) }
        } header: {
            Text("Ölçüler ve arazi yapısı")
        } footer: {
            Text("Kotlar ±0.00 noktasına göredir. Eğim ve su yönü ölçülen tüm kotlardan çıkar; drenaj 3 · Altyapı'da buna göre hesaplanır.")
        }
    }

    private func suYonu(_ a: Arazi.Analiz, _ p: Plan) -> String {
        guard a.akis != nil, let i = a.enAlcakKenar, p.sinir.count > 1 else { return String(localized: "Düz (eğim yok)") }
        let x = p.sinir[i].ad, y = p.sinir[(i + 1) % p.sinir.count].ad
        return "\(x)–\(y) " + String(localized: "kenarına doğru")
    }

    @ViewBuilder private func fotoBolumu(_ k: OlcumKaydi) -> some View {
        Section {
            ForEach(k.fotograflar ?? []) { f in
                Button { acikFoto = f } label: {
                    HStack {
                        FotoKucuk(url: klasor.appendingPathComponent(f.dosya))
                        Text(f.ad).font(.headline)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
            }
            .onDelete { fotoSil($0) }
            if k.kapali {
                NavigationLink { FotoEkleEkrani(klasor: klasor) } label: {
                    Label("Fotoğraf ekle (sahada)", systemImage: "camera")
                }
            }
        } header: {
            Text("Fotoğraflar")
        } footer: {
            Text("Fotoğraflar alanın belgesidir; planda çekildikleri yerde mor nokta olarak görünür.")
        }
    }

    @ViewBuilder private func duzeltmeBolumu(_ k: OlcumKaydi) -> some View {
        Section {
            Stepper(value: Binding(get: { (kayit?.kosePayi ?? 0) * 100 }, set: { kosePayi($0 / 100) }), in: 0...50, step: 1) {
                HStack { Text("Köşe payı"); Spacer(); Text("\(Int(((kayit?.kosePayi ?? 0) * 100).rounded())) cm").monospacedDigit().foregroundStyle(.secondary) }
            }
            ForEach(k.kotNoktalari ?? [], id: \.ad) { n in satir(n.ad, n.kot.map { Zemin.kotMetni($0) } ?? "—") }
                .onDelete { kotSil($0) }
        } header: {
            Text("Düzeltme")
        } footer: {
            Text("Köşe payı: köşeye ulaşamayıp noktayı içeriden koyduysan duvarlara olan dik uzaklık. Yanlış konmuş elle kot noktasını sola kaydırıp sil.")
        }
    }

    private func fotoSayfasi(_ f: OlcumKaydi.KayitliFoto) -> some View {
        NavigationStack {
            Group {
                if let g = UIImage(contentsOfFile: klasor.appendingPathComponent(f.dosya).path) {
                    Image(uiImage: g).resizable().scaledToFit()
                } else {
                    Text("Fotoğraf açılamadı.").foregroundStyle(.secondary)
                }
            }
            .navigationTitle(f.ad)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Kapat") { acikFoto = nil } } }
        }
    }

    private func satir(_ a: String, _ b: String) -> some View {
        HStack { Text(a); Spacer(); Text(b).monospacedDigit().foregroundStyle(.secondary) }
    }

    // MARK: - İşlemler

    private func yukle() {
        guard let k = try? Depo.oku(klasor) else { hata = String(localized: "Ölçüm okunamadı."); return }
        kayit = k
        var v = HalihazirCizim.veri(k)
        v.analiz = ProjeHesap.analiz(k)
        veri = v
    }

    private func kaydet(_ k: OlcumKaydi) {
        do { try Depo.kaydet(k, klasor: klasor); yukle() } catch { hata = error.localizedDescription }
    }

    private func dokun(_ q: CGPoint, _ d: PlanDonusum) {
        guard var k = kayit, let v = veri else { return }
        let p = d.plan(q)
        if let t = ekle {
            if t.cizgi {
                gecici.append(p)
                return
            }
            let w = dunya(p, k)
            k.mevcut = (k.mevcut ?? []) + [.init(id: UUID().uuidString, tur: t.rawValue, noktalar: [w])]
            kaydet(k)
            return
        }
        // Fotoğraf noktasına dokunuldu mu?
        if let f = v.fotolar.first(where: { hypot(d.ekran($0.konum).x - q.x, d.ekran($0.konum).y - q.y) < 22 }),
           let kf = k.fotograflar?.first(where: { $0.ad == f.ad }) {
            acikFoto = kf
            return
        }
        // Mevcut ögeye dokunuldu mu? (seç; silmek için listeden kaydır)
        secili = v.mevcut.first { m in m.noktalar.contains { hypot(d.ekran($0).x - q.x, d.ekran($0).y - q.y) < 24 } }?.id
    }

    private func duvarBitir() {
        guard var k = kayit, gecici.count >= 2 else { return }
        k.mevcut = (k.mevcut ?? []) + [.init(id: UUID().uuidString, tur: MevcutTur.duvar.rawValue, noktalar: gecici.map { dunya($0, k) })]
        gecici = []
        ekle = nil
        kaydet(k)
    }

    /// Plan noktası → dünya [x, z] (kayıt dünya koordinatında tutulur).
    private func dunya(_ p: Bolge.N2, _ k: OlcumKaydi) -> [Double] {
        let o = k.olcekKatsayisi ?? 1
        let w = Bolge.Eksen(sinir: k.sinir).dunyaya((p.x / o, p.y / o))
        return [w.x, w.z]
    }

    private func mevcutSil(_ i: IndexSet) {
        guard var k = kayit else { return }
        k.mevcut?.remove(atOffsets: i)
        secili = nil
        kaydet(k)
    }

    private func kosePayi(_ m: Double) {
        guard var k = kayit else { return }
        k.kosePayi = m == 0 ? nil : m
        kaydet(k)
    }

    private func kotSil(_ i: IndexSet) {
        guard var k = kayit else { return }
        k.kotNoktalari?.remove(atOffsets: i)
        kaydet(k)
    }

    private func fotoSil(_ i: IndexSet) {
        guard var k = kayit else { return }
        let l = k.fotograflar ?? []
        let silinen = i.map { l[$0] }
        let adlar = Set(silinen.map(\.ad))
        for f in silinen { try? FileManager.default.removeItem(at: klasor.appendingPathComponent(f.dosya)) }
        for c in (k.konseptler ?? []) where adlar.contains(c.foto) {
            try? FileManager.default.removeItem(at: klasor.appendingPathComponent(c.dosya))
            if let h = c.hamDosya { try? FileManager.default.removeItem(at: klasor.appendingPathComponent(h)) }
        }
        k.fotograflar = l.filter { !adlar.contains($0.ad) }
        k.konseptler = (k.konseptler ?? []).filter { !adlar.contains($0.foto) }
        kaydet(k)
    }
}
