import AlanCekirdek
import SwiftUI
import UIKit

/// Fotogerçekçi görsel hazırlığı: ölçülü kuşbakışı plan görseli + hazır istem.
/// GPT / Higgsfield'a ikisini birlikte verince ürettiği görsel ölçülere sadık kalır;
/// gelen görsel 2 · Çiz → ⋯ → Tasarım görseli ile plana geri oturtulur.
struct GercekciGorsel: View {
    let klasor: URL
    let kayit: OlcumKaydi
    @Environment(\.dismiss) private var kapat
    @State private var plan: UIImage?
    @State private var istem = ""
    @State private var kopyalandi = false
    @State private var paylasilan: PaylasimDosyasi?
    @State private var gptKalemleri: [Teklif.Kalem]?
    @State private var uyari: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let plan {
                        Image(uiImage: plan).resizable().scaledToFit()
                            .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                    } else {
                        ProgressView()
                    }
                    Button { planPaylas() } label: { Label("1 · Plan görselini kaydet / paylaş", systemImage: "square.and.arrow.up") }
                        .disabled(plan == nil)
                } header: { Text("Ölçülü plan") }
                Section {
                    Text(istem).font(.footnote).textSelection(.enabled)
                    Button {
                        UIPasteboard.general.string = istem
                        kopyalandi = true
                    } label: { Label(kopyalandi ? "Kopyalandı" : "2 · İstemi kopyala", systemImage: kopyalandi ? "checkmark" : "doc.on.doc") }
                } header: { Text("İstem") }
                Section {
                    Text("3 · ChatGPT'de plan görselini ekle, istemi yapıştır, gönder. GPT görselle birlikte \"MALZEME LİSTESİ\" verir.")
                    Button { listeyiAl() } label: {
                        Label("4 · GPT'nin malzeme listesini kopyaladım → teklife aktar", systemImage: "list.clipboard")
                    }
                    Text("5 · İstersen görseli 2 · Çiz → ⋯ → Tasarım görseli ile plana da oturt.")
                } header: { Text("Sonra") }
                .font(.subheadline)
            }
            .navigationTitle("Gerçekçi görsel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Kapat") { kapat() } } }
            .sheet(item: $paylasilan) { d in PaylasimSayfasi(dosya: d.url) }
            .navigationDestination(isPresented: Binding(get: { gptKalemleri != nil }, set: { if !$0 { gptKalemleri = nil } })) {
                TeklifEkrani(klasor: klasor, fotoAdi: kayit.fotograflar?.first?.ad ?? "",
                             baslangic: gptKalemleri ?? [])
            }
            .alert("Liste okunamadı", isPresented: Binding(get: { uyari != nil }, set: { if !$0 { uyari = nil } })) {
                Button("Tamam", role: .cancel) {}
            } message: { Text(uyari ?? "") }
            .task {
                let k = kayit
                let (p, i) = await Task.detached { () -> (UIImage, String) in
                    let kal = BolgeEditoru.kalemler(k)
                    return (DisaAktarim.planGorseli(k, kalemler: kal), DisaAktarim.istem(k, kalemler: kal))
                }.value
                plan = p
                istem = i
            }
        }
    }

    /// Panodaki GPT cevabından "ad | miktar | birim" satırlarını okuyup teklif ekranını açar.
    private func listeyiAl() {
        let metin = UIPasteboard.general.string ?? ""
        let l = MalzemeListesi.coz(metin)
        guard !l.isEmpty else {
            uyari = String(localized: "Panoda malzeme listesi bulunamadı. ChatGPT'de cevabın tamamını (MALZEME LİSTESİ … LİSTE SONU) kopyala, sonra tekrar bas.")
            return
        }
        gptKalemleri = l
    }

    private func planPaylas() {
        guard let v = plan?.pngData() else { return }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("\(kayit.dosyaAdi) plan.png")
        try? v.write(to: u, options: .atomic)
        paylasilan = PaylasimDosyasi(url: u)
    }
}
