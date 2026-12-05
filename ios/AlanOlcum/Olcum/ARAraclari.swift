import ARKit
import RealityKit
import SwiftUI
import UIKit

/// Ortak AR yardımcıları: oturum ayarı, ekran ortasından yüzeye ışın, çizim varlıkları.
enum ARAraclari {
    static func oturumuBaslat(_ arView: ARView) {
        let ayar = ARWorldTrackingConfiguration()
        ayar.planeDetection = [.horizontal, .vertical]
        ayar.environmentTexturing = .none
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            ayar.sceneReconstruction = .mesh // LiDAR'lı cihazlarda daha isabetli yüzey
        }
        arView.session.run(ayar, options: [.resetTracking, .removeExistingAnchors])

        let rehber = ARCoachingOverlayView()
        rehber.session = arView.session
        rehber.goal = .anyPlane
        rehber.activatesAutomatically = true
        rehber.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        rehber.frame = arView.bounds
        arView.addSubview(rehber)
    }

    /// Ekran ortasından yüzeye ışın. Yüzey bulunamazsa nil: tahmini nokta konulmaz.
    /// `hizalama` .horizontal ise duvarlar yok sayılır (zemin ve yatay yüzeyler).
    static func ortadanIsin(_ arView: ARView, hizalama: ARRaycastQuery.TargetAlignment = .any) -> SIMD3<Float>? {
        let orta = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
        let sonuc = arView.raycast(from: orta, allowing: .existingPlaneGeometry, alignment: hizalama).first
            ?? arView.raycast(from: orta, allowing: .estimatedPlane, alignment: hizalama).first
        guard let s = sonuc else { return nil }
        let c = s.worldTransform.columns.3
        return SIMD3<Float>(c.x, c.y, c.z)
    }

    /// Ekran ortasından geçen kamera ışını (başlangıç, birim yön).
    static func kameraIsini(_ arView: ARView) -> (baslangic: SIMD3<Float>, yon: SIMD3<Float>)? {
        guard let r = arView.ray(through: CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)) else { return nil }
        return (r.origin, simd_normalize(r.direction))
    }

    static func kure(_ renk: UIColor, yaricap: Float = 0.012) -> ModelEntity {
        ModelEntity(mesh: .generateSphere(radius: yaricap), materials: [UnlitMaterial(color: renk)])
    }

    /// a ile b arasında ince çubuk.
    static func cizgi(_ a: SIMD3<Float>, _ b: SIMD3<Float>, renk: UIColor) -> ModelEntity {
        let uzunluk = simd_distance(a, b)
        let e = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.005, 0.005, max(uzunluk, 0.001))), materials: [UnlitMaterial(color: renk)])
        cizgiyiGuncelle(e, a, b)
        return e
    }

    static func cizgiyiGuncelle(_ e: ModelEntity, _ a: SIMD3<Float>, _ b: SIMD3<Float>) {
        let uzunluk = simd_distance(a, b)
        e.model?.mesh = .generateBox(size: SIMD3<Float>(0.005, 0.005, max(uzunluk, 0.001)))
        let orta = (a + b) / 2
        e.position = orta
        if uzunluk > 0.0001 { e.look(at: b, from: orta, relativeTo: nil) }
    }
}

/// ARView'u SwiftUI'ye taşır.
struct ARKap: UIViewRepresentable {
    let arView: ARView
    func makeUIView(context: Context) -> ARView { arView }
    func updateUIView(_ uiView: ARView, context: Context) {}
}

/// Ekran ortasındaki nişangâh.
struct Nisangah: View {
    let bulundu: Bool
    var body: some View {
        ZStack {
            Circle().stroke(bulundu ? Color.green : Color.white.opacity(0.6), lineWidth: 2).frame(width: 28, height: 28)
            Circle().fill(bulundu ? Color.green : Color.white.opacity(0.6)).frame(width: 5, height: 5)
        }
        .shadow(radius: 2)
        .allowsHitTesting(false)
    }
}
