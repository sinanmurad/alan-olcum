import AlanCekirdek
import SwiftUI

/// Bir projenin ana ekranı: 3 adım. 1 Ölç → 2 Çiz → 3 Teklif. Gösterim ve diğer araçlar altta, ayrı.
/// Her adım tek iş yapar; bir adım bitmeden sonraki kilitli görünür.
struct ProjeEkrani: View {
    let klasor: URL
    @State private var kayit: OlcumKaydi?
    @State private var ucBoyut = false
    @State private var gercekci = false
    @State private var linkAcik = false

    private var bolgeSayisi: Int { kayit?.bolgeler?.count ?? 0 }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let k = kayit {
                    let p = k.plan
                    adim(1, "Ölç", tamam: true,
                         alt: k.kapali ? "\(Bicim.metrekare(p.alan)) · \(p.sinir.count) köşe · kotlar otomatik"
                                       : String(localized: "Sınır kapanmamış: alan hesaplanamaz"),
                         simge: "ruler") {
                        OlcumOzeti(kayit: k)
                    }
                    adim(2, "Çiz", tamam: bolgeSayisi > 0,
                         alt: bolgeSayisi > 0 ? "\(bolgeSayisi) " + String(localized: "bölge çizildi")
                                              : String(localized: "Zemin seç, yol ve alanları çiz"),
                         simge: "pencil.tip", kilitli: !k.kapali) {
                        BolgeEditoru(klasor: klasor)
                    }
                    adim(3, "Teklif", tamam: false,
                         alt: bolgeSayisi > 0 ? String(localized: "Metraj hazır, fiyatları gir, PDF gönder")
                                              : String(localized: "Önce 2. adımda çiz"),
                         simge: "turkishlirasign.circle", kilitli: bolgeSayisi == 0) {
                        TeklifHazirla(klasor: klasor, kayit: k)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Müşteriye göster").font(.headline)
                        HStack(spacing: 10) {
                            Button { ucBoyut = true } label: { kucuk("3B görünüm", "cube") }
                                .disabled(bolgeSayisi == 0)
                            NavigationLink { SahaGosterimi(klasor: klasor) } label: { kucuk("Sahada (AR)", "arkit") }
                                .disabled(!k.kapali)
                        }
                        HStack(spacing: 10) {
                            Button { linkAcik = true } label: { kucuk("Müşteriye link (WhatsApp)", "link") }
                                .disabled(bolgeSayisi == 0)
                            Button { gercekci = true } label: { kucuk("Gerçekçi görsel (GPT)", "sparkles") }
                                .disabled(bolgeSayisi == 0)
                        }
                    }
                    .padding(.top, 8)

                    NavigationLink { OlcumDetay(klasor: klasor) } label: {
                        HStack {
                            Image(systemName: "square.grid.2x2")
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Diğer araçlar").font(.headline)
                                Text("Kotlu plan PDF/DXF · hafriyat · konsept · fotoğraf ekle · USDZ").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }
                        .padding(14)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                } else {
                    ProgressView().padding(40)
                }
            }
            .padding(16)
        }
        .navigationTitle(kayit?.ad ?? "")
        .navigationBarTitleDisplayMode(.large)
        .onAppear { kayit = try? Depo.oku(klasor) }
        .sheet(isPresented: $ucBoyut) { if let k = kayit { TasarimUcBoyut(kayit: k) } }
        .sheet(isPresented: $gercekci) { if let k = kayit { GercekciGorsel(klasor: klasor, kayit: k) } }
        .sheet(isPresented: $linkAcik) { if let k = kayit { MusteriLinkiEkrani(kayit: k) } }
    }

    private func adim<Hedef: View>(_ no: Int, _ ad: LocalizedStringKey, tamam: Bool, alt: String, simge: String,
                                   kilitli: Bool = false, @ViewBuilder hedef: @escaping () -> Hedef) -> some View {
        NavigationLink { hedef() } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(tamam ? Color.green : Color(.tertiarySystemFill))
                    if tamam {
                        Image(systemName: "checkmark").font(.title2.weight(.bold)).foregroundStyle(.white)
                    } else {
                        Text("\(no)").font(.title.weight(.heavy))
                    }
                }
                .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Image(systemName: simge)
                        Text(ad).font(.title3.weight(.bold))
                    }
                    Text(alt).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: kilitli ? "lock.fill" : "chevron.right").foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 92)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(!tamam && !kilitli ? Color.green : .clear, lineWidth: 2))
            .opacity(kilitli ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(kilitli)
    }

    private func kucuk(_ ad: LocalizedStringKey, _ simge: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: simge).font(.title2)
            Text(ad).font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity, minHeight: 72)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
    }
}

/// Adım 1'in özeti: plan çizimi ve temel ölçüler (salt okunur). Ayrıntılar "Diğer araçlar"da.
struct OlcumOzeti: View {
    let kayit: OlcumKaydi

    var body: some View {
        let p = kayit.plan
        List {
            Section {
                PlanCizimi(plan: p)
                    .frame(height: 320)
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            }
            Section {
                satir("Alan", p.kapali ? Bicim.metrekare(p.alan) : "—")
                satir("Çevre", Bicim.metre(p.cevre))
                satir("Köşe", "\(p.sinir.count)")
                satir("Kot noktası", "\(p.kotNoktalari.count + p.otoKotlar.count) (otomatik dahil)")
            } footer: {
                Text("Ölçüm bitti. Sıradaki adım: 2 · Çiz.")
            }
        }
        .navigationTitle("1 · Ölç")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func satir(_ a: LocalizedStringKey, _ b: String) -> some View {
        HStack { Text(a); Spacer(); Text(b).monospacedDigit().foregroundStyle(.secondary) }
    }
}

/// Adım 3: görünen alanlar arka planda hesaplanır, sonra teklif ekranı açılır.
struct TeklifHazirla: View {
    let klasor: URL
    let kayit: OlcumKaydi
    @State private var kalemler: [Teklif.Kalem]?

    var body: some View {
        Group {
            if let kalemler {
                TeklifEkrani(klasor: klasor, fotoAdi: kayit.fotograflar?.first?.ad ?? "", baslangic: kalemler)
            } else {
                ProgressView("Metraj hesaplanıyor…")
            }
        }
        .task {
            let k = kayit
            kalemler = await Task.detached { BolgeEditoru.kalemler(k) }.value
        }
    }
}
