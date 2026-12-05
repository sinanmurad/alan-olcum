import ARKit
import AlanCekirdek
import Combine
import RealityKit
import SwiftUI

/// Ölçüm ekranının durumu ve AR mantığı.
/// Akış: nişangâh yüzeye oturur → "Nokta ekle" → noktalar arası mesafe anında hesaplanır.
/// Arka planda kareler ve kamera pozları kaydedilir (sonradan ince ayar için).
final class OlcumModeli: NSObject, ObservableObject, ARSessionDelegate {
    struct Etiket: Identifiable {
        let id: Int
        let konum: CGPoint
        let metin: String
    }

    @Published private(set) var noktalar: [SIMD3<Float>] = []
    @Published private(set) var kapali = false
    @Published private(set) var nisanVar = false
    @Published private(set) var canliMesafe: Double?
    @Published private(set) var etiketler: [Etiket] = []
    @Published private(set) var kareSayisi = 0
    @Published private(set) var takipMesaji: String?

    let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
    private let kok = AnchorEntity(world: .zero)
    private let nisanKure = ARAraclari.kure(.white, yaricap: 0.006)
    private let canliCizgi = ARAraclari.cizgi(.zero, .zero, renk: .white)
    private var kalicilar: [Entity] = []
    private var nisan: SIMD3<Float>?
    private var guncelleme: Cancellable?
    private var sonEtiket: TimeInterval = 0
    private(set) var kaydedici: Kaydedici?
    private var klasor: URL?

    private let vurgu = UIColor(red: 0.24, green: 0.81, blue: 0.49, alpha: 1)

    func baslat() {
        let k = Depo.yeniKlasor()
        klasor = k
        kaydedici = Kaydedici(klasor: k)
        arView.session.delegate = self
        ARAraclari.oturumuBaslat(arView)
        arView.scene.addAnchor(kok)
        kok.addChild(nisanKure)
        kok.addChild(canliCizgi)
        guncelleme = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] _ in self?.kareGuncelle() }
    }

    func durdur() {
        guncelleme?.cancel()
        arView.session.pause()
        kaydedici?.bitir()
    }

    // MARK: - Kullanıcı eylemleri

    func noktaEkle() {
        guard let p = nisan, !kapali else { return }
        noktalar.append(p)
        let kure = ARAraclari.kure(vurgu)
        kure.position = p
        kok.addChild(kure)
        kalicilar.append(kure)
        if noktalar.count >= 2 {
            let c = ARAraclari.cizgi(noktalar[noktalar.count - 2], p, renk: vurgu)
            kok.addChild(c)
            kalicilar.append(c)
        }
    }

    func kapat() {
        guard noktalar.count >= 3, !kapali else { return }
        let c = ARAraclari.cizgi(noktalar[noktalar.count - 1], noktalar[0], renk: vurgu)
        kok.addChild(c)
        kalicilar.append(c)
        kapali = true
    }

    func geriAl() {
        if kapali {
            kapali = false
            kalicilar.popLast()?.removeFromParent()
            return
        }
        guard !noktalar.isEmpty else { return }
        noktalar.removeLast()
        kalicilar.popLast()?.removeFromParent() // nokta
        if !noktalar.isEmpty { kalicilar.popLast()?.removeFromParent() } // ona giden çizgi
    }

    func temizle() {
        kalicilar.forEach { $0.removeFromParent() }
        kalicilar.removeAll()
        noktalar.removeAll()
        kapali = false
    }

    /// Ölçümü kaydeder; kayıt klasörünü döndürür.
    @discardableResult
    func kaydet(ad: String) throws -> URL? {
        guard let klasor else { return nil }
        kaydedici?.bitir()
        let p = noktalar.map(nokta)
        let kayit = OlcumKaydi(
            ad: ad,
            tarih: Date(),
            noktalar: p.enumerated().map { OlcumKaydi.KayitliNokta(ad: "P\($0.offset + 1)", x: $0.element.x, y: $0.element.y, z: $0.element.z) },
            kapali: kapali,
            cevreM: Olcum.cevre(p, kapali: kapali),
            alanM2: kapali ? Olcum.alan(p) : nil,
            yatayAlanM2: kapali ? Olcum.yatayAlan(p) : nil,
            kareSayisi: kaydedici?.sayi ?? 0,
            cihaz: UIDevice.current.model + " " + UIDevice.current.systemVersion
        )
        try Depo.kaydet(kayit, klasor: klasor)
        return klasor
    }

    // MARK: - Hesaplanan değerler

    var noktalarCift: [Nokta] { noktalar.map(nokta) }
    var cevre: Double { Olcum.cevre(noktalarCift, kapali: kapali) }
    var alan: Double? { kapali ? Olcum.alan(noktalarCift) : nil }
    var yatayAlan: Double? { kapali ? Olcum.yatayAlan(noktalarCift) : nil }
    var kotFarki: Double { Olcum.kotFarki(noktalarCift) }

    // MARK: - Her karede

    private func kareGuncelle() {
        nisan = ARAraclari.ortadanIsin(arView)
        if let n = nisan {
            nisanKure.isEnabled = true
            nisanKure.position = n
        } else {
            nisanKure.isEnabled = false
        }
        if let son = noktalar.last, let n = nisan, !kapali {
            canliCizgi.isEnabled = true
            ARAraclari.cizgiyiGuncelle(canliCizgi, son, n)
        } else {
            canliCizgi.isEnabled = false
        }

        // Ekrandaki etiketler saniyede ~15 kez güncellenir.
        let simdi = CACurrentMediaTime()
        guard simdi - sonEtiket > 0.066 else { return }
        sonEtiket = simdi
        nisanVar = nisan != nil
        canliMesafe = (noktalar.last != nil && nisan != nil && !kapali) ? Olcum.mesafe(nokta(noktalar.last!), nokta(nisan!)) : nil
        kareSayisi = kaydedici?.sayi ?? 0

        var yeni: [Etiket] = []
        var parcalar: [(SIMD3<Float>, SIMD3<Float>)] = zip(noktalar, noktalar.dropFirst()).map { ($0, $1) }
        if kapali, let ilk = noktalar.first, let son = noktalar.last { parcalar.append((son, ilk)) }
        for (i, (a, b)) in parcalar.enumerated() {
            if let ekran = arView.project((a + b) / 2) {
                yeni.append(Etiket(id: i, konum: ekran, metin: Bicim.metre(Olcum.mesafe(nokta(a), nokta(b)))))
            }
        }
        etiketler = yeni
    }

    // MARK: - ARSessionDelegate

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        kaydedici?.degerlendir(frame)
    }

    func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        switch camera.trackingState {
        case .normal:
            takipMesaji = nil
        case .notAvailable:
            takipMesaji = String(localized: "Takip kullanılamıyor")
        case .limited(let sebep):
            switch sebep {
            case .excessiveMotion: takipMesaji = String(localized: "Daha yavaş hareket et")
            case .insufficientFeatures: takipMesaji = String(localized: "Yüzeyde yeterli doku yok; ışığı artır ya da başka açıdan bak")
            case .initializing, .relocalizing: takipMesaji = String(localized: "Telefonu yavaşça gezdir")
            @unknown default: takipMesaji = String(localized: "Takip sınırlı")
            }
        }
    }
}
