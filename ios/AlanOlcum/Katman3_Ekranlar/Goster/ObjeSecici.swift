import AlanCekirdek
import SwiftUI

/// Kütüphaneden obje ve boy seçimi (projeye uygun olanlar; istenirse hepsi).
struct ObjeSecici: View {
    var proje: ProjeTuru = .bahce
    var baslangicBoy: Double? = nil
    var hepsiBaslangic = false
    let sec: (String, Double) -> Void
    @Environment(\.dismiss) private var kapat
    @State private var hepsi = false
    @State private var secili: KutuphaneOgesi?
    @State private var boy: Double = 1

    private var liste: [KutuphaneOgesi] { hepsi ? Kutuphane.ogeler : Kutuphane.ogeler(proje) }

    var body: some View {
        NavigationStack {
            Form {
                Toggle("Tüm kütüphaneyi göster", isOn: $hepsi)
                ForEach(Array(Dictionary(grouping: liste, by: \.grup).keys).sorted(), id: \.self) { g in
                    Section(g) {
                        ForEach(liste.filter { $0.grup == g }) { o in
                            Button {
                                secili = o
                                boy = min(max(baslangicBoy ?? o.varsayilanBoy, o.enAz), o.enCok)
                            } label: {
                                HStack {
                                    Text(o.ad).foregroundStyle(.primary)
                                    if o.gercekci { Image(systemName: "camera.macro").foregroundStyle(.green).font(.caption) }
                                    Spacer()
                                    if secili?.id == o.id { Image(systemName: "checkmark").foregroundStyle(.green) }
                                }
                            }
                        }
                    }
                }
                if let s = secili {
                    Section("Boy: \(String(format: "%.2f", boy)) m") {
                        Slider(value: $boy, in: s.enAz...s.enCok, step: 0.05)
                    }
                }
            }
            .onAppear { if hepsiBaslangic { hepsi = true } }
            .navigationTitle("Obje seç")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { kapat() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ekle") { if let s = secili { sec(s.id, boy); kapat() } }.disabled(secili == nil)
                }
            }
        }
    }
}
