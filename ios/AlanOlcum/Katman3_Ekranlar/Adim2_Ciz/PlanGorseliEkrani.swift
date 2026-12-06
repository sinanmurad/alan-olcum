import AlanCekirdek
import PhotosUI
import SwiftUI
import UIKit

/// Kuşbakışı tasarım görselini (GPT vb.) ölçülen plana oturtma:
/// 1) görseli seç, 2) görselde P1, P2, … köşelerine sırayla dokun (sürükleyerek düzeltilir), 3) Kaydet.
/// Sonra Çiz ekranında görsel gerçek ölçüsünde altlık olur; üstünden yol/alan çizilir ya da yapay zekâ bölgeleri çıkarır.
struct PlanGorseliEkrani: View {
    let klasor: URL
    let kayit: OlcumKaydi
    let bitti: () -> Void

    @State private var secilen: PhotosPickerItem?
    @State private var gorsel: CGImage?
    @State private var koseler: [Bolge.N2] = []     // görselde (0…1)
    @State private var surukle: Int?
    @State private var hata: String?

    private var sinirPlan: [Bolge.N2] {
        let e = Bolge.Eksen(sinir: kayit.sinir)
        return kayit.sinir.map { e.plana($0.x, $0.z) }
    }
    private var tamam: Bool { koseler.count == sinirPlan.count }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text(ipucu)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(10)
                    .background(Color.green.opacity(0.15))
                if let g = gorsel {
                    GeometryReader { geo in
                        let r = cerceve(geo.size, g)
                        ZStack(alignment: .topLeading) {
                            Color.black
                            Image(decorative: g, scale: 1).resizable()
                                .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                            Canvas { ctx, _ in ciz(ctx, r) }
                                .contentShape(Rectangle())
                                .gesture(DragGesture(minimumDistance: 0)
                                    .onChanged { d in degisti(d, r) }
                                    .onEnded { d in dokunmaBitti(d, r) })
                        }
                    }
                    .frame(maxHeight: .infinity)
                    altPanel
                } else {
                    secimPaneli.frame(maxHeight: .infinity)
                }
            }
            .navigationTitle("Tasarım görseli")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { bitti() } }
                ToolbarItem(placement: .confirmationAction) { Button("Kaydet") { kaydet() }.bold().disabled(!tamam) }
            }
            .onChange(of: secilen) { _, yeni in
                guard let yeni else { return }
                Task {
                    if let d = try? await yeni.loadTransferable(type: Data.self), let ui = UIImage(data: d) { yukle(ui) }
                }
            }
            .onAppear {
                // Önceden eşlenmiş görsel varsa onunla aç (köşeler düzeltilebilir)
                if let pg = kayit.planGorseli, let ui = UIImage(contentsOfFile: klasor.appendingPathComponent(pg.dosya).path) {
                    gorsel = PlanGorseliMotoru.dik(ui)
                    koseler = pg.koseler.filter { $0.count == 2 }.map { ($0[0], $0[1]) }
                }
            }
            .alert("Hata", isPresented: Binding(get: { hata != nil }, set: { if !$0 { hata = nil } })) {
                Button("Tamam", role: .cancel) {}
            } message: { Text(hata ?? "") }
        }
    }

    private var ipucu: String {
        if gorsel == nil { return String(localized: "GPT'de ürettiğin kuşbakışı tasarım görselini seç.") }
        if tamam { return String(localized: "Yeşil çizgi sınıra oturduysa Kaydet. Kayan köşeyi sürükleyerek düzelt.") }
        return String(localized: "Görselde") + " P\(koseler.count + 1) " + String(localized: "köşesine dokun (alttaki planda kırmızı).")
    }

    // MARK: - Görsel seçimi

    private var secimPaneli: some View {
        VStack(spacing: 16) {
            PhotosPicker(selection: $secilen, matching: .images) {
                Label("Fotoğraflardan seç", systemImage: "photo.on.rectangle").font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(.borderedProminent)
            let konseptler = kayit.konseptler ?? []
            if !konseptler.isEmpty {
                Text("ya da yüklediğin konseptlerden:").font(.subheadline).foregroundStyle(.secondary)
                ForEach(konseptler, id: \.foto) { k in
                    Button {
                        let dosya = k.hamDosya ?? k.dosya
                        if let ui = UIImage(contentsOfFile: klasor.appendingPathComponent(dosya).path) { yukle(ui) }
                    } label: {
                        Label("\(k.foto) konsepti", systemImage: "sparkles").frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.bordered)
                }
            }
            Text("Görsel tepeden (kuşbakışı) olmalı ve ölçtüğün alanın tamamını göstermeli. Sonra köşeleri sırayla işaretleyeceksin.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(24)
    }

    private func yukle(_ ui: UIImage) {
        gorsel = PlanGorseliMotoru.dik(ui)
        koseler = []
    }

    // MARK: - Köşe eşleme

    private var altPanel: some View {
        HStack(spacing: 14) {
            Canvas { ctx, boyut in miniPlan(ctx, boyut) }
                .frame(width: 120, height: 96)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 8) {
                Text("\(koseler.count) / \(sinirPlan.count) köşe").font(.headline).monospacedDigit()
                HStack {
                    Button("Son köşeyi sil") { if !koseler.isEmpty { koseler.removeLast() } }.disabled(koseler.isEmpty)
                    Spacer()
                    Button("Başka görsel") { gorsel = nil; koseler = []; secilen = nil }
                }
                .font(.subheadline)
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground))
    }

    private func cerceve(_ alan: CGSize, _ g: CGImage) -> CGRect {
        let w0 = CGFloat(g.width), h0 = CGFloat(g.height)
        let s = min(alan.width / w0, alan.height / h0)
        return CGRect(x: (alan.width - w0 * s) / 2, y: (alan.height - h0 * s) / 2, width: w0 * s, height: h0 * s)
    }

    private func uv(_ q: CGPoint, _ r: CGRect) -> Bolge.N2 {
        (min(max(Double((q.x - r.minX) / r.width), 0), 1), min(max(Double((q.y - r.minY) / r.height), 0), 1))
    }

    private func ekran(_ p: Bolge.N2, _ r: CGRect) -> CGPoint {
        CGPoint(x: r.minX + CGFloat(p.x) * r.width, y: r.minY + CGFloat(p.y) * r.height)
    }

    private func degisti(_ d: DragGesture.Value, _ r: CGRect) {
        if surukle == nil {
            surukle = koseler.indices.first { hypot(ekran(koseler[$0], r).x - d.startLocation.x, ekran(koseler[$0], r).y - d.startLocation.y) < 30 } ?? -1
        }
        if let i = surukle, i >= 0 { koseler[i] = uv(d.location, r) }
    }

    private func dokunmaBitti(_ d: DragGesture.Value, _ r: CGRect) {
        defer { surukle = nil }
        if let i = surukle, i >= 0 { return }
        if !tamam, hypot(d.location.x - d.startLocation.x, d.location.y - d.startLocation.y) < 12 { koseler.append(uv(d.location, r)) }
    }

    private func ciz(_ ctx: GraphicsContext, _ r: CGRect) {
        // Tüm köşeler konduysa: plandan hesaplanan sınır görselde yeşil (eşlemenin doğruluğu görünür)
        if tamam, let H = Homografi(sinirPlan, koseler) {
            var p = Path()
            let s = sinirPlan
            for i in 0...s.count {
                let a = s[i % s.count], b = s[(i + 1) % s.count]
                for k in 0..<10 {
                    let t = Double(k) / 10
                    guard let q = H.uygula((a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)) else { continue }
                    if i == 0 && k == 0 { p.move(to: ekran(q, r)) } else { p.addLine(to: ekran(q, r)) }
                }
            }
            ctx.stroke(p, with: .color(.green), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
        } else if koseler.count > 1 {
            var p = Path()
            p.move(to: ekran(koseler[0], r))
            for q in koseler.dropFirst() { p.addLine(to: ekran(q, r)) }
            ctx.stroke(p, with: .color(.yellow), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        }
        for (i, q) in koseler.enumerated() {
            let e = ekran(q, r)
            ctx.fill(Path(ellipseIn: CGRect(x: e.x - 11, y: e.y - 11, width: 22, height: 22)), with: .color(.red))
            ctx.stroke(Path(ellipseIn: CGRect(x: e.x - 11, y: e.y - 11, width: 22, height: 22)), with: .color(.white), lineWidth: 2)
            ctx.draw(Text("P\(i + 1)").font(.caption.weight(.heavy)).foregroundColor(.white), at: CGPoint(x: e.x, y: e.y - 22))
        }
    }

    /// Küçük plan: sıradaki köşe kırmızı ve büyük.
    private func miniPlan(_ ctx: GraphicsContext, _ boyut: CGSize) {
        let s = sinirPlan
        guard s.count >= 3, let x0 = s.map(\.x).min(), let x1 = s.map(\.x).max(), let y0 = s.map(\.y).min(), let y1 = s.map(\.y).max() else { return }
        let pay = 14.0
        let o = min((Double(boyut.width) - 2 * pay) / max(x1 - x0, 0.1), (Double(boyut.height) - 2 * pay) / max(y1 - y0, 0.1))
        func e(_ p: Bolge.N2) -> CGPoint { CGPoint(x: pay + (p.x - x0) * o, y: Double(boyut.height) - pay - (p.y - y0) * o) }
        var p = Path()
        p.move(to: e(s[0]))
        for q in s.dropFirst() { p.addLine(to: e(q)) }
        p.closeSubpath()
        ctx.stroke(p, with: .color(.green), lineWidth: 2)
        for (i, q) in s.enumerated() {
            let siradaki = i == koseler.count
            let r: CGFloat = siradaki ? 7 : 3.5
            ctx.fill(Path(ellipseIn: CGRect(x: e(q).x - r, y: e(q).y - r, width: 2 * r, height: 2 * r)),
                     with: .color(siradaki ? .red : (i < koseler.count ? .green : .secondary)))
            ctx.draw(Text("P\(i + 1)").font(.system(size: 9, weight: .bold)), at: CGPoint(x: e(q).x, y: e(q).y - 10))
        }
    }

    // MARK: - Kaydet

    private func kaydet() {
        guard tamam, let g = gorsel else { return }
        guard Homografi(sinirPlan, koseler) != nil else { hata = String(localized: "Köşeler eşlenemedi. Sırayı kontrol et (P1, P2, …)."); return }
        guard let veri = UIImage(cgImage: g).jpegData(compressionQuality: 0.88) else { return }
        do {
            try veri.write(to: klasor.appendingPathComponent(PlanGorseliMotoru.dosyaAdi), options: .atomic)
            var k = try Depo.oku(klasor)
            k.planGorseli = .init(dosya: PlanGorseliMotoru.dosyaAdi, koseler: koseler.map { [$0.x, $0.y] })
            try Depo.kaydet(k, klasor: klasor)
            bitti()
        } catch {
            hata = error.localizedDescription
        }
    }
}
