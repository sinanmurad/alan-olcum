import AlanCekirdek
import SwiftUI

struct OlcumEkrani: View {
    var proje: ProjeTuru = .bahce
    @StateObject private var m = OlcumModeli()
    @Environment(\.dismiss) private var kapatEkran
    @State private var adSoruluyor = false
    @State private var ad = ""
    @State private var hata: String?
    @State private var dogrulamaAcik = false
    @State private var haritaHatasi = false

    var body: some View {
        ZStack {
            ARKap(arView: m.arView).ignoresSafeArea()

            ForEach(m.etiketler) { e in
                Text(e.metin)
                    .font(.system(.callout, design: .rounded).weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(e.kot ? Color.cyan.opacity(0.85) : Color.black.opacity(0.6), in: Capsule())
                    .foregroundStyle(e.kot ? .black : .white)
                    .position(e.konum)
                    .allowsHitTesting(false)
            }

            Nisangah(bulundu: m.nisanVar)

            if m.flas { Color.white.opacity(0.6).ignoresSafeArea().allowsHitTesting(false) }

            VStack(spacing: 8) {
                ustPanel
                Spacer()
                uyarilar
                altPanel
            }
            .padding()
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { m.proje = proje; m.baslat() }
        .onDisappear { m.durdur() }
        .sheet(isPresented: $dogrulamaAcik) { DogrulamaSayfasi(m: m) }
        .alert("Ölçümü kaydet", isPresented: $adSoruluyor) {
            TextField("Ad (ör. Ahmet Bey bahçe)", text: $ad)
            Button("Kaydet") { kaydetVeCik() }
            Button("Vazgeç", role: .cancel) {}
        }
        .alert("Saha haritası kaydedilemedi", isPresented: $haritaHatasi) {
            Button("Tekrar dene") { m.haritayiKaydet { if $0 { kapatEkran() } else { haritaHatasi = true } } }
            Button("Yine de çık", role: .destructive) { kapatEkran() }
        } message: {
            Text("Ölçüler kaydedildi, ama sahayı tanıma haritası alınamadı; konsepti sahada gösterme bu ölçümde çalışmaz. Telefonu alanın etrafında yavaşça gezdirip tekrar dene.")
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
                if let k = m.canliKot, m.asama != .sifir {
                    Text("Nişangâh kotu \(Zemin.kotMetni(k))").foregroundStyle(.cyan)
                }
                if !m.noktalar.isEmpty {
                    Text("\(m.noktalar.count) köşe · çevre \(Bicim.metre(m.yatayCevre))")
                }
                if let a = m.yatayAlan {
                    Text("Alan \(Bicim.metrekare(a))")
                }
                if let (az, en) = m.kotAraligi, en - az > 0.005 {
                    Text("Kot \(Zemin.kotMetni(az)) … \(Zemin.kotMetni(en))")
                }
                Text("Kayıt: \(m.kareSayisi) kare · zemin \(m.bulutSayisi) nokta").foregroundStyle(.secondary)
            }
            .font(.footnote.monospacedDigit())
            .padding(10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    @ViewBuilder private var uyarilar: some View {
        if let mesaj = m.takipMesaji ?? (m.nisanVar ? nil : String(localized: "Yüzey aranıyor: telefonu yavaşça gezdir")) {
            bant(mesaj, renk: .yellow)
        } else if m.yapisma != .yok && m.asama == .sinir {
            bant(m.yapisma == .kose ? String(localized: "Köşeye yapıştı") : String(localized: "Duvar dibine yapıştı"), renk: .green)
        } else if m.zeminAlcaliyor && m.asama == .sinir {
            bant(String(localized: "Zemin burada daha alçak: gerçek yüzey kullanıldı. Arazi eğimliyse zemin kilidini kapat."), renk: .yellow)
        } else if m.engelVar {
            bant(String(localized: "Nişangâhın önünde engel var (duvar/mobilya). Nokta zemine indirildi; köşeyi görebildiğin yerden işaretle."), renk: .orange)
        }
        Text(m.yonerge)
            .font(.footnote)
            .multilineTextAlignment(.center)
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
        if m.asama == .sinir && !m.noktalar.isEmpty && !m.kapali {
            Toggle(isOn: $m.zeminKilidi) {
                Text(m.zeminKilidi ? "Zemin kilidi açık (düz alan)" : "Zemin kilidi kapalı (eğimli arazi)").font(.footnote)
            }
            Toggle(isOn: $m.yapismaAcik) {
                Text("Duvar dibine / köşeye yapış").font(.footnote)
            }
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func bant(_ metin: String, renk: Color) -> some View {
        Text(metin)
            .font(.footnote.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(8)
            .background(renk.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
            .foregroundStyle(.black)
    }

    private var altPanel: some View {
        HStack(spacing: 10) {
            Button { m.geriAl() } label: { Image(systemName: "arrow.uturn.backward") }
                .buttonStyle(YuvarlakDugme())
                .disabled(m.asama == .sifir)
            if m.asama == .sifir {
                Button { m.sifiriAtla() } label: { Text("Atla") }
                    .buttonStyle(YuvarlakDugme())
            }
            if m.asama == .kot {
                Button { dogrulamaAcik = true } label: { Image(systemName: "ruler") }
                    .buttonStyle(YuvarlakDugme())
            }
            Button { m.anaEylem() } label: {
                Text(m.anaEylemMetni).font(.headline).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(m.kapanacak ? .orange : (m.asama == .sifir ? .yellow : (m.asama == .kot ? .cyan : .green)))
            .controlSize(.large)
            .disabled(!m.nisanVar)
            Button { adSoruluyor = true } label: { Image(systemName: "checkmark") }
                .buttonStyle(YuvarlakDugme())
                .disabled(m.noktalar.count < 2)
        }
        .overlay(alignment: .topTrailing) {
            // Konsept fotoğrafı: alanı ChatGPT'ye vereceğin açıdan çek.
            Button { m.fotoCek() } label: {
                Label("\(m.fotograflar.count)", systemImage: "camera.fill").font(.headline)
            }
            .buttonStyle(YuvarlakDugme())
            .disabled(m.takipMesaji != nil)
            .offset(y: -64)
        }
    }

    private func kaydetVeCik() {
        do {
            let f = DateFormatter()
            f.dateStyle = .medium
            f.timeStyle = .short
            try m.kaydet(ad: ad.isEmpty ? f.string(from: Date()) : ad)
            m.haritayiKaydet { oldu in
                if oldu { kapatEkran() } else { haritaHatasi = true }
            }
        } catch {
            hata = error.localizedDescription
        }
    }
}

/// Şerit metreyle doğrulama: her kenarın şerit ölçüsü girilir, sistem farkı ve durumu gösterir.
struct DogrulamaSayfasi: View {
    @ObservedObject var m: OlcumModeli
    @Environment(\.dismiss) private var kapat

    var body: some View {
        NavigationStack {
            List {
                if m.seritOlculeri.count >= OlcekDuzeltme.enAzKenar {
                    Section {
                        switch m.duzeltmeOnerisi {
                        case .kosePayi(let d):
                            Text(String(format: "Her kenar yaklaşık %.0f cm kısa: noktalar köşelerin içinden konmuş. Köşe payı %.0f cm önerilir.", d * 200, d * 100))
                            Button("Köşe payını uygula") { m.kosePayi = (d * 100).rounded() / 100; m.olcekKatsayisi = 1 }
                        case .olcek(let k):
                            Text(String(format: "Fark kenar boyuyla orantılı: telefonun ölçeği %+.2f%% kaymış. Düzeltme sonrası tüm kenarlar 3 cm içinde.", (k - 1) * 100))
                            Button("Ölçek düzeltmesini uygula") { m.olcekKatsayisi = k; m.kosePayi = 0 }
                        case .yok:
                            if m.olcekKatsayisi != 1 || m.kosePayi != 0 {
                                Text("Düzeltme uygulandı.").foregroundStyle(.secondary)
                            } else {
                                Text("Ölçüler şeritle uyumlu ya da fark tek bir kenarda: \"Tekrar ölç\" görünen kenarın köşelerini yeniden işaretle.")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if m.olcekKatsayisi != 1 {
                            Button("Ölçek düzeltmesini kaldır", role: .destructive) { m.olcekKatsayisi = 1 }
                        }
                    } header: { Text("Düzeltme önerisi") }
                }
                Section {
                    Stepper(value: Binding(get: { m.kosePayi * 100 }, set: { m.kosePayi = $0 / 100 }), in: 0...50, step: 1) {
                        HStack { Text("Köşe payı"); Spacer(); Text("\(Int((m.kosePayi * 100).rounded())) cm").monospacedDigit().foregroundStyle(.secondary) }
                    }
                } footer: {
                    Text("Köşeye ulaşamayıp noktaları içeriden koyduysan, noktanın iki duvara olan dik uzaklığını yaz (geri durduğun mesafe değil). Her kenar bu payın iki katı kadar uzar.")
                }
                Section {
                    ForEach(m.kenarlar) { k in
                        KenarSatiri(kenar: k, m: m)
                    }
                } footer: {
                    Text("Şeritle ölçtüğün kenarların değerini metre olarak yaz (ör. 4,70). ≤3 cm: doğrulandı · 3–5 cm: sınırda · >5 cm: hata payı aşıldı, kenarı tekrar ölç.")
                }
            }
            .navigationTitle("Şeritle doğrula")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Tamam") { kapat() } } }
        }
    }
}

private struct KenarSatiri: View {
    let kenar: OlcumModeli.Kenar
    @ObservedObject var m: OlcumModeli
    @State private var metin = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(kenar.ad).font(.headline)
                Spacer()
                Text("Uygulama \(Bicim.metre(kenar.yatay))").monospacedDigit()
            }
            HStack {
                TextField("Şerit (m)", text: $metin)
                    .keyboardType(.decimalPad)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 120)
                    .onChange(of: metin) { _, yeni in
                        let s = Double(yeni.replacingOccurrences(of: ",", with: "."))
                        m.seritOlculeri[kenar.id] = (s ?? 0) > 0 ? s : nil
                    }
                Spacer()
                if let d = m.dogrulama(kenar) { durum(d) }
            }
        }
        .onAppear { if let s = m.seritOlculeri[kenar.id] { metin = String(format: "%.2f", s) } }
    }

    @ViewBuilder private func durum(_ d: Dogrulama) -> some View {
        switch d {
        case .dogrulandi(let f): Label("Doğrulandı \(farkMetni(f))", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
        case .sinirda(let f): Label("Sınırda \(farkMetni(f))", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        case .asildi(let f): Label("Tekrar ölç \(farkMetni(f))", systemImage: "xmark.octagon.fill").foregroundStyle(.red)
        }
    }

    private func farkMetni(_ f: Double) -> String { String(format: "%+.1f cm", f * 100) }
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
