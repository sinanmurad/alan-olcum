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
                    OlcumEkrani()
                } label: {
                    Label("Yeni ölçüm", systemImage: "ruler")
                        .font(.headline)
                }
                NavigationLink {
                    TasarimEkrani()
                } label: {
                    Label("Tasarımı alana yerleştir", systemImage: "square.3.layers.3d")
                        .font(.headline)
                }
            } footer: {
                Text("Ölçüm: nişangâhı noktaya getir, \"Nokta ekle\"ye bas. Ölçüler anında görünür; arka planda kayıt alınır.")
            }

            Section("Kayıtlı ölçümler") {
                if taramalar.isEmpty {
                    Text("Henüz kayıtlı ölçüm yok.")
                        .foregroundStyle(.secondary)
                }
                ForEach(taramalar) { t in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.ad).font(.headline)
                        Text(t.ozet).font(.subheadline).foregroundStyle(.secondary)
                        Button {
                            paylas(t)
                        } label: {
                            Label("Gönder", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.borderless)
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

    private func paylas(_ t: TaramaOzeti) {
        do {
            paylasilan = PaylasimDosyasi(url: try Depo.zip(t.klasor))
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
