import AlanCekirdek
import SwiftUI
import UIKit

extension OlcumKaydi {
    /// Kaydı kuşbakışı plana çevirir.
    var plan: Plan {
        func n(_ k: KayitliNokta) -> Nokta { Nokta(k.x, k.y, k.z) }
        return Plan(sinir: zip(noktalar, sinir).map { ($0.ad, $1) },
                    kotNoktalari: (kotNoktalari ?? []).map { ($0.ad, n($0)) },
                    sifir: sifir.map(n),
                    kapali: kapali,
                    otoKotlar: (otoKotlar ?? []).map { Nokta($0[0], $0[1], $0[2]) },
                    olcek: olcekKatsayisi ?? 1)
    }

    /// Dosya adı için güvenli ad.
    var dosyaAdi: String {
        let izinli = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " _-"))
        let temiz = String(ad.unicodeScalars.filter { izinli.contains($0) }).trimmingCharacters(in: .whitespaces)
        return temiz.isEmpty ? "olcum" : temiz
    }
}

/// Kayıtlı ölçümün çıktıları: kotlu plan (PDF, DXF) ve hafriyat/dolgu hesabı.
struct OlcumDetay: View {
    let klasor: URL
    @State private var kayit: OlcumKaydi?
    @State private var hedefMetin = ""
    @State private var paylasilan: PaylasimDosyasi?
    @State private var hata: String?
    @State private var usdzHazirlaniyor = false

