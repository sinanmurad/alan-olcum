import SwiftUI
import UIKit

/// Fotogerçekçi görsel hazırlığı: ölçülü kuşbakışı plan görseli + hazır istem.
/// GPT / Higgsfield'a ikisini birlikte verince ürettiği görsel ölçülere sadık kalır;
/// gelen görsel 2 · Çiz → ⋯ → Tasarım görseli ile plana geri oturtulur.
struct GercekciGorsel: View {
    let kayit: OlcumKaydi
    @Environment(\.dismiss) private var kapat
    @State private var plan: UIImage?
    @State private var istem = ""
    @State private var kopyalandi = false
    @State private var paylasilan: PaylasimDosyasi?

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
                    Text("3 · ChatGPT'de (ya da Higgsfield'da) plan görselini ekle, istemi yapıştır, gönder.")
                    Text("4 · Gelen görseli kaydet; uygulamada 2 · Çiz → ⋯ → Tasarım görseli ile köşelerini eşle. Artık görsel ölçülerinle birebir.")
                } header: { Text("Sonra") }
                .font(.subheadline)
            }
            .navigationTitle("Gerçekçi görsel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Kapat") { kapat() } } }
            .sheet(item: $paylasilan) { d in PaylasimSayfasi(dosya: d.url) }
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

    private func planPaylas() {
        guard let v = plan?.pngData() else { return }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("\(kayit.dosyaAdi) plan.png")
        try? v.write(to: u, options: .atomic)
        paylasilan = PaylasimDosyasi(url: u)
    }
}
