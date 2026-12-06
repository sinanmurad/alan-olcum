import SceneKit
import SwiftUI

/// Tasarımın 3B görünümü. İki mod:
///  • Kuşbakışı: parmakla döndür, iki parmakla yakınlaştır.
///  • Yürü: göz hizasından (1,6 m) bahçede gez — sağa/sola kaydır dön, yukarı/aşağı kaydır ileri/geri yürü.
/// Sağ üstten OBJ (SketchUp, Blender) olarak dışa aktarılır.
struct TasarimUcBoyut: View {
    let kayit: OlcumKaydi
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
            let s: SCNScene? = await Task.detached { DisaAktarim.sahne(k) }.value
            guard let s else { hata = String(localized: "Gösterilecek bölge ya da obje yok. Önce 2 · Çiz'de bölge çiz."); return }
            let (a, b) = s.rootNode.boundingBox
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
            g.simdPosition = SIMD3<Float>(0, 1.6, (mx.z - mn.z) * 0.35)
            s.rootNode.addChildNode(g)
            sinir = (mn, mx)
            kusbakisi = kus
            goz = g
            yon = 0
            gozAyarla()
            sahne = s
        }
    }

    private func gozAyarla() {
        goz?.simdEulerAngles = SIMD3<Float>(-0.12, yon, 0)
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
    }

    private func objPaylas() {
        hazirlaniyor = true
        let k = kayit
        Task {
            let sonuc: Result<URL, Error> = await Task.detached {
                Result { try DisaAktarim.obj(k, ad: k.dosyaAdi) }
            }.value
            hazirlaniyor = false
            switch sonuc {
            case .success(let u): paylasilan = PaylasimDosyasi(url: u)
            case .failure(let e): disaHata = e.localizedDescription
            }
        }
    }
}
