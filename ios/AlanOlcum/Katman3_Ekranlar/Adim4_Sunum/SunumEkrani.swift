import AlanCekirdek
import SwiftUI

/// ADIM 4 · Sunum: teklif, müşteriye link, 3B, sahada AR ve dışa aktarma (PDF, Netcad/AutoCAD DXF, SketchUp OBJ).
struct SunumEkrani: View {
    let klasor: URL
    @State private var kayit: OlcumKaydi?
    @State private var linkAcik = false
    @State private var ucBoyut = false
    @State private var paylasilan: PaylasimDosyasi?
    @State private var hazirlaniyor: String?
    @State private var hata: String?

    var body: some View {
        List {
            if let k = kayit {
                Section {
                    NavigationLink { TeklifHazirla(klasor: klasor, kayit: k) } label: {
                        Label("Teklif (metraj + altyapı, PDF)", systemImage: "turkishlirasign.circle").font(.headline)
                    }
                    Button { linkAcik = true } label: {
                        Label("Müşteriye link (WhatsApp)", systemImage: "link").font(.headline)
                    }
                    Button { ucBoyut = true } label: {
                        Label("3B görünüm (kuşbakışı, içinde yürü)", systemImage: "cube").font(.headline)
                    }
                    NavigationLink { SahaGosterimi(klasor: klasor) } label: {
                        Label("Sahada göster (AR)", systemImage: "arkit").font(.headline)
                    }
                } header: {
                    Text("Müşteriye sunum")
                } footer: {
                    Text("Link uygulamasız açılır: müşteri telefonunda 3B bahçede gezer, teklifi görür.")
                }
                Section {
                    Button { pdf(k) } label: { Label("Kotlu halihazır plan (PDF)", systemImage: "doc.richtext") }
                    Button { dxf(k) } label: { Label("Katmanlı çizim (DXF · Netcad, AutoCAD)", systemImage: "square.stack.3d.up") }
                    Button { obj(k) } label: { Label("3B model (OBJ · SketchUp, Blender)", systemImage: "cube.transparent") }
                } header: {
                    Text("Dışa aktar")
                } footer: {
                    Text("DXF katmanları: HALIHAZIR_SINIR, HALIHAZIR_KOT, HALIHAZIR_MEVCUT, PROJE_ZEMIN, PROJE_DONATI, ALTYAPI_DRENAJ, ALTYAPI_SULAMA, ALTYAPI_AYDINLATMA. Birim metre, başlangıç P1, u ekseni P1→P2. Netcad'de resmi koordinata oturtmak için iki bilinen noktayla (ör. P1, P2) dönüşüm yap.")
                }
                if let h = hazirlaniyor {
                    Section { HStack { ProgressView(); Text(h) } }
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle("4 · Sunum")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { kayit = try? Depo.oku(klasor) }
        .sheet(isPresented: $linkAcik) { if let k = kayit { MusteriLinkiEkrani(kayit: k, klasor: klasor) } }
        .sheet(isPresented: $ucBoyut) { if let k = kayit { TasarimUcBoyut(kayit: k, klasor: klasor) } }
        .sheet(item: $paylasilan) { d in PaylasimSayfasi(dosya: d.url) }
        .alert("Hata", isPresented: Binding(get: { hata != nil }, set: { if !$0 { hata = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(hata ?? "") }
    }

    private func pdf(_ k: OlcumKaydi) {
        do {
            let veri = PlanPDF.olustur(k, hedefKot: k.altyapi?.hedefKot)
            paylasilan = PaylasimDosyasi(url: try Depo.geciciDosya("\(k.dosyaAdi) halihazir.pdf", veri))
        } catch { hata = error.localizedDescription }
    }

    private func dxf(_ k: OlcumKaydi) {
        hazirlaniyor = String(localized: "Çizim hazırlanıyor…")
        Task {
            let metin = await Task.detached { ProjeHesap.dxf(k) }.value
            hazirlaniyor = nil
            do { paylasilan = PaylasimDosyasi(url: try Depo.geciciDosya("\(k.dosyaAdi).dxf", Data(metin.utf8))) }
            catch { hata = error.localizedDescription }
        }
    }

    private func obj(_ k: OlcumKaydi) {
        hazirlaniyor = String(localized: "3B model hazırlanıyor…")
        Task {
            let sonuc: Result<URL, Error> = await Task.detached { Result { try DisaAktarim.obj(k, ad: k.dosyaAdi, klasor: klasor) } }.value
            hazirlaniyor = nil
            switch sonuc {
            case .success(let u): paylasilan = PaylasimDosyasi(url: u)
            case .failure(let e): hata = e.localizedDescription
            }
        }
    }
}
