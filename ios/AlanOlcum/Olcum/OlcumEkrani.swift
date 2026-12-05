import AlanCekirdek
import SwiftUI

struct OlcumEkrani: View {
    @StateObject private var m = OlcumModeli()
    @Environment(\.dismiss) private var kapatEkran
    @State private var adSoruluyor = false
    @State private var ad = ""
    @State private var hata: String?

    var body: some View {
        ZStack {
            ARKap(arView: m.arView).ignoresSafeArea()

            ForEach(m.etiketler) { e in
                Text(e.metin)
                    .font(.system(.callout, design: .rounded).weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.black.opacity(0.6), in: Capsule())
                    .foregroundStyle(.white)
                    .position(e.konum)
                    .allowsHitTesting(false)
            }

            Nisangah(bulundu: m.nisanVar)

            VStack(spacing: 10) {
                ustPanel
                Spacer()
                if let mesaj = m.takipMesaji ?? (m.nisanVar ? nil : String(localized: "Yüzey aranıyor: telefonu yavaşça gezdir")) {
                    Text(mesaj)
                        .font(.footnote.weight(.semibold))
                        .padding(8)
                        .background(.yellow.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
                        .foregroundStyle(.black)
                }
                altPanel
            }
            .padding()
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { m.baslat() }
        .onDisappear { m.durdur() }
        .alert("Ölçümü kaydet", isPresented: $adSoruluyor) {
            TextField("Ad (ör. Ahmet Bey bahçe)", text: $ad)
            Button("Kaydet") { kaydetVeCik() }
            Button("Vazgeç", role: .cancel) {}
        }
        .alert("Hata", isPresented: Binding(get: { hata != nil }, set: { if !$0 { hata = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(hata ?? "")
        }
    }

    private var ustPanel: some View {
        HStack(alignment: .top) {
            Button {
                kapatEkran()
            } label: {
                Image(systemName: "xmark").font(.headline).padding(10).background(.ultraThinMaterial, in: Circle())
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let c = m.canliMesafe {
                    Text(Bicim.metre(c)).font(.title2.weight(.bold).monospacedDigit())
                }
                Text("\(m.noktalar.count) nokta · çevre \(Bicim.metre(m.cevre))")
                if let a = m.yatayAlan, let y = m.alan {
                    Text("Alan \(Bicim.metrekare(a)) (yüzey \(Bicim.metrekare(y)))")
                }
                if m.noktalar.count >= 2 {
                    Text("Kot farkı \(Bicim.metre(m.kotFarki))")
                }
                Text("Kayıt: \(m.kareSayisi) kare").foregroundStyle(.secondary)
            }
            .font(.footnote.monospacedDigit())
            .padding(10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var altPanel: some View {
        HStack(spacing: 10) {
            Button { m.geriAl() } label: { Image(systemName: "arrow.uturn.backward") }
                .buttonStyle(YuvarlakDugme())
                .disabled(m.noktalar.isEmpty)
            Button { m.kapat() } label: { Text("Kapat") }
                .buttonStyle(YuvarlakDugme())
                .disabled(m.noktalar.count < 3 || m.kapali)
            Button { m.noktaEkle() } label: {
                Label("Nokta ekle", systemImage: "plus").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!m.nisanVar || m.kapali)
            Button { adSoruluyor = true } label: { Image(systemName: "checkmark") }
                .buttonStyle(YuvarlakDugme())
                .disabled(m.noktalar.count < 2)
        }
    }

    private func kaydetVeCik() {
        do {
            let f = DateFormatter()
            f.dateStyle = .medium
            f.timeStyle = .short
            try m.kaydet(ad: ad.isEmpty ? f.string(from: Date()) : ad)
            kapatEkran()
        } catch {
            hata = error.localizedDescription
        }
    }
}

struct YuvarlakDugme: ButtonStyle {
    @Environment(\.isEnabled) private var etkin
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(minWidth: 48, minHeight: 48)
            .padding(.horizontal, 4)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            .opacity(etkin ? (configuration.isPressed ? 0.6 : 1) : 0.4)
    }
}
