import AlanCekirdek
import SceneKit
import SwiftUI

/// Tasarımın 3B görünümü. İki mod:
///  • Kuşbakışı: parmakla döndür, iki parmakla yakınlaştır.
///  • Yürü: göz hizasından (1,6 m) bahçede gez — sağa/sola kaydır dön, yukarı/aşağı kaydır ileri/geri yürü.
/// Sağ üstten OBJ (SketchUp, Blender) olarak dışa aktarılır.
struct TasarimUcBoyut: View {
    let kayit: OlcumKaydi
    var klasor: URL? = nil
    @Environment(\.dismiss) private var kapat
    @State private var sahne: SCNScene?
    @State private var hata: String?
    @State private var yuru = false
    @State private var kusbakisi: SCNNode?
    @State private var goz: SCNNode?
    @State private var yon: Float = 0
    @State private var son: CGSize = .zero
    @State private var sinir: (SIMD3<Float>, SIMD3<Float>) = (.zero, .zero)
    @State private var paylasilan: PaylasimDosyasi?
    @State private var hazirlaniyor = false
    @State private var disaHata: String?
    @State private var kayma: SIMD3<Float> = .zero
    @State private var konum: SIMD3<Float> = .zero      // gözün sahnedeki yeri (küçük harita için)

    private var eksen: Bolge.Eksen { Bolge.Eksen(sinir: kayit.sinir) }

    /// Bölgeye git: aynı malzemeli bölgelerden en büyüğünün ortası (dünya x, z).
    struct Gidilecek: Identifiable { let ad: String; let renk: Color; let x: Double; let z: Double; var id: String { ad } }

