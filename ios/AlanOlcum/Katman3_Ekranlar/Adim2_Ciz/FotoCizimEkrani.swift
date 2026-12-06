import AlanCekirdek
import SwiftUI
import UIKit

/// Sahada çekilen fotoğrafın üstünde işaretleme: "burası yol", "burası çim".
/// Yeşil çizgi ölçülen sınırın fotoğraftaki yeridir (hizanın kontrolü). İşaretlenen yer plana bölge olarak düşer.
struct FotoCizimEkrani: View {
    let klasor: URL
    let kayit: OlcumKaydi
    let bitti: (Sonuc?) -> Void

    /// Fotoğraf koordinatında (0…1) işaret. Plan hücresi bu işaretin içine düşüyorsa bölgeye girer.
    struct Sonuc {
        let foto: String
        let firca: Bool
        let izler: [[Bolge.N2]]       // (u, v)
        let yaricap: Double           // fırça yarıçapı, v biriminde
        let enBoy: Double             // fotoğraf genişlik / yükseklik (u'yu v ölçeğine çevirir)

        func isaretli(_ u: Double, _ v: Double) -> Bool {
            if firca {
                let q: Bolge.N2 = (u * enBoy, v)
                return izler.contains { iz in Cizim.uzaklik(q, iz.map { ($0.x * enBoy, $0.y) }) <= yaricap }
            }
            return izler.contains { $0.count >= 3 && Bolge.icinde((u, v), $0) }
        }
    }

    @State private var fotoAdi = ""
    @State private var konseptGoster = false
    @State private var firca = false
    @State private var yaricap = 0.03
    @State private var izler: [[Bolge.N2]] = []
    @State private var iz: [Bolge.N2] = []
    @State private var gorsel: UIImage?
    @State private var sinirIzi: [Bolge.N2?] = []

