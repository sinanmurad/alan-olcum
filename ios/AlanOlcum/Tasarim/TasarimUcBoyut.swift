import SceneKit
import SwiftUI

/// Tasarımın uygulama içi 3B görünümü (SketchUp gibi): parmakla döndür, iki parmakla yakınlaştır.
/// Bölgeler ölçülen zeminin eğimiyle, objeler gerçek boylarıyla.
struct TasarimUcBoyut: View {
    let kayit: OlcumKaydi
    @Environment(\.dismiss) private var kapat
    @State private var sahne: SCNScene?
    @State private var hata: String?

    var body: some View {
        NavigationStack {
            Group {
                if let sahne {
                    SceneView(scene: sahne, pointOfView: sahne.rootNode.childNode(withName: "kamera", recursively: false),
                              options: [.allowsCameraControl, .autoenablesDefaultLighting])
                        .ignoresSafeArea(edges: .bottom)
                } else if let hata {
                    Text(hata).foregroundStyle(.secondary).padding()
                } else {
                    ProgressView("3B tasarım hazırlanıyor…")
                }
            }
            .navigationTitle("3B görünüm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Kapat") { kapat() } } }
        }
        .task {
            let k = kayit
            let sonuc: SCNScene? = await Task.detached {
                let zeminler = BolgeKatmani.usdzZeminleri(k)
                let objeler: [USDZDisa.Obje] = (k.objeler ?? []).compactMap { o in
                    Bundle.main.url(forResource: Kutuphane.eskiAdlar[o.tur] ?? o.tur, withExtension: "usdz").map {
                        USDZDisa.Obje(dosya: $0, konum: SIMD3<Float>(Float(o.x), Float(o.y), Float(o.z)), aciDerece: Float(o.aci), boy: Float(o.boy))
                    }
                }
                guard let s = try? USDZDisa.sahne(zeminler: zeminler, objeler: objeler) else { return nil }
                // Bölgeler ışıktan etkilensin (sabit renk yerine), gökyüzü rengi arka plan
                s.rootNode.enumerateHierarchy { n, _ in
                    n.geometry?.materials.forEach { if $0.lightingModel == .constant { $0.lightingModel = .lambert } }
                }
                s.background.contents = UIColor(red: 0.78, green: 0.86, blue: 0.95, alpha: 1)
                let (a, b) = s.rootNode.boundingBox
                let boy = max(Float(b.x - a.x), Float(b.z - a.z), 2)
                let kamera = SCNNode()
                kamera.name = "kamera"
                kamera.camera = SCNCamera()
                kamera.camera?.zFar = Double(boy * 10)
                kamera.simdPosition = SIMD3<Float>(0, boy * 0.9, boy * 1.1)
                kamera.simdLook(at: SIMD3<Float>(0, 0, 0))
                s.rootNode.addChildNode(kamera)
                let gunes = SCNNode()
                gunes.light = SCNLight()
                gunes.light?.type = .directional
                gunes.light?.intensity = 900
                gunes.simdEulerAngles = SIMD3<Float>(-.pi / 3, .pi / 5, 0)
                s.rootNode.addChildNode(gunes)
                return s
            }.value
            if let sonuc { sahne = sonuc } else { hata = String(localized: "Gösterilecek bölge ya da obje yok.") }
        }
    }
}
