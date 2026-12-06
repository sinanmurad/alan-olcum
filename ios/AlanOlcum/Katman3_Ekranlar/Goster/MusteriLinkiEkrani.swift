import SwiftUI

/// Müşteriye tek link: telefonunun tarayıcısında 3B bahçede gezer (kuşbakışı, içinde yürü, bölgeye git, küçük harita),
/// istenirse teklifi de görür. Uygulama gerekmez; veri linkin içinde, hiçbir sunucuya yüklenmez.
struct MusteriLinkiEkrani: View {
    let kayit: OlcumKaydi
    @Environment(\.dismiss) private var kapat
    @Environment(\.openURL) private var ac
    @State private var fiyatli = true
    @State private var kopyalandi = false

    private var link: URL? { MusteriLinki.link(kayit, fiyatli: fiyatli) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Teklif tutarını da göster", isOn: $fiyatli)
                } footer: {
                    Text("Fiyatlar 4 · Sunum → Teklif ekranında girdiğin birim fiyatlardan gelir.")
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
                } else {
                    Text("Link hazırlanamadı.").foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Müşteriye link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Kapat") { kapat() } } }
        }
    }
}