    private var fotolar: [OlcumKaydi.KayitliFoto] { kayit.fotograflar ?? [] }
    private var foto: OlcumKaydi.KayitliFoto? { fotolar.first { $0.ad == fotoAdi } }
    private var konsept: OlcumKaydi.KayitliKonsept? { kayit.konseptler?.first { $0.foto == fotoAdi } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text(firca ? "Parmağınla yolun / alanın üstünü boya. Birden çok kez boyayabilirsin."
                           : "Parmağınla alanın çevresini çiz. Yeşil çizgi ölçtüğün sınır.")
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(10)
                    .background(Color.green.opacity(0.15))
                GeometryReader { geo in
                    let r = cerceve(geo.size)
                    ZStack(alignment: .topLeading) {
                        Color.black
                        if let g = gorsel {
                            Image(uiImage: g).resizable().frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                        } else {
                            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        Canvas { ctx, _ in ciz(ctx, r) }
                            .contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 0)
                                .onChanged { g in
                                    let p = uv(g.location, r)
                                    if let s = iz.last, abs(s.x - p.x) + abs(s.y - p.y) < 0.004 { return }
                                    iz.append(p)
                                }
                                .onEnded { _ in
                                    if iz.count >= (firca ? 1 : 3) { izler.append(iz) }
                                    iz = []
                                })
                    }
                }
                .frame(maxHeight: .infinity)
                kontroller
            }
            .navigationTitle("Fotoğrafta işaretle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { bitti(nil) } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Plana ekle") {
                        guard let g = gorsel else { return }
                        bitti(Sonuc(foto: fotoAdi, firca: firca, izler: izler, yaricap: yaricap,
                                    enBoy: Double(g.size.width / max(g.size.height, 1))))
                    }
                    .bold()
                    .disabled(izler.isEmpty)
                }
            }
            .onAppear { if fotoAdi.isEmpty { fotoAdi = fotolar.last?.ad ?? "" }; yukle() }
            .onChange(of: fotoAdi) { _, _ in izler = []; yukle() }
            .onChange(of: konseptGoster) { _, _ in yukle() }
        }
    }

    private var kontroller: some View {
        VStack(spacing: 8) {
            if fotolar.count > 1 {
                Picker("Fotoğraf", selection: $fotoAdi) {
                    ForEach(fotolar) { f in Text(f.ad).tag(f.ad) }
                }
                .pickerStyle(.segmented)
            }
            Picker("Araç", selection: $firca) {
                Text("Çevresini çiz").tag(false)
                Text("Boya (yol)").tag(true)
            }
            .pickerStyle(.segmented)
            .onChange(of: firca) { _, _ in izler = [] }
            if firca {
                HStack {
                    Text("Fırça").font(.subheadline)
                    Slider(value: $yaricap, in: 0.01...0.08)
                }
            }
            HStack {
                Text("Gerçek fotoğraf. GPT görseli için: ⋯ → Tasarım görseli.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Son işareti sil") { if !izler.isEmpty { izler.removeLast() } }.disabled(izler.isEmpty)
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground))
    }

    // MARK: - Görüntü

    private func yukle() {
        guard let f = foto else { gorsel = nil; return }
        let dosya = konseptGoster ? (konsept?.etkinDosya ?? f.dosya) : f.dosya
        gorsel = UIImage(contentsOfFile: klasor.appendingPathComponent(dosya).path)
        // Ölçülen sınırın fotoğraftaki izi (kenarlar 20 parçaya bölünür; kamera arkası nil)
        let zemin = BolgeKatmani.zemin(kayit)
        let s = kayit.sinir
        var l: [Bolge.N2?] = []
        for i in 0..<s.count {
            let a = s[i], b = s[(i + 1) % s.count]
            for k in 0..<20 {
                let t = Double(k) / 20
                let x = a.x + (b.x - a.x) * t, z = a.z + (b.z - a.z) * t
                l.append(f.kamera.portreUV(Nokta(x, zemin.deger(x, z), z)).map { p -> Bolge.N2 in (p.0, p.1) })
            }
        }
        sinirIzi = l + [l.first ?? nil]
    }

    private func cerceve(_ alan: CGSize) -> CGRect {
        guard let g = gorsel, g.size.width > 0, g.size.height > 0 else { return CGRect(origin: .zero, size: alan) }
        let s = min(alan.width / g.size.width, alan.height / g.size.height)
        let w = g.size.width * s, h = g.size.height * s
        return CGRect(x: (alan.width - w) / 2, y: (alan.height - h) / 2, width: w, height: h)
    }

    private func uv(_ q: CGPoint, _ r: CGRect) -> Bolge.N2 {
        (Double((q.x - r.minX) / max(r.width, 1)), Double((q.y - r.minY) / max(r.height, 1)))
    }

    private func ekran(_ p: Bolge.N2, _ r: CGRect) -> CGPoint {
        CGPoint(x: r.minX + CGFloat(p.x) * r.width, y: r.minY + CGFloat(p.y) * r.height)
    }

    private func ciz(_ ctx: GraphicsContext, _ r: CGRect) {
        // Sınır: görünen parçalar
        var s = Path()
        var acik = false
        for p in sinirIzi {
            guard let p, (-0.5...1.5).contains(p.x), (-0.5...1.5).contains(p.y) else { acik = false; continue }
            if acik { s.addLine(to: ekran(p, r)) } else { s.move(to: ekran(p, r)); acik = true }
        }
        ctx.stroke(s, with: .color(.green), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        let kalinlik = CGFloat(yaricap) * 2 * r.height
        for l in izler + (iz.isEmpty ? [] : [iz]) {
            var p = Path()
            guard let f = l.first else { continue }
            p.move(to: ekran(f, r))
            for q in l.dropFirst() { p.addLine(to: ekran(q, r)) }
            if firca {
                ctx.stroke(p, with: .color(.orange.opacity(0.55)), style: StrokeStyle(lineWidth: max(4, kalinlik), lineCap: .round, lineJoin: .round))
            } else {
                var k = p
                if l.count >= 3 { k.closeSubpath(); ctx.fill(k, with: .color(.red.opacity(0.25))) }
                ctx.stroke(p, with: .color(.red), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
        }
    }
}