    private var gidilecekler: [Gidilecek] {
        var l: [(String, Color, Double, Double, Double)] = []
        for b in kayit.bolgeler ?? [] {
            let p = b.noktalar.filter { $0.count == 2 }
            guard p.count >= 3 else { continue }
            let m = Malzemeler.malzeme(b.malzeme)
            let ad = m.tamAd(ebat: b.ebatCm, renk: b.renk)
            let c = (p.map { $0[0] }.reduce(0, +) / Double(p.count), p.map { $0[1] }.reduce(0, +) / Double(p.count))
            let a = Bolge.alan(p.map { e -> Bolge.N2 in (e[0], e[1]) })
            if let i = l.firstIndex(where: { $0.0 == ad }) { if a > l[i].4 { l[i] = (ad, l[i].1, c.0, c.1, a) } }
            else { l.append((ad, Color(DokuUretici.ortalamaRenk(m, renk: b.renk)), c.0, c.1, a)) }
        }
        return l.map { Gidilecek(ad: $0.0, renk: $0.1, x: $0.2, z: $0.3) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let sahne {
                    ZStack(alignment: .bottom) {
                        if yuru {
                            SceneView(scene: sahne, pointOfView: goz, options: [.autoenablesDefaultLighting])
                                .id("yuru")
                                .gesture(DragGesture(minimumDistance: 0)
                                    .onChanged { g in yuruHareket(g.translation) }
                                    .onEnded { _ in son = .zero })
                        } else {
                            SceneView(scene: sahne, pointOfView: kusbakisi, options: [.allowsCameraControl, .autoenablesDefaultLighting])
                                .id("kus")
                        }
                        VStack(spacing: 8) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(gidilecekler) { g in
                                        Button { bolgeyeGit(g.x, g.z) } label: {
                                            HStack(spacing: 6) {
                                                RoundedRectangle(cornerRadius: 3).fill(g.renk).frame(width: 12, height: 12)
                                                Text(g.ad).font(.footnote.weight(.semibold)).lineLimit(1)
                                            }
                                            .padding(.horizontal, 12).padding(.vertical, 8)
                                            .background(.ultraThinMaterial, in: Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                            if yuru {
                                Text("Sağa-sola kaydır: dön · Yukarı-aşağı kaydır: yürü")
                                    .font(.footnote.weight(.semibold)).padding(8)
                                    .background(.ultraThinMaterial, in: Capsule())
                            }
                            Picker("Görünüm", selection: $yuru) {
                                Text("Kuşbakışı").tag(false)
                                Text("İçinde yürü").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .padding(.horizontal, 24)
                        }
                        .padding(.bottom, 24)
                    }
                    .overlay(alignment: .topTrailing) {
                        if yuru {
                            Canvas { ctx, b in kucukHarita(ctx, b) }
                                .frame(width: 120, height: 120)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                                .padding(12)
                                .allowsHitTesting(false)
                        }
                    }
                    .ignoresSafeArea(edges: .bottom)
                } else if let hata {
                    Text(hata).foregroundStyle(.secondary).padding()
                } else {
                    ProgressView("3B tasarım hazırlanıyor…")
                }
            }
            .navigationTitle("3B görünüm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Kapat") { kapat() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button { objPaylas() } label: {
                        if hazirlaniyor { ProgressView() } else { Label("SketchUp'a aktar (OBJ)", systemImage: "square.and.arrow.up") }
                    }
                    .disabled(sahne == nil || hazirlaniyor)
                }
            }
            .sheet(item: $paylasilan) { d in PaylasimSayfasi(dosya: d.url) }
            .alert("Dışa aktarılamadı", isPresented: Binding(get: { disaHata != nil }, set: { if !$0 { disaHata = nil } })) {
                Button("Tamam", role: .cancel) {}
            } message: { Text(disaHata ?? "") }
        }
        .task {
            let k = kayit
            let kl = klasor
            let sk = await Task.detached { DisaAktarim.sahneVeKayma(k, klasor: kl) }.value
            guard let (s, ky) = sk else { hata = String(localized: "Gösterilecek bölge ya da obje yok. Önce 2 · Proje'de bölge çiz."); return }
            // Sonsuz çim zemini (SCNFloor) sınır kutusunu bozar: kamerayı yalnızca alana göre kur
            let cevre = s.rootNode.childNode(withName: "cevre", recursively: false)
            cevre?.removeFromParentNode()
            let (a, b) = s.rootNode.boundingBox
            if let cevre { s.rootNode.addChildNode(cevre) }
            let mn = SIMD3<Float>(Float(a.x), Float(a.y), Float(a.z)), mx = SIMD3<Float>(Float(b.x), Float(b.y), Float(b.z))
            let boy = max(mx.x - mn.x, mx.z - mn.z, 2)
            let kus = SCNNode()
            kus.camera = SCNCamera()
            kus.camera?.zFar = Double(boy * 10)
            kus.simdPosition = SIMD3<Float>(0, boy * 0.9, boy * 1.1)
            kus.simdLook(at: .zero)
            s.rootNode.addChildNode(kus)
            let g = SCNNode()
            g.camera = SCNCamera()
            g.camera?.zNear = 0.05
            g.camera?.zFar = Double(boy * 10)
            g.camera?.fieldOfView = 70
            g.simdPosition = SIMD3<Float>(0, 1.6, (mx.z - mn.z) * 0.55)
            s.rootNode.addChildNode(g)
            sinir = (mn, mx)
            kayma = ky
            konum = g.simdPosition
            kusbakisi = kus
            goz = g
            yon = 0
            gozAyarla()
            sahne = s
        }
    }

    private func gozAyarla() {
        goz?.simdEulerAngles = SIMD3<Float>(-0.22, yon, 0)
    }

    private func yuruHareket(_ t: CGSize) {
        let dx = Float(t.width - son.width), dy = Float(t.height - son.height)
        son = t
        guard let g = goz else { return }
        yon -= dx * 0.006
        gozAyarla()
        let ileri = SIMD3<Float>(-sin(yon), 0, -cos(yon))
        var p = g.simdPosition - ileri * dy * 0.012
        let pay: Float = 1.5
        p.x = min(max(p.x, sinir.0.x - pay), sinir.1.x + pay)
        p.z = min(max(p.z, sinir.0.z - pay), sinir.1.z + pay)
        p.y = 1.6
        g.simdPosition = p
        konum = p
    }

    private func bolgeyeGit(_ x: Double, _ z: Double) {
        if !yuru { yuru = true }
        let p = SIMD3<Float>(Float(x) - kayma.x, 1.6, Float(z) - kayma.z)
        // Bölgenin ortasından biraz geride dur, ortaya bak
        let ileri = SIMD3<Float>(-sin(yon), 0, -cos(yon))
        let yeni = p - ileri * 1.5
        goz?.simdPosition = SIMD3<Float>(yeni.x, 1.6, yeni.z)
        konum = goz?.simdPosition ?? konum
    }

    /// Küçük harita: plan, bölgeler ve senin yerin + baktığın yön.
    private func kucukHarita(_ ctx: GraphicsContext, _ b: CGSize) {
        let e = eksen
        let s = kayit.sinir.map { e.plana($0.x, $0.z) }
        guard s.count >= 3, let x0 = s.map(\.x).min(), let x1 = s.map(\.x).max(), let y0 = s.map(\.y).min(), let y1 = s.map(\.y).max() else { return }
        let pay = 12.0
        let o = min((Double(b.width) - 2 * pay) / max(x1 - x0, 0.1), (Double(b.height) - 2 * pay) / max(y1 - y0, 0.1))
        let cx = (Double(b.width) - (x1 - x0) * o) / 2, cy = (Double(b.height) - (y1 - y0) * o) / 2
        func n(_ p: Bolge.N2) -> CGPoint { CGPoint(x: cx + (p.x - x0) * o, y: Double(b.height) - cy - (p.y - y0) * o) }
        func yol(_ c: [Bolge.N2]) -> Path { var p = Path(); p.addLines(c.map(n)); p.closeSubpath(); return p }
        ctx.fill(yol(s), with: .color(Color(white: 0.88)))
        for bl in kayit.bolgeler ?? [] {
            let c = bl.noktalar.filter { $0.count == 2 }.map { e.plana($0[0], $0[1]) }
            guard c.count >= 3 else { continue }
            ctx.fill(yol(c), with: .color(Color(DokuUretici.ortalamaRenk(Malzemeler.malzeme(bl.malzeme), renk: bl.renk))))
        }
        ctx.stroke(yol(s), with: .color(.green), lineWidth: 2)
        let dunya = konum + kayma
        let ben = e.plana(Double(dunya.x), Double(dunya.z))
        let ileri = e.plana(Double(dunya.x - sin(yon)), Double(dunya.z - cos(yon)))
        let pb = n(ben), pi = n(ileri)
        let dx = pi.x - pb.x, dy = pi.y - pb.y, l = max(hypot(dx, dy), 0.001)
        var ok = Path(); ok.move(to: pb); ok.addLine(to: CGPoint(x: pb.x + dx / l * 16, y: pb.y + dy / l * 16))
        ctx.stroke(ok, with: .color(.red), lineWidth: 3)
        ctx.fill(Path(ellipseIn: CGRect(x: pb.x - 5, y: pb.y - 5, width: 10, height: 10)), with: .color(.red))
    }

    private func objPaylas() {
        hazirlaniyor = true
        let k = kayit
        let kl = klasor
        Task {
            let sonuc: Result<URL, Error> = await Task.detached {
                Result { try DisaAktarim.obj(k, ad: k.dosyaAdi, klasor: kl) }
            }.value
            hazirlaniyor = false
            switch sonuc {
            case .success(let u): paylasilan = PaylasimDosyasi(url: u)
            case .failure(let e): disaHata = e.localizedDescription
            }
        }
    }
}
