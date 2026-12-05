import AlanCekirdek
import ARKit
import Combine
import RealityKit
import SwiftUI

/// Saha 2: müşteriye gösterim. Kayıtlı dünya haritasıyla sahayı tanır, konsept zemin katmanını ve
/// kütüphane objelerini gerçek yerlerine koyar. Müşteri serbestçe dolaşır.
final class GosterimModeli: NSObject, ObservableObject, ARSessionDelegate {
    @Published private(set) var durum: String = String(localized: "Hazırlanıyor…")
    @Published private(set) var hazir = false
    @Published var konseptGorunur = true { didSet { zemin.isEnabled = konseptGorunur; objeler.isEnabled = konseptGorunur } }
    @Published var opaklik: Double = 1 { didSet { opaklikUygula() } }
    @Published var vCevir = UserDefaults.standard.bool(forKey: "dokuVCevir") {
        didSet { UserDefaults.standard.set(vCevir, forKey: "dokuVCevir"); if yuklendi { zeminiKur() } }
    }
    private var kayit: OlcumKaydi?

    let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
    private let kok = AnchorEntity(world: .zero)
    private let zemin = Entity()
    private let objeler = Entity()
    private var haritaVar = false
    private var yuklendi = false
    private let klasor: URL

    init(klasor: URL) {
        self.klasor = klasor
        super.init()
    }

    func baslat() {
        let ayar = ARWorldTrackingConfiguration()
        ayar.planeDetection = [.horizontal]
        if let h = Depo.haritaOku(klasor) {
            ayar.initialWorldMap = h
            haritaVar = true
            durum = String(localized: "Sahayı tanıyor: ölçüm yaptığın yerde dur, telefonu yavaşça etrafa gezdir.")
        } else {
            durum = String(localized: "Bu ölçümün dünya haritası yok; konsept doğru yere oturamaz. Yeni ölçümle dene.")
        }
        arView.session.delegate = self
        arView.session.run(ayar, options: [.resetTracking, .removeExistingAnchors])
        arView.scene.addAnchor(kok)
        kok.addChild(zemin)
        kok.addChild(objeler)
    }

    func durdur() { arView.session.pause() }

    func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        guard haritaVar else { return }
        switch camera.trackingState {
        case .normal:
            if !yuklendi { yukle() }
        case .limited(.relocalizing):
            durum = String(localized: "Sahayı tanıyor: ölçüm yaptığın yerde dur, telefonu yavaşça etrafa gezdir.")
        default:
            break
        }
    }

    private func yukle() {
        yuklendi = true
        guard let k = try? Depo.oku(klasor) else { durum = String(localized: "Ölçüm okunamadı."); return }
        kayit = k
        let parca = zeminiKur()
        var yuklenemeyen: [String] = []
        for o in k.objeler ?? [] {
            if let e = Kutuphane.varlik(o) { objeler.addChild(e) } else { yuklenemeyen.append(Kutuphane.oge(o.tur)?.ad ?? o.tur) }
        }
        hazir = true
        if parca == 0 && (k.objeler ?? []).isEmpty {
            durum = String(localized: "Saha tanındı, ama gösterilecek konsept ya da obje yok.")
        } else {
            durum = String(localized: "Saha tanındı. Etrafta dolaşabilirsin.")
        }
        if !yuklenemeyen.isEmpty { durum += "\n" + String(localized: "Model yüklenemedi:") + " " + yuklenemeyen.joined(separator: ", ") }
    }

    @discardableResult
    private func zeminiKur() -> Int {
        zemin.children.removeAll()
        guard let k = kayit, let ag = ZeminKatmani.ag(k) else { return 0 }
        var parca = 0
        for kons in k.konseptler ?? [] {
            guard let foto = k.fotograflar?.first(where: { $0.ad == kons.foto }),
                  let img = UIImage(contentsOfFile: klasor.appendingPathComponent(kons.etkinDosya).path)?.cgImage,
                  let e = try? ZeminKatmani.varlik(ag: ag, kamera: foto.kamera, doku: img, opaklik: Float(opaklik), vCevir: vCevir)
            else { continue }
            zemin.addChild(e)
            parca += 1
        }
        return parca
    }

    private func opaklikUygula() {
        for case let m as ModelEntity in zemin.children {
            guard var mal = m.model?.materials.first as? UnlitMaterial else { continue }
            mal.blending = .transparent(opacity: .init(floatLiteral: Float(opaklik)))
            m.model?.materials = [mal]
        }
    }
}

struct SahaGosterimi: View {
    @StateObject private var m: GosterimModeli
    @Environment(\.dismiss) private var kapat

    init(klasor: URL) { _m = StateObject(wrappedValue: GosterimModeli(klasor: klasor)) }

    var body: some View {
        ZStack {
            ARKap(arView: m.arView).ignoresSafeArea()
            VStack(spacing: 10) {
                HStack {
                    Button { kapat() } label: {
                        Image(systemName: "xmark").font(.headline).padding(10).background(.ultraThinMaterial, in: Circle())
                    }
                    Spacer()
                }
                Text(m.durum)
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .padding(8)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                Spacer()
                if m.hazir {
                    VStack(spacing: 8) {
                        Picker("", selection: $m.konseptGorunur) {
                            Text("Mevcut hali").tag(false)
                            Text("Konsept").tag(true)
                        }
                        .pickerStyle(.segmented)
                        HStack {
                            Image(systemName: "circle.lefthalf.filled")
                            Slider(value: $m.opaklik, in: 0.2...1)
                        }
                        DisclosureGroup("Sorun giderme") {
                            Toggle("Konsept baş aşağı görünüyorsa çevir", isOn: $m.vCevir).font(.footnote)
                        }
                        .font(.footnote)
                    }
                    .padding(12)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding()
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { m.baslat() }
        .onDisappear { m.durdur() }
    }
}
