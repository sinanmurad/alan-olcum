import UniformTypeIdentifiers
import SwiftUI
import AlanCekirdek

struct AnaEkran: View {
    @State private var taramalar: [TaramaOzeti] = []
    @State private var paylasilan: PaylasimDosyasi?
    @State private var hata: String?
    @State private var bilgi: String?
    @State private var geriYukleAcik = false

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
                Text("Her proje 4 adım: 1 Halihazır (köşeler, kotlar otomatik, mevcut ağaç/duvar/rögar) → 2 Proje (peyzaj ölçünün üstüne) → 3 Altyapı (zemin hazırlığı, drenaj, sulama, aydınlatma) → 4 Sunum (teklif, müşteriye link, PDF/DXF). Ölçerken birkaç fotoğraf çek: belge olarak planda yerinde durur.")
            }

            Section("Kayıtlı ölçümler") {
                if taramalar.isEmpty {
                    Text("Henüz kayıtlı ölçüm yok.")
                        .foregroundStyle(.secondary)
                }
                ForEach(taramalar) { t in
                    VStack(alignment: .leading, spacing: 4) {
                        NavigationLink {
                            ProjeEkrani(klasor: t.klasor)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.ad).font(.headline)
                                Text(t.ozet).font(.subheadline).foregroundStyle(.secondary)
                                Text("Halihazır · Proje · Altyapı · Sunum").font(.caption).foregroundStyle(.green)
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
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { yedekle() } label: { Label("Tüm ölçümleri yedekle", systemImage: "externaldrive.badge.icloud") }
                    Button { geriYukleAcik = true } label: { Label("Yedekten geri yükle", systemImage: "arrow.down.doc") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .fileImporter(isPresented: $geriYukleAcik, allowedContentTypes: [.folder]) { sonuc in
            switch sonuc {
            case .success(let url):
                let (e, a) = Depo.geriYukle(url)
                taramalar = Depo.taramalar()
                bilgi = e + a == 0
                    ? String(localized: "Bu klasörde ölçüm bulunamadı. Yedek ZIP'ini önce Dosyalar'da dokunarak aç, çıkan klasörü seç.")
                    : String(localized: "Geri yüklenen ölçüm:") + " \(e)" + (a > 0 ? " · " + String(localized: "zaten var, atlandı:") + " \(a)" : "")
            case .failure(let e):
                hata = e.localizedDescription
            }
        }
        .alert("Bilgi", isPresented: Binding(get: { bilgi != nil }, set: { if !$0 { bilgi = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(bilgi ?? "") }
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

    /// Tüm ölçümler tek ZIP: "Dosyalar'a kaydet" ile iCloud Drive'a koyulur (telefon kaybolsa da kalır).
    private func yedekle() {
        do {
            let z = try Depo.zip(Depo.kok)
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
            let ad = FileManager.default.temporaryDirectory.appendingPathComponent("Alan Olcum yedek \(f.string(from: Date())).zip")
            try? FileManager.default.removeItem(at: ad)
            try FileManager.default.moveItem(at: z, to: ad)
            paylasilan = PaylasimDosyasi(url: ad)
        } catch {
            hata = error.localizedDescription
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
