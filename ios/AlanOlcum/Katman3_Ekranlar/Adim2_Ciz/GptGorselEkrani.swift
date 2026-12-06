import AlanCekirdek
import SwiftUI
import UIKit

/// Proje · GPT görseli: ölçülü plan + istem → ChatGPT görseli + malzeme listesi → plana oturt, bölgeleri çıkar, listeyi teklife al.
/// Görsel fikirdir; tasarım her zaman ölçülen halihazırın üstünde kalır.
struct GptGorselEkrani: View {
    let klasor: URL
    /// "Görselden bölgeleri çıkar" seçildi: ekran kapanır, Proje ekranı bölgeleri çıkarır.
    let bolgeleriCikar: () -> Void
    @Environment(\.dismiss) private var kapat
    @State private var kayit: OlcumKaydi?
    @State private var plan: UIImage?
    @State private var istem = ""
    @State private var kopyalandi = false
    @State private var paylasilan: PaylasimDosyasi?
    @State private var oturt = false
    @State private var bilgi: String?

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
                    Button { planPaylas() } label: { Label("Plan görselini kaydet / paylaş", systemImage: "square.and.arrow.up") }
                        .disabled(plan == nil)
                    Button {
                        UIPasteboard.general.string = istem
                        kopyalandi = true
                    } label: { Label(kopyalandi ? "İstem kopyalandı" : "İstemi kopyala", systemImage: kopyalandi ? "checkmark" : "doc.on.doc") }
                        .disabled(istem.isEmpty)
                } header: {
                    Text("1 · ChatGPT'ye gönder")
                } footer: {
                    Text("ChatGPT'de plan görselini ekle, istemi yapıştır. Görseli ve \"MALZEME LİSTESİ\"ni ölçülerine göre üretir.")
                }
                Section {
                    Button { oturt = true } label: {
                        Label(kayit?.planGorseli == nil ? "Gelen görseli plana oturt" : "Görseli değiştir / köşeleri yeniden eşle",
                              systemImage: "photo.on.rectangle.angled")
                    }
                    if kayit?.planGorseli != nil {
                        Button { bolgeleriCikar(); kapat() } label: {
                            Label("Görselden bölgeleri çıkar (yapay zekâ)", systemImage: "wand.and.stars")
                        }
                    }
                } header: {
                    Text("2 · Görseli plana oturt")
                } footer: {
                    Text("Görselde P1, P2… köşelerine sırayla dokunursun; görsel ölçülen plana gerçek ölçüsünde oturur ve Proje ekranında altlık olur. Bölgeleri çıkarınca yanlış olanı seçip değiştir; Geri al ile hepsi geri döner.")
                }
                Section {
                    Button { listeyiAl() } label: { Label("ChatGPT cevabını kopyaladım → listeyi al", systemImage: "list.clipboard") }
                    ForEach(Array((kayit?.gptMalzemeleri ?? []).enumerated()), id: \.offset) { _, g in
                        HStack {
                            Text(g.ad)
                            Spacer()
                            Text("\(Bicim.sayi(g.miktar)) \(g.birim)").monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    if !(kayit?.gptMalzemeleri ?? []).isEmpty {
                        Button(role: .destructive) { listeyiSil() } label: { Label("Listeyi sil", systemImage: "trash") }
                    }
                } header: {
                    Text("3 · Malzeme listesi")
                } footer: {
                    Text("Bitki, ağaç, saksı, mobilya, aydınlatma adetleri ve metre kalemleri teklife eklenir. Yüzey m²'leri ölçülen bölgelerden gelir (GPT'nin tahmini değil).")
                }
            }
            .navigationTitle("GPT görseli")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Kapat") { kapat() } } }
            .sheet(item: $paylasilan) { d in PaylasimSayfasi(dosya: d.url) }
            .fullScreenCover(isPresented: $oturt, onDismiss: yukle) {
                if let k = kayit { PlanGorseliEkrani(klasor: klasor, kayit: k) { oturt = false } }
            }
            .alert("Bilgi", isPresented: Binding(get: { bilgi != nil }, set: { if !$0 { bilgi = nil } })) {
                Button("Tamam", role: .cancel) {}
            } message: { Text(bilgi ?? "") }
            .onAppear(perform: yukle)
        }
    }

    private func yukle() {
        guard let k = try? Depo.oku(klasor) else { return }
        kayit = k
        guard plan == nil else { return }
        Task {
            let (p, i) = await Task.detached { () -> (UIImage, String) in
                let kal = BolgeEditoru.kalemler(k)
                return (DisaAktarim.planGorseli(k, kalemler: kal), DisaAktarim.istem(k, kalemler: kal))
            }.value
            plan = p
            istem = i
        }
    }

    private func planPaylas() {
        guard let v = plan?.pngData(), let k = kayit else { return }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("\(k.dosyaAdi) plan.png")
        try? v.write(to: u, options: .atomic)
        paylasilan = PaylasimDosyasi(url: u)
    }

    private func listeyiAl() {
        let l = MalzemeListesi.coz(UIPasteboard.general.string ?? "")
        guard !l.isEmpty, var k = kayit else {
            bilgi = String(localized: "Panoda malzeme listesi bulunamadı. ChatGPT'de cevabın tamamını (MALZEME LİSTESİ … LİSTE SONU) kopyala, sonra tekrar bas.")
            return
        }
        k.gptMalzemeleri = l.map { .init(ad: $0.ad, miktar: $0.miktar, birim: $0.birim) }
        do { try Depo.kaydet(k, klasor: klasor); kayit = k } catch { bilgi = error.localizedDescription; return }
        let eklenen = l.filter { $0.birim != "m²" && $0.birim != "m³" }.count
        bilgi = String(localized: "Liste alındı:") + " \(l.count) " + String(localized: "kalem.") + " \(eklenen) " + String(localized: "adet/metre kalemi teklife eklenecek.")
    }

    private func listeyiSil() {
        guard var k = kayit else { return }
        k.gptMalzemeleri = nil
        try? Depo.kaydet(k, klasor: klasor)
        kayit = k
    }
}