    var body: some View {
        List {
            if let k = kayit {
                let p = k.plan
                Section {
                    PlanCizimi(plan: p)
                        .frame(height: 300)
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                }
                Section("Ölçüler") {
                    satir("Köşe", "\(p.sinir.count)")
                    satir("Çevre (plan)", Bicim.metre(p.cevre))
                    if p.kapali { satir("Alan (plan)", Bicim.metrekare(p.alan)) }
                    satir("Kot noktası", "\(p.kotNoktalari.count) elle · \(p.otoKotlar.count) otomatik")
                    if let o = k.olcekKatsayisi, o != 1 {
                        satir("Şeritle ölçek düzeltmesi", String(format: "×%.4f", o))
                    }
                    let kotlar = (p.sinir + p.kotNoktalari).map(\.kot)
                    if let a = kotlar.min(), let b = kotlar.max() {
                        satir("Kot aralığı", "\(Zemin.kotMetni(a)) … \(Zemin.kotMetni(b))")
                    }
                    if k.sifir == nil { Text("Sıfır noktası işaretlenmemiş: P1 ±0.00 sayıldı.").font(.footnote).foregroundStyle(.secondary) }
                }
                if let kn = k.kotNoktalari, !kn.isEmpty {
                    Section {
                        ForEach(kn, id: \.ad) { n in satir(n.ad, n.kot.map { Zemin.kotMetni($0) } ?? "—") }
                            .onDelete { kotSil($0) }
                    } header: {
                        Text("Elle kot noktaları")
                    } footer: {
                        Text("Yanlış işaretlenen noktayı (saksı, masa, taş üstüne denk gelen) sola kaydırıp sil. Plan, hafriyat ve sahadaki konsept zemini buna göre yeniden hesaplanır.")
                    }
                }
                if let kenarlar = k.kenarlar, kenarlar.contains(where: { $0.seritM != nil }) {
                    Section("Şeritle doğrulama") {
                        ForEach(kenarlar.filter { $0.seritM != nil }, id: \.ad) { e in
                            satir(e.ad, "\(Bicim.metre(e.yatayM)) / şerit \(Bicim.metre(e.seritM!)) · \(durumYazisi(e.durum))")
                        }
                    }
                }
                if k.kapali {
                    Section {
                        NavigationLink { BolgeEditoru(klasor: klasor) } label: {
                            Label("Tasarla: karo, çim, çakıl, yatak…", systemImage: "square.on.square.dashed").font(.headline).foregroundStyle(.green)
                        }
                        if !(k.bolgeler ?? []).isEmpty {
                            Text("\(k.bolgeler!.count) bölge tasarlandı").font(.footnote).foregroundStyle(.secondary)
                        }
                        NavigationLink { SahaGosterimi(klasor: klasor) } label: {
                            Label("Sahada göster (AR)", systemImage: "arkit").font(.headline).foregroundStyle(.green)
                        }
                    } header: {
                        Text("Tasarım")
                    } footer: {
                        Text("Planın üstünde bölgeleri çiz, malzemesini seç (karo ebatı, renk, bordür, yükseltme). Sahada göster'de gerçek ölçüsünde döşenmiş görürsün; metraj ve teklif bölgelerden kesin çıkar.")
                    }
                }
                Section {
                    let fotolar = k.fotograflar ?? []
                    if fotolar.isEmpty {
                        Text("Bu ölçümde fotoğraf yok. \"Fotoğraf ekle\" ile sahada sonradan çekebilirsin.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(fotolar) { f in
                        NavigationLink { KonseptEkrani(klasor: klasor, fotoAdi: f.ad) } label: {
                            HStack {
                                FotoKucuk(url: klasor.appendingPathComponent(f.dosya))
                                VStack(alignment: .leading) {
                                    Text(f.ad).font(.headline)
                                    Text(k.konseptler?.contains { $0.foto == f.ad } == true ? "Konsept yüklendi" : "Konsept bekleniyor")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .onDelete { idx in fotoSil(idx.map { fotolar[$0] }) }
                    if k.kapali {
                        NavigationLink { FotoEkleEkrani(klasor: klasor) } label: {
                            Label("Fotoğraf ekle (sahada)", systemImage: "camera.badge.ellipsis")
                        }
                    }
                } header: {
                    Text("Konsept")
                } footer: {
                    Text("Fotoğrafı ChatGPT'ye gönder, ürettiğin konsepti geri yükle. \"Sahada göster\" ile konsept ve objeler gerçek yerlerine oturur; ölçümü yaptığın yerden başla.")
                }
                Section {
                    Stepper(value: Binding(get: { (kayit?.kosePayi ?? 0) * 100 }, set: { kosePayiAyarla($0 / 100) }), in: 0...50, step: 1) {
                        HStack { Text("Köşe payı"); Spacer(); Text("\(Int(((kayit?.kosePayi ?? 0) * 100).rounded())) cm").monospacedDigit().foregroundStyle(.secondary) }
                    }
                } footer: {
                    Text("Köşeye ulaşamayıp noktaları içeriden koyduysan, noktanın iki duvara olan dik uzaklığını yaz (geri durduğun mesafe değil). Her kenar bu payın iki katı kadar uzar.")
                }
                if k.projeTuru == .bahce { hafriyatBolumu(p) }
                Section {
                    Button { pdfPaylas(k) } label: { Label("Kotlu plan (PDF)", systemImage: "doc.richtext") }
                    Button { dxfPaylas(k) } label: { Label("Kotlu plan (DXF, AutoCAD)", systemImage: "square.and.pencil") }
                    if k.kapali, !(k.konseptler ?? []).isEmpty || !(k.objeler ?? []).isEmpty || !(k.bolgeler ?? []).isEmpty {
                        Menu {
                            Button("Gönder") { usdzPaylas(k, cevir: false) }
                            Button("Zemin dokusu ters göründüyse: çevrilmiş gönder") { usdzPaylas(k, cevir: true) }
                        } label: {
                            Label(usdzHazirlaniyor ? "Hazırlanıyor…" : "Müşteriye 3B tasarım (uygulamasız, USDZ)", systemImage: "cube.transparent")
                        }
                        .disabled(usdzHazirlaniyor)
                    }
                } header: {
                    Text("Dışa aktar")
                } footer: {
                    Text("3B tasarım tek dosyadır: WhatsApp ya da AirDrop ile gönder. Müşteri iPhone'unda dosyaya dokununca uygulama gerekmeden açılır; \"AR\" sekmesiyle tasarımı önündeki zemine gerçek ölçüsünde koyar. Bahçenin kendisine otomatik oturmaz (bu yalnız bizim uygulamada olur); Android'de açılmaz.")
                }
            } else {
                Text("Ölçüm okunamadı.").foregroundStyle(.secondary)
            }
        }
        .navigationTitle(kayit?.ad ?? String(localized: "Ölçüm"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { kayit = try? Depo.oku(klasor) }
        .sheet(item: $paylasilan) { PaylasimSayfasi(dosya: $0.url) }
        .alert("Hata", isPresented: Binding(get: { hata != nil }, set: { if !$0 { hata = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(hata ?? "") }
    }

    private var hedefKot: Double? { Double(hedefMetin.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "−", with: "-")) }

    @ViewBuilder private func hafriyatBolumu(_ p: Plan) -> some View {
        Section {
            HStack {
                Text("Hedef kot")
                Spacer()
                TextField("ör. -0.10", text: $hedefMetin)
                    .keyboardType(.numbersAndPunctuation)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 120)
            }
            if !p.kapali {
                Text("Hafriyat için şeklin kapalı olması gerekir.").foregroundStyle(.secondary)
            } else if let h = hedefKot, let s = Hafriyat.hesapla(p, hedefKot: h) {
                satir("Kazı", String(format: "%.2f m³", s.kaziM3))
                satir("Dolgu", String(format: "%.2f m³", s.dolguM3))
                satir("Net", String(format: "%+.2f m³", s.dolguM3 - s.kaziM3) + (s.dolguM3 >= s.kaziM3 ? " (toprak getirilecek)" : " (toprak atılacak)"))
            }
        } header: {
            Text("Hafriyat / dolgu")
        } footer: {
            Text("Zemin, ölçülen köşe ve kot noktalarından tahmin edilir (25 cm ızgara). Ne kadar çok kot noktası, o kadar doğru sonuç: çukur, tümsek ve eğim değişimlerini işaretle.")
        }
    }

    private func kosePayiAyarla(_ m: Double) {
        guard var k = kayit else { return }
        k.kosePayi = m == 0 ? nil : m
        k.konseptler = k.konseptler?.map { var c = $0; c.kumeRenkleri = nil; c.kumeAdlari = nil; return c } // metraj yeniden
        try? Depo.kaydet(k, klasor: klasor)
        kayit = k
    }

    /// Hatalı fotoğrafı ve ona ait konsepti siler (ölçüme dokunmaz).
    private func fotoSil(_ silinen: [OlcumKaydi.KayitliFoto]) {
        guard var k = kayit else { return }
        let adlar = Set(silinen.map(\.ad))
        for f in silinen { try? FileManager.default.removeItem(at: klasor.appendingPathComponent(f.dosya)) }
        for c in (k.konseptler ?? []) where adlar.contains(c.foto) {
            try? FileManager.default.removeItem(at: klasor.appendingPathComponent(c.dosya))
            if let h = c.hamDosya { try? FileManager.default.removeItem(at: klasor.appendingPathComponent(h)) }
        }
        k.fotograflar = (k.fotograflar ?? []).filter { !adlar.contains($0.ad) }
        k.konseptler = (k.konseptler ?? []).filter { !adlar.contains($0.foto) }
        try? Depo.kaydet(k, klasor: klasor)
        kayit = k
    }

    private func satir(_ a: String, _ b: String) -> some View {
        HStack { Text(a); Spacer(); Text(b).monospacedDigit().foregroundStyle(.secondary) }
    }

    private func durumYazisi(_ d: String?) -> String {
        switch d {
        case "dogrulandi": return "doğrulandı"
        case "sinirda": return "sınırda"
        case "asildi": return "tekrar ölç"
        default: return "—"
        }
    }

    @MainActor private func pdfPaylas(_ k: OlcumKaydi) {
        do {
            paylasilan = PaylasimDosyasi(url: try Depo.geciciDosya("\(k.dosyaAdi) plan.pdf", PlanPDF.olustur(k, hedefKot: hedefKot)))
        } catch { hata = error.localizedDescription }
    }

    private func kotSil(_ i: IndexSet) {
        guard var k = kayit else { return }
        k.kotNoktalari?.remove(atOffsets: i)
        do { try Depo.kaydet(k, klasor: klasor); kayit = k } catch { hata = error.localizedDescription }
    }

    /// Konsept dokulu zemin + objeler → tek .usdz (iPhone Quick Look ile uygulamasız açılır).
    private func usdzPaylas(_ k: OlcumKaydi, cevir: Bool) {
        usdzHazirlaniyor = true
        let klasor = klasor
        Task.detached {
            var zeminler: [USDZDisa.Zemin] = BolgeKatmani.usdzZeminleri(k)   // tasarım bölgeleri
            if (k.bolgeler ?? []).isEmpty, let ag = ZeminKatmani.ag(k) {
                for kons in k.konseptler ?? [] {
                    guard let foto = k.fotograflar?.first(where: { $0.ad == kons.foto }),
                          let ham = UIImage(contentsOfFile: klasor.appendingPathComponent(kons.etkinDosya).path)?.cgImage else { continue }
                    let img = KonseptTemizleme.temiz(ham, kamera: foto.kamera, objeler: k.objeler ?? [])
                    let u = ZeminKatmani.ucgenler(ag: ag, kamera: foto.kamera)
                    if !u.dizin.isEmpty { zeminler.append(.init(konum: u.konum, uv: u.uv, dizin: u.dizin, doku: img)) }
                }
            }
            let objeler: [USDZDisa.Obje] = (k.objeler ?? []).compactMap { o in
                Bundle.main.url(forResource: Kutuphane.eskiAdlar[o.tur] ?? o.tur, withExtension: "usdz").map {
                    USDZDisa.Obje(dosya: $0, konum: SIMD3<Float>(Float(o.x), Float(o.y), Float(o.z)), aciDerece: Float(o.aci), boy: Float(o.boy))
                }
            }
            let hedef = FileManager.default.temporaryDirectory.appendingPathComponent("\(k.dosyaAdi) 3B tasarim.usdz")
            var sonuc: URL?, hataMetni: String?
            do { try USDZDisa.yaz(zeminler: zeminler, objeler: objeler, hedef: hedef, vCevir: cevir); sonuc = hedef }
            catch { hataMetni = String(localized: "3B tasarım dosyası oluşturulamadı.") + " (\(error))" }
            await MainActor.run {
                usdzHazirlaniyor = false
                if let sonuc { paylasilan = PaylasimDosyasi(url: sonuc) } else { hata = hataMetni }
            }
        }
    }

    private func dxfPaylas(_ k: OlcumKaydi) {
        do {
            let metin = DXF.yaz(k.plan, baslik: k.ad)
            paylasilan = PaylasimDosyasi(url: try Depo.geciciDosya("\(k.dosyaAdi) plan.dxf", Data(metin.utf8)))
        } catch { hata = error.localizedDescription }
    }
}

struct FotoKucuk: View {
    let url: URL
    var body: some View {
        Group {
            if let g = UIImage(contentsOfFile: url.path) { Image(uiImage: g).resizable().scaledToFill() } else { Color.gray.opacity(0.2) }
        }
        .frame(width: 54, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

/// Ekrandaki kuşbakışı plan önizlemesi.
struct PlanCizimi: View {
    let plan: Plan
    var body: some View {
        Canvas { ctx, boyut in
            PlanCizer.ciz(plan, ctx: &ctx, alan: CGRect(origin: .zero, size: boyut), koyu: false)
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// Planı bir dikdörtgene ölçekleyip çizer (ekran ve PDF aynı çizimi kullanır).
enum PlanCizer {
    static func donusum(_ plan: Plan, alan: CGRect) -> (Double, Double) -> CGPoint {
        let (u0, v0, u1, v1) = plan.kutu
        let pay: CGFloat = 60
        let w = max(u1 - u0, 0.5), h = max(v1 - v0, 0.5)
        let olcek = min((alan.width - 2 * pay) / w, (alan.height - 2 * pay) / h)
        let ox = alan.minX + (alan.width - CGFloat(w) * olcek) / 2
        let oy = alan.minY + (alan.height - CGFloat(h) * olcek) / 2
        // v yukarı → ekranda yukarı (y aşağı büyüdüğü için ters çevir)
        return { u, v in CGPoint(x: ox + CGFloat(u - u0) * olcek, y: oy + CGFloat(v1 - v) * olcek) }
    }

    static func ciz(_ plan: Plan, ctx: inout GraphicsContext, alan: CGRect, koyu: Bool) {
        let t = donusum(plan, alan: alan)
        let yesil = Color(red: 0.1, green: 0.55, blue: 0.3)
        if plan.sinir.count >= 2 {
            var yol = Path()
            yol.move(to: t(plan.sinir[0].u, plan.sinir[0].v))
            for p in plan.sinir.dropFirst() { yol.addLine(to: t(p.u, p.v)) }
            if plan.kapali { yol.closeSubpath(); ctx.fill(yol, with: .color(yesil.opacity(0.08))) }
            ctx.stroke(yol, with: .color(yesil), lineWidth: 2)
        }
        // Etiketler çizgiye binmesin: şeklin ağırlık merkezinden dışa doğru itilir.
        let n = Double(max(plan.sinir.count, 1))
        let orta = t(plan.sinir.map(\.u).reduce(0, +) / n, plan.sinir.map(\.v).reduce(0, +) / n)
        func disari(_ p: CGPoint, _ mesafe: CGFloat) -> CGPoint {
            let dx = p.x - orta.x, dy = p.y - orta.y, l = max(hypot(dx, dy), 0.001)
            return CGPoint(x: p.x + dx / l * mesafe, y: p.y + dy / l * mesafe)
        }
        for (a, b, l) in plan.kenarlar {
            let pa = t(a.u, a.v), pb = t(b.u, b.v)
            let m = CGPoint(x: (pa.x + pb.x) / 2, y: (pa.y + pb.y) / 2)
            // kenara dik, dışa bakan yön
            var nx = -(pb.y - pa.y), ny = pb.x - pa.x
            let nl = max(hypot(nx, ny), 0.001); nx /= nl; ny /= nl
            if (m.x - orta.x) * nx + (m.y - orta.y) * ny < 0 { nx = -nx; ny = -ny }
            ctx.draw(Text(Bicim.metre(l)).font(.system(size: 11, weight: .semibold)).foregroundColor(.black),
                     at: CGPoint(x: m.x + nx * 16, y: m.y + ny * 12))
        }
        for p in plan.sinir {
            let c = t(p.u, p.v)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)), with: .color(yesil))
            ctx.draw(Text("\(p.ad) \(Zemin.kotMetni(p.kot))").font(.system(size: 9)).foregroundColor(.gray), at: disari(c, 22))
        }
        for p in plan.kotNoktalari {
            let c = t(p.u, p.v)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)), with: .color(.blue))
            ctx.draw(Text(Zemin.kotMetni(p.kot)).font(.system(size: 10, weight: .medium)).foregroundColor(.blue), at: CGPoint(x: c.x, y: c.y - 10))
        }
        if let z = plan.sifir {
            let c = t(z.u, z.v)
            var ucgen = Path()
            ucgen.move(to: CGPoint(x: c.x, y: c.y - 6)); ucgen.addLine(to: CGPoint(x: c.x + 6, y: c.y + 5)); ucgen.addLine(to: CGPoint(x: c.x - 6, y: c.y + 5)); ucgen.closeSubpath()
            ctx.fill(ucgen, with: .color(.orange))
            ctx.draw(Text("±0.00").font(.system(size: 10, weight: .bold)).foregroundColor(.orange), at: CGPoint(x: c.x + 22, y: c.y - 10))
        }
    }
}

/// A4 yatay PDF: başlık, kotlu plan, ölçü tablosu, doğrulama ve (varsa) hafriyat.
enum PlanPDF {
    @MainActor static func olustur(_ k: OlcumKaydi, hedefKot: Double?) -> Data {
        let sayfa = CGRect(x: 0, y: 0, width: 842, height: 595)
        let p = k.plan
        return UIGraphicsPDFRenderer(bounds: sayfa).pdfData { r in
            r.beginPage()
            let cg = r.cgContext
            let baslik: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 18)]
            let normal: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 10)]
            let kalin: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 10)]
            let f = DateFormatter()
            f.dateStyle = .long
            f.timeStyle = .short
            (k.ad as NSString).draw(at: CGPoint(x: 30, y: 24), withAttributes: baslik)
            ("Kotlu plan · \(f.string(from: k.tarih))" as NSString).draw(at: CGPoint(x: 30, y: 48), withAttributes: normal)

            // Plan çizimi (sol)
            let planAlani = CGRect(x: 30, y: 70, width: 560, height: 495)
            cg.setStrokeColor(UIColor.lightGray.cgColor)
            cg.stroke(planAlani)
            let cizici = ImageRenderer(content: PlanCizimi(plan: p).frame(width: planAlani.width, height: planAlani.height))
            cizici.scale = 3
            let gorsel = cizici.uiImage ?? UIImage()
            gorsel.draw(in: planAlani)

            // Bilgi sütunu (sağ)
            var y: CGFloat = 76
            func yaz(_ m: String, _ a: [NSAttributedString.Key: Any] = normal) {
                (m as NSString).draw(in: CGRect(x: 606, y: y, width: 210, height: 40), withAttributes: a)
                y += 15
            }
            yaz("ÖLÇÜLER", kalin)
            yaz("Köşe: \(p.sinir.count)")
            yaz("Çevre (plan): \(Bicim.metre(p.cevre))")
            if p.kapali { yaz("Alan (plan): \(Bicim.metrekare(p.alan))") }
            yaz("Sıfır noktası: " + (k.sifir == nil ? "P1 (±0.00)" : "işaretli (±0.00)"))
            y += 8
            yaz("KENARLAR", kalin)
            for (a, b, l) in p.kenarlar {
                var m = "\(a.ad)–\(b.ad): \(Bicim.metre(l))"
                if let e = k.kenarlar?.first(where: { $0.ad == "\(a.ad)–\(b.ad)" }), let s = e.seritM {
                    m += String(format: "  (şerit %.2f, %+.1f cm)", s, (e.yatayM - s) * 100)
                }
                yaz(m)
            }
            y += 8
            yaz("KOTLAR", kalin)
            for n in p.sinir + p.kotNoktalari { yaz("\(n.ad): \(Zemin.kotMetni(n.kot))") }
            if let h = hedefKot, let s = Hafriyat.hesapla(p, hedefKot: h) {
                y += 8
                yaz("HAFRİYAT / DOLGU (hedef \(Zemin.kotMetni(h)))", kalin)
                yaz(String(format: "Kazı: %.2f m³", s.kaziM3))
                yaz(String(format: "Dolgu: %.2f m³", s.dolguM3))
            }
            ("Alan Ölçüm · ARKit ölçümü; kotlar sıfır noktasına göredir (m)." as NSString)
                .draw(at: CGPoint(x: 30, y: 572), withAttributes: [.font: UIFont.systemFont(ofSize: 8), .foregroundColor: UIColor.gray])
        }
    }
}
