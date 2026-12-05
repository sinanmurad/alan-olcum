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
    /// Seçili obje (dokununca); sürükleyerek taşınır, iki parmakla döndürülür, çöp kutusuyla silinir.
    @Published private(set) var secili: String?
    @Published private(set) var seciliAd: String?
    private var zeminKotu: YerelIDW?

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
        // Eller ve insanlar sanal içeriğin önüne geçebilsin (iPhone XS ve sonrası).
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            ayar.frameSemantics.insert(.personSegmentationWithDepth)
        }
        arView.session.delegate = self
        arView.session.run(ayar, options: [.resetTracking, .removeExistingAnchors])
        arView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(dokun(_:))))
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
        zeminKotu = YerelIDW(k.sinir + (k.kotNoktalari ?? []).map { Nokta($0.x, $0.y, $0.z) } + (k.otoKotlar ?? []).map { Nokta($0[0], $0[1], $0[2]) })
        let parca = zeminiKur()
        var yuklenemeyen: [String] = []
        for o in k.objeler ?? [] {
            if let e = Kutuphane.varlik(o) { objeyiSahneyeKoy(e) } else { yuklenemeyen.append(Kutuphane.oge(o.tur)?.ad ?? o.tur) }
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
                  let ham = UIImage(contentsOfFile: klasor.appendingPathComponent(kons.etkinDosya).path)?.cgImage,
                  case let img = KonseptTemizleme.temiz(ham, kamera: foto.kamera, objeler: k.objeler ?? []),
                  let e = try? ZeminKatmani.varlik(ag: ag, kamera: foto.kamera, doku: img, opaklik: Float(opaklik), vCevir: vCevir)
            else { continue }
            zemin.addChild(e)
            parca += 1
        }
        return parca
    }

    // MARK: - Objeleri sahada düzenleme

    private func objeyiSahneyeKoy(_ e: ModelEntity) {
        objeler.addChild(e)
        for g in arView.installGestures([.translation, .rotation], for: e) {
            g.addTarget(self, action: #selector(hareket(_:)))
        }
    }

    @objc private func dokun(_ g: UITapGestureRecognizer) {
        var e = arView.entity(at: g.location(in: arView))
        while let x = e, !(x.parent === objeler) { e = x.parent }
        if let kap = e, let id = Optional(kap.name), kayit?.objeler?.contains(where: { $0.id == id }) == true {
            secili = id
            let tur = kayit?.objeler?.first { $0.id == id }?.tur ?? ""
            seciliAd = Kutuphane.oge(tur)?.ad ?? tur
        } else {
            secili = nil
            seciliAd = nil
        }
    }

    @objc private func hareket(_ g: UIGestureRecognizer) {
        guard let eg = g as? EntityGestureRecognizer, let kap = eg.entity else { return }
        secili = kap.name
        let tur = kayit?.objeler?.first { $0.id == kap.name }?.tur ?? ""
        seciliAd = Kutuphane.oge(tur)?.ad ?? tur
        guard g.state == .ended else { return }
        konumuKaydet(kap)
    }

    /// Taşınan objeyi zemine oturtur ve kaydeder (plan, metraj ve sonraki gösterimler yeni yeri kullanır).
    private func konumuKaydet(_ kap: Entity) {
        guard var k = kayit, var l = k.objeler, let i = l.firstIndex(where: { $0.id == kap.name }) else { return }
        var p = kap.position(relativeTo: nil)
        if let z = zeminKotu { p.y = Float(z.deger(Double(p.x), Double(p.z))) }
        kap.setPosition(p, relativeTo: nil)
        let q = kap.orientation(relativeTo: nil)
        let aci = Double(2 * atan2(q.imag.y, q.real)) * 180 / .pi
        l[i].x = Double(p.x); l[i].y = Double(p.y); l[i].z = Double(p.z); l[i].aci = aci
        k.objeler = l
        kayit = k
        try? Depo.kaydet(k, klasor: klasor)
        zeminiKur() // objenin eski yeri zemin dokusundan temizlenir, yenisi açılır
    }

    /// Kütüphaneden ekranın ortasındaki zemin noktasına obje ekler.
    func ekle(tur: String, boy: Double) {
        guard var k = kayit else { return }
        let orta = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
        guard let isabet = arView.raycast(from: orta, allowing: .estimatedPlane, alignment: .horizontal).first else {
            durum = String(localized: "Ekranın ortasını zemine çevir, sonra tekrar ekle.")
            return
        }
        let c = isabet.worldTransform.columns.3
        let y = zeminKotu.map { $0.deger(Double(c.x), Double(c.z)) } ?? Double(c.y)
        let o = OlcumKaydi.KayitliObje(id: UUID().uuidString, tur: tur, x: Double(c.x), y: y, z: Double(c.z), boy: boy)
        guard let e = Kutuphane.varlik(o) else { durum = String(localized: "Model yüklenemedi:") + " " + tur; return }
        objeyiSahneyeKoy(e)
        k.objeler = (k.objeler ?? []) + [o]
        kayit = k
        try? Depo.kaydet(k, klasor: klasor)
        zeminiKur()
        secili = o.id
        seciliAd = Kutuphane.oge(tur)?.ad ?? tur
    }

    func seciliyiSil() {
        guard let id = secili, var k = kayit else { return }
        objeler.children.first { $0.name == id }?.removeFromParent()
        k.objeler = (k.objeler ?? []).filter { $0.id != id }
        kayit = k
        try? Depo.kaydet(k, klasor: klasor)
        zeminiKur()
        secili = nil
        seciliAd = nil
    }

    var proje: ProjeTuru { kayit?.projeTuru ?? .bahce }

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
    @State private var ekleAcik = false

    init(klasor: URL) { _m = StateObject(wrappedValue: GosterimModeli(klasor: klasor)) }

    var body: some View {
        ZStack {
            ARKap(arView: m.arView).ignoresSafeArea()
            if m.hazir { Nisangah(bulundu: true).opacity(0.7) } // "+" ile eklenen obje buraya konur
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
                        HStack {
                            if let ad = m.seciliAd {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ad).font(.footnote.weight(.semibold))
                                    Text("Sürükle: taşı · iki parmak: döndür").font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button(role: .destructive) { m.seciliyiSil() } label: { Image(systemName: "trash") }
                                    .buttonStyle(YuvarlakDugme())
                            } else {
                                Text("Objeye dokun: seç, sürükle, döndür").font(.caption).foregroundStyle(.secondary)
                                Spacer()
                            }
                            Button { ekleAcik = true } label: { Image(systemName: "plus") }
                                .buttonStyle(YuvarlakDugme())
                        }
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
        .sheet(isPresented: $ekleAcik) {
            ObjeSecici(proje: m.proje) { tur, boy in m.ekle(tur: tur, boy: boy) }
        }
    }
}
