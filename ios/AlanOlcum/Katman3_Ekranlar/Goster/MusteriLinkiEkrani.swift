import SwiftUI

/// Müşteriye tek link: telefonunun tarayıcısında 3B bahçede gezer (kuşbakışı, içinde yürü, bölgeye git, küçük harita),
/// istenirse teklifi de görür. GPT görseli de (küçültülmüş) linkin içindedir. Uygulama gerekmez; veri hiçbir sunucuya yüklenmez.
struct MusteriLinkiEkrani: View {
    let kayit: OlcumKaydi
    var klasor: URL? = nil
    @Environment(\.dismiss) private var kapat
    @Environment(\.openURL) private var ac
    @State private var fiyatli = true
    @State private var gorselli = true
    @State private var kopyalandi = false

    @State private var link: URL?
    @State private var hazirlaniyor = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Teklif tutarını da göster", isOn: $fiyatli)
                    if kayit.planGorseli != nil { Toggle("GPT görselini linke ekle", isOn: $gorselli) }
                } footer: {
                    Text("Fiyatlar 4 · Sunum → Teklif ekranında girdiğin birim fiyatlardan gelir. Görselli link uzundur; açılmazsa görseli kapatıp kısa link gönder.")
                }
                if let link {
                    Section {
                        ShareLink(item: link, subject: Text("Bahçe tasarımınız"),
                                  message: Text("Bahçenizin 3B tasarımı: linke dokunun, içinde gezebilirsiniz.")) {
                            Label("WhatsApp / mesajla gönder", systemImage: "paperplane.fill").font(.headline)
                        }
                        Button {
                            UIPasteboard.general.url = link
                            kopyalandi = true
                        } label: { Label(kopyalandi ? "Kopyalandı" : "Linki kopyala", systemImage: kopyalandi ? "checkmark" : "doc.on.doc") }
                        Button { ac(link) } label: { Label("Önce kendin aç, bak", systemImage: "safari") }
                    } footer: {
                        Text("Link tasarımın kendisini taşır; sonradan değiştirirsen yeni link gönder.")
                    }
                } else if hazirlaniyor {
                    HStack { ProgressView(); Text("Link hazırlanıyor…").foregroundStyle(.secondary) }
                } else {
                    Text("Link hazırlanamadı.").foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Müşteriye link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Kapat") { kapat() } } }
            .task(id: "\(fiyatli)\(gorselli)") {
                link = nil
                hazirlaniyor = true
                kopyalandi = false
                let k = kayit, kl = gorselli ? klasor : nil, f = fiyatli
                link = await Task.detached { MusteriLinki.link(k, fiyatli: f, klasor: kl) }.value
                hazirlaniyor = false
            }
        }
    }
}
