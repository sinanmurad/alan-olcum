import AlanCekirdek
import SwiftUI

/// Bir projenin ana ekranı: Netcad mantığıyla 4 adım, her biri bir öncekinin üstüne kurulur.
///  1 Halihazır (ölçü, kot, eğim, mevcut ögeler, fotoğraflar)
///  2 Proje (peyzaj çizimi halihazırın üstüne; GPT görseli fikir ve altlık olarak)
///  3 Altyapı (zemin hazırlığı, drenaj, sulama, aydınlatma, hafriyat)
///  4 Sunum (teklif, müşteriye link, 3B, AR, PDF/DXF/OBJ)
struct ProjeEkrani: View {
    let klasor: URL
    @State private var kayit: OlcumKaydi?

    private var bolgeSayisi: Int { kayit?.bolgeler?.count ?? 0 }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let k = kayit {
                    let p = k.plan
                    let mevcut = k.mevcut?.count ?? 0
                    adim(1, "Halihazır", tamam: k.kapali,
                         alt: k.kapali
                            ? "\(Bicim.metrekare(p.alan)) · \(p.sinir.count) köşe · \(p.otoKotlar.count + p.kotNoktalari.count) kot" + (mevcut > 0 ? " · \(mevcut) mevcut öge" : "")
                            : String(localized: "Sınır kapanmamış: alan hesaplanamaz"),
                         simge: "map") {
                        HalihazirEkrani(klasor: klasor)
                    }
                    adim(2, "Proje", tamam: bolgeSayisi > 0,
                         alt: bolgeSayisi > 0 ? "\(bolgeSayisi) " + String(localized: "bölge") + ((k.objeler ?? []).isEmpty ? "" : " · \(k.objeler!.count) " + String(localized: "donatı"))
                                              : String(localized: "Zemin, yol, alan çiz; GPT görselini altlık yap"),
                         simge: "pencil.tip", kilitli: !k.kapali) {
                        BolgeEditoru(klasor: klasor)
                    }
                    adim(3, "Altyapı", tamam: bolgeSayisi > 0 && k.altyapi != nil,
                         alt: bolgeSayisi > 0 ? String(localized: "Zemin hazırlığı, drenaj, sulama, aydınlatma, hafriyat")
                                              : String(localized: "Önce 2 · Proje'de çiz"),
                         simge: "square.3.layers.3d.down.right", kilitli: bolgeSayisi == 0) {
                        AltyapiEkrani(klasor: klasor)
                    }
                    adim(4, "Sunum", tamam: false,
                         alt: bolgeSayisi > 0 ? String(localized: "Teklif, müşteriye link, 3B, AR, PDF / DXF / OBJ")
                                              : String(localized: "Önce 2 · Proje'de çiz"),
                         simge: "person.crop.rectangle", kilitli: bolgeSayisi == 0) {
                        SunumEkrani(klasor: klasor)
                    }
                } else {
                    ProgressView().padding(40)
                }
            }
            .padding(16)
        }
        .navigationTitle(kayit?.ad ?? "")
        .navigationBarTitleDisplayMode(.large)
        .onAppear { kayit = try? Depo.oku(klasor) }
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
                        Text("\(no) · ").font(.title3.weight(.bold)) + Text(ad).font(.title3.weight(.bold))
                    }
                    Text(alt).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: kilitli ? "lock.fill" : "chevron.right").foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 92)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
            .opacity(kilitli ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(kilitli)
    }
}

/// Teklif: proje + altyapı + hafriyat + GPT adetleri arka planda hesaplanır, sonra teklif ekranı açılır.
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
            let k = (try? Depo.oku(klasor)) ?? kayit
            kalemler = await Task.detached { ProjeHesap.kalemler(k) }.value
        }
    }
}
