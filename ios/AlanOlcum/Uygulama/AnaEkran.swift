import SwiftUI
import AlanCekirdek

struct AnaEkran: View {
    @State private var taramalar: [TaramaOzeti] = []
    @State private var paylasilan: PaylasimDosyasi?
    @State private var hata: String?

    var body: some View {
        List {
            Section {
                NavigationLink {
                    OlcumEkrani(proje: .bahce)
                } label: {
                    Label("Yeni bahçe ölçümü", systemImage: "tree")
                        .font(.headline)
                }
                NavigationLink {
                    OlcumEkrani(proje: .kisBahcesi)
                } label: {
                    Label("Yeni kış bahçesi / teras / balkon", systemImage: "sun.horizon")
                        .font(.headline)
                }
            } footer: {
                Text("Ölçüm: sıfır noktası (±0.00) → sınır köşeleri → kot noktaları; arada kamera düğmesiyle konsept fotoğrafları çek. Kayıtlı ölçüme dokununca: plan, PDF/DXF, hafriyat, konsept, metraj ve sahada gösterim.")
            }

            Section("Kayıtlı ölçümler") {
                if taramalar.isEmpty {
                    Text("Henüz kayıtlı ölçüm yok.")
                        .foregroundStyle(.secondary)
                }
                ForEach(taramalar) { t in
                    VStack(alignment: .leading, spacing: 4) {
                        NavigationLink {
                            OlcumDetay(klasor: t.klasor)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.ad).font(.headline)
                                Text(t.ozet).font(.subheadline).foregroundStyle(.secondary)
                                Text("Plan, PDF/DXF, hafriyat").font(.caption).foregroundStyle(.green)
                            }
                        }
                        HStack(spacing: 16) {
                            Button {
                                paylas(t, tam: false)
                            } label: {
                                Label("Ölçümü gönder", systemImage: "square.and.arrow.up")
                            }
                            Button {
                                paylas(t, tam: true)
                            } label: {
                                Label("Tam kayıt (büyük)", systemImage: "photo.stack")
                            }
                            .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                        .font(.subheadline)
                        .padding(.top, 2)
                    }
                }
                .onDelete { idx in
                    for i in idx { Depo.sil(taramalar[i].klasor) }
                    taramalar = Depo.taramalar()
                }
            }
        }
        .navigationTitle("Alan Ölçüm")
        .onAppear { taramalar = Depo.taramalar() }
        .sheet(item: $paylasilan) { d in
            PaylasimSayfasi(dosya: d.url)
        }
        .alert("Hata", isPresented: Binding(get: { hata != nil }, set: { if !$0 { hata = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(hata ?? "")
        }
    }

    private func paylas(_ t: TaramaOzeti, tam: Bool) {
        do {
            paylasilan = PaylasimDosyasi(url: tam ? try Depo.zip(t.klasor) : try Depo.olcumDosyasi(t.klasor))
        } catch {
            hata = error.localizedDescription
        }
    }
}

struct PaylasimDosyasi: Identifiable {
    let url: URL
    var id: String { url.path }
}

struct PaylasimSayfasi: UIViewControllerRepresentable {
    let dosya: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [dosya], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
