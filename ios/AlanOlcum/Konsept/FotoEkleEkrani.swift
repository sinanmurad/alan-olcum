import AlanCekirdek
import ARKit
import RealityKit
import SwiftUI

/// Ölçümden sonra fotoğraf ekleme: saha kayıtlı haritadan tanınır, ölçülen sınır ekranda gösterilir
/// (yerinde duruyorsa tanıma doğrudur), sonra çekilen her fotoğraf ölçümle aynı koordinata bağlanır.
final class FotoEkleModeli: NSObject, ObservableObject, ARSessionDelegate {
    @Published private(set) var tanindi = false
    @Published private(set) var durum = String(localized: "Hazırlanıyor…")
    @Published private(set) var eklenen = 0
    @Published private(set) var flas = false
    @Published private(set) var takipNormal = false

    let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
    private let kok = AnchorEntity(world: .zero)
    private let klasor: URL
    private var haritaVar = false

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
            durum = String(localized: "Bu ölçümün saha haritası yok; sonradan fotoğraf eklenemez.")
        }
        arView.session.delegate = self
        arView.session.run(ayar, options: [.resetTracking, .removeExistingAnchors])
        arView.scene.addAnchor(kok)
    }

    func durdur() { arView.session.pause() }

    func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        if case .normal = camera.trackingState { takipNormal = true } else { takipNormal = false }
        guard haritaVar, !tanindi, case .normal = camera.trackingState else { return }
        tanindi = true
        durum = String(localized: "Saha tanındı. Yeşil sınır yerinde duruyorsa fotoğraf çekebilirsin; kaymışsa biraz daha etrafa bak.")
        sinirCiz()
    }

    private func sinirCiz() {
        guard let k = try? Depo.oku(klasor) else { return }
        let p = k.noktalar.map { SIMD3<Float>(Float($0.x), Float($0.y), Float($0.z)) }
        let yesil = UIColor(red: 0.24, green: 0.81, blue: 0.49, alpha: 1)
        for (a, b) in zip(p, p.dropFirst()) { kok.addChild(ARAraclari.cizgi(a, b, renk: yesil)) }
        if k.kapali, let ilk = p.first, let son = p.last { kok.addChild(ARAraclari.cizgi(son, ilk, renk: yesil)) }
        for n in p {
            let e = ARAraclari.kure(yesil)
            e.position = n
            kok.addChild(e)
        }
    }

    func cek() {
        guard tanindi, let frame = arView.session.currentFrame, case .normal = frame.camera.trackingState,
              var k = try? Depo.oku(klasor) else { return }
        let foto = FotoYakalama.yakala(frame, klasor: klasor, ad: FotoYakalama.sonrakiAd(k.fotograflar ?? []))
        k.fotograflar = (k.fotograflar ?? []) + [foto]
        try? Depo.kaydet(k, klasor: klasor)
        eklenen += 1
        flas = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.flas = false }
    }
}

struct FotoEkleEkrani: View {
    @StateObject private var m: FotoEkleModeli
    @Environment(\.dismiss) private var kapat

    init(klasor: URL) { _m = StateObject(wrappedValue: FotoEkleModeli(klasor: klasor)) }

    var body: some View {
        ZStack {
            ARKap(arView: m.arView).ignoresSafeArea()
            if m.flas { Color.white.opacity(0.6).ignoresSafeArea().allowsHitTesting(false) }
            VStack(spacing: 10) {
                HStack {
                    Button { kapat() } label: {
                        Image(systemName: "xmark").font(.headline).padding(10).background(.ultraThinMaterial, in: Circle())
                    }
                    Spacer()
                    if m.eklenen > 0 {
                        Text("\(m.eklenen) fotoğraf eklendi").font(.footnote.weight(.semibold))
                            .padding(8).background(.ultraThinMaterial, in: Capsule())
                    }
                }
                Text(m.durum)
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .padding(8)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                Spacer()
                Button { m.cek() } label: {
                    Image(systemName: "camera.fill").font(.title).frame(width: 72, height: 72)
                        .background(m.tanindi && m.takipNormal ? Color.white : Color.gray.opacity(0.5), in: Circle())
                        .foregroundStyle(.black)
                }
                .disabled(!m.tanindi || !m.takipNormal)
            }
            .padding()
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { m.baslat() }
        .onDisappear { m.durdur() }
    }
}
