import AlanCekirdek
import ARKit
import Combine
import Metal
import RealityKit
import SwiftUI

/// Saha 2: müşteriye gösterim. Kayıtlı dünya haritasıyla sahayı tanır, konsept zemin katmanını ve
/// kütüphane objelerini gerçek yerlerine koyar. Müşteri serbestçe dolaşır.
final class GosterimModeli: NSObject, ObservableObject, ARSessionDelegate {
    @Published private(set) var durum: String = String(localized: "Hazırlanıyor…")
    @Published private(set) var hazir = false
    @Published var konseptGorunur = true { didSet { gorunurlukUygula() } }
    /// ChatGPT görselini zemine yansıt (eski yöntem). Tasarım bölgesi varsa varsayılan kapalı.
    @Published var yansitma = true { didSet { gorunurlukUygula() } }
    /// Sahada bölge çizimi: nil değilse çizim sürüyor (köşeler, kayıt koordinatında).
    @Published private(set) var bolgeCizim: [SIMD3<Float>]?
    /// Fotoğraf noktası (önce/sonra): seçilen fotoğraf, yön tarifi ve hizada mı.
    @Published private(set) var fotoNoktasi: String?
    @Published private(set) var fotoRehber = ""
    @Published private(set) var fotoHizali = false
    @Published private(set) var fotoKonsept: UIImage?
    @Published private(set) var bolgeVar = false
    @Published var opaklik: Double = 1 { didSet { opaklikUygula() } }
    @Published var vCevir = UserDefaults.standard.bool(forKey: "dokuVCevir") {
        didSet { UserDefaults.standard.set(vCevir, forKey: "dokuVCevir"); if yuklendi { zeminiKur() } }
    }
    private var kayit: OlcumKaydi?
    /// Seçili obje (dokununca); sürükleyerek taşınır, iki parmakla döndürülür, çöp kutusuyla silinir.
    @Published private(set) var secili: String?
    @Published private(set) var seciliAd: String?
    private var zeminKotu: YerelIDW?

    // Görünüm katmanları (varsayılan kapalı; kayda yazılmaz)
    @Published var gece = false { didSet { geceUygula() } }
    @Published var yil: Double = 0 { didSet { buyumeUygula() } }
    @Published private(set) var kayitta = false
    @Published var video: PaylasimDosyasi?
    @Published var uyari: String?
    private var geceModu: GeceModu?
    private var cesmeler: [String: CesmeEfekti] = [:]
    private var guncellemeAbonesi: Cancellable?
    private let el = ElTakibi()

    let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
    private let kok = AnchorEntity(world: .zero)
    private let zemin = Entity()
    private let objeler = Entity()
    private let bolgeKatmani = Entity()
    private let cizimKatmani = Entity()
    private let fotoIsareti = Entity()
    private var haritaVar = false
    private var yuklendi = false
    private var relokalizeGoruldu = false
    private var yukseklikDuzeltildi = false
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
        kok.addChild(bolgeKatmani)
        kok.addChild(objeler)
        kok.addChild(cizimKatmani)
        kok.addChild(fotoIsareti)
        guncellemeAbonesi = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in
            self?.cesmeler.values.forEach { $0.guncelle(Float(e.deltaTime)) }
        }
    }

    // Yükseklik denetimi: ayağının altındaki gerçek zemin düzlemi bulununca, konsept zemini o yükseklikte mi?
    // Değilse (harita eşleşmesinde dikey kayma) tüm katman bir kez o kadar kaydırılır.
    func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) { zeminDenetle(anchors) }
    func session(_ session: ARSession, didAdd anchors: [ARAnchor]) { zeminDenetle(anchors) }

    private var zeminAdaylari: [UUID: (alan: Float, merkez: SIMD3<Float>)] = [:]
    private var hazirZamani: Date?

    /// Ayak altındaki gerçek zemin düzlemlerini 3 sn toplar; en büyüğüne göre katmanın yüksekliğini bir kez düzeltir.
    /// Saksı, masa gibi yüzeyler (kameradan 1,1 m'den az aşağıda) ve alan dışı düzlemler sayılmaz; 60 cm'den büyük fark uygulanmaz.
    private func zeminDenetle(_ anchors: [ARAnchor]) {
        guard hazir, !yukseklikDuzeltildi, let kamera = session_kameraY() else { return }
        if hazirZamani == nil { hazirZamani = Date() }
        for case let d as ARPlaneAnchor in anchors where d.alignment == .horizontal {
            let alan = d.planeExtent.width * d.planeExtent.height
            let m4 = d.transform * SIMD4<Float>(d.center.x, d.center.y, d.center.z, 1)
            let merkez = SIMD3<Float>(m4.x, m4.y, m4.z)
            let yerel = kok.convert(position: merkez, from: nil)
            guard alan > 1.0, merkez.y < kamera - 1.1, let sinir = kayit?.sinir,
                  ZeminAgi.icinde(Double(yerel.x), Double(yerel.z), sinir) else { zeminAdaylari[d.identifier] = nil; continue }
            zeminAdaylari[d.identifier] = (alan, merkez)
        }
        guard let t = hazirZamani, Date().timeIntervalSince(t) > 3,
              let enIyi = zeminAdaylari.values.max(by: { $0.alan < $1.alan }),
              let fark = yukseklikFarki(enIyi.merkez) else { return }
        yukseklikDuzeltildi = true
        if abs(fark) > 0.6 {
            durum = String(localized: "Saha tanındı. Zemin yüksekliği şüpheli; gerekirse \"Sorun giderme → Zemine oturt\".")
        } else if abs(fark) > 0.05 {
            kok.position.y += fark
            durum = String(localized: "Saha tanındı. Zemin yüksekliği düzeltildi:") + String(format: " %+.0f cm", fark * 100)
        }
    }

    private func session_kameraY() -> Float? { arView.session.currentFrame.map { $0.camera.transform.columns.3.y } }

    /// Gerçek zemin noktası (dünya) ile konsept zemininin aynı yerdeki yüksekliği arasındaki fark.
    private func yukseklikFarki(_ dunya: SIMD3<Float>) -> Float? {
        guard let z = zeminKotu else { return nil }
        let yerel = kok.convert(position: dunya, from: nil)
        let beklenen = Float(z.deger(Double(yerel.x), Double(yerel.z)))
        return yerel.y - beklenen
    }

    /// Elle: ekranın ortasındaki gerçek zemine konsept katmanını oturt.
    func zemineOturt() {
        let orta = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
        guard let i = arView.raycast(from: orta, allowing: .existingPlaneGeometry, alignment: .horizontal).first
                ?? arView.raycast(from: orta, allowing: .estimatedPlane, alignment: .horizontal).first,
              let fark = yukseklikFarki(SIMD3<Float>(i.worldTransform.columns.3.x, i.worldTransform.columns.3.y, i.worldTransform.columns.3.z))
        else { durum = String(localized: "Ekranın ortasını alanın zeminine çevir, sonra tekrar dene."); return }
        kok.position.y += fark
        yukseklikDuzeltildi = true
        durum = String(localized: "Zemine oturtuldu:") + String(format: " %+.0f cm", fark * 100)
    }

    // Çeşmeye el ile dokunma: yalnız sahada çeşme varsa, saniyede ~6 kare.
    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        if fotoNoktasi != nil { fotoRehberGuncelle(frame) }
        guard !cesmeler.isEmpty, konseptGorunur else { return }
        el.isle(frame, gorunum: arView) { [weak self] uclar in
            guard let self else { return }
            for u in uclar { for c in self.cesmeler.values { if let p = c.suNoktasi(u) { c.dokun(yerel: p) } } }
        }
    }

    func durdur() { arView.session.pause() }

    func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        guard haritaVar else { return }
        switch camera.trackingState {
        case .normal:
            guard !yuklendi else { return }
            if relokalizeGoruldu {
                yukle()
            } else {
                // Harita eşleşmeden "normal"e geçtiyse koordinatlar telefonun başlangıç yerine göre olur:
                // içerik yanlış yere (ör. 1 m yukarı/aşağı) düşer. Kısa bekle; eşleşme gelmezse yine de aç ve uyar.
                DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
                    guard let self, !self.yuklendi, case .normal? = self.arView.session.currentFrame?.camera.trackingState else { return }
                    self.yukle()
                    self.durum += "\n" + String(localized: "Saha haritayla tam eşleşmedi; yer kayık olabilir. \"Zemine oturt\" ile düzelt.")
                }
            }
        case .limited(.relocalizing):
            relokalizeGoruldu = true
            durum = String(localized: "Sahayı tanıyor: ölçüm yaptığın yerde dur, telefonu yavaşça etrafa gezdir.")
        default:
            break
        }
    }

    private func yukle() {
        yuklendi = true
        guard let k = try? Depo.oku(klasor) else { durum = String(localized: "Ölçüm okunamadı."); return }
        kayit = k
        zeminKotu = BolgeKatmani.zemin(k)
        bolgeVar = !(k.bolgeler ?? []).isEmpty
        // Konsepti fotoğraf açısından zemine yansıtmak güvenilir değil (kırık "halı" görüntüsü): varsayılan kapalı.
        // Sahada gösterilen, 2 · Çiz'de çizilen bölgelerdir.
        yansitma = false
        bolgeleriKur()
        let parca = zeminiKur() + (k.bolgeler?.count ?? 0)
        var yuklenemeyen: [String] = []
        for o in k.objeler ?? [] {
            if let e = Kutuphane.varlik(o) { objeyiSahneyeKoy(e, o) } else { yuklenemeyen.append(Kutuphane.oge(o.tur)?.ad ?? o.tur) }
        }
        hazir = true
        if parca == 0 && (k.objeler ?? []).isEmpty {
            durum = String(localized: "Saha tanındı, ama gösterilecek konsept ya da obje yok.")
        } else {
            durum = String(localized: "Saha tanındı. Etrafta dolaşabilirsin.")
        }
        if !yuklenemeyen.isEmpty { durum += "\n" + String(localized: "Model yüklenemedi:") + " " + yuklenemeyen.joined(separator: ", ") }
    }

    private var zeminSurumu = 0

    /// Konsept zeminini kurar. Doku hazırlığı (obje bölgelerinin doldurulması) arka planda yapılır,
    /// ağlar hazır olunca ana kuyrukta eklenir. Dönüş: kurulacak konsept sayısı.
    @discardableResult
    private func zeminiKur() -> Int {
        zemin.children.removeAll()
        guard let k = kayit, let ag = ZeminKatmani.ag(k) else { return 0 }
        let isler: [(FotoKamerasi, URL)] = (k.konseptler ?? []).compactMap { kons in
            guard let foto = k.fotograflar?.first(where: { $0.ad == kons.foto }) else { return nil }
            return (foto.kamera, klasor.appendingPathComponent(kons.etkinDosya))
        }
        let objeListesi = k.objeler ?? [], vC = vCevir, op = Float(opaklik)
        zeminSurumu += 1
        let surum = zeminSurumu
        Task.detached { [weak self] in
            let dokular: [(FotoKamerasi, CGImage)] = isler.compactMap { kam, url in
                guard let ham = UIImage(contentsOfFile: url.path)?.cgImage else { return nil }
                return (kam, KonseptTemizleme.temiz(ham, kamera: kam, objeler: objeListesi))
            }
            await MainActor.run {
                guard let self, surum == self.zeminSurumu else { return }
                for (kam, img) in dokular {
                    if let e = try? ZeminKatmani.varlik(ag: ag, kamera: kam, doku: img, opaklik: op, vCevir: vC) { self.zemin.addChild(e) }
                }
                self.opaklikUygula()
            }
        }
        return isler.count
    }

    // MARK: - Objeleri sahada düzenleme

    private func objeyiSahneyeKoy(_ e: ModelEntity, _ o: OlcumKaydi.KayitliObje) {
        objeler.addChild(e)
        if GeceModu.lambaMi(o.tur) {
            let isik = GeceModu.lambaIsigi(boy: Float(o.boy))
            isik.isEnabled = gece
            e.addChild(isik)
        }
        if o.tur == "cesme" { cesmeler[o.id] = CesmeEfekti(kap: e, boy: o.boy) }
        e.scale = SIMD3<Float>(repeating: BuyumeGorunumu.katsayi(tur: o.tur, yil: yil))
        for g in arView.installGestures([.translation, .rotation], for: e) {
            g.addTarget(self, action: #selector(hareket(_:)))
        }
    }

    @objc private func dokun(_ g: UITapGestureRecognizer) {
        var e = arView.entity(at: g.location(in: arView))
        while let x = e, !(x.parent === objeler) { e = x.parent }
        if let kap = e, let id = Optional(kap.name), kayit?.objeler?.contains(where: { $0.id == id }) == true {
            // Çeşmeye ekrandan dokunma: el görünmese de su halkası ve titreşim.
            if let c = cesmeler[id], let isabet = arView.hitTest(g.location(in: arView)).first {
                c.ekranDokunusu(dunya: isabet.position)
            }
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
        var p = kap.position(relativeTo: kok)   // kayıt koordinatı (zemin düzeltmesinden bağımsız)
        if let z = zeminKotu { p.y = Float(z.deger(Double(p.x), Double(p.z))) }
        kap.setPosition(p, relativeTo: kok)
        let q = kap.orientation(relativeTo: kok)
        let aci = Double(2 * atan2(q.imag.y, q.real)) * 180 / .pi
        if l[i].konseptKonumu == nil { l[i].konseptKonumu = [l[i].x, l[i].y, l[i].z] } // boyalı yer sabit kalır
        l[i].x = Double(p.x); l[i].y = Double(p.y); l[i].z = Double(p.z); l[i].aci = aci
        k.objeler = l
        kayit = k
        try? Depo.kaydet(k, klasor: klasor)
    }

    /// Kütüphaneden ekranın ortasındaki zemin noktasına obje ekler.
    func ekle(tur: String, boy: Double) {
        guard var k = kayit else { return }
        let orta = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
        guard let isabet = arView.raycast(from: orta, allowing: .estimatedPlane, alignment: .horizontal).first else {
            durum = String(localized: "Ekranın ortasını zemine çevir, sonra tekrar ekle.")
            return
        }
        let w = isabet.worldTransform.columns.3
        let c = kok.convert(position: SIMD3<Float>(w.x, w.y, w.z), from: nil)
        let y = zeminKotu.map { $0.deger(Double(c.x), Double(c.z)) } ?? Double(c.y)
        let o = OlcumKaydi.KayitliObje(id: UUID().uuidString, tur: tur, x: Double(c.x), y: y, z: Double(c.z), boy: boy, konseptKonumu: [])
        guard let e = Kutuphane.varlik(o) else { durum = String(localized: "Model yüklenemedi:") + " " + tur; return }
        objeyiSahneyeKoy(e, o)
        k.objeler = (k.objeler ?? []) + [o]
        kayit = k
        try? Depo.kaydet(k, klasor: klasor)
        secili = o.id
        seciliAd = Kutuphane.oge(tur)?.ad ?? tur
    }

    func seciliyiSil() {
        guard let id = secili, var k = kayit else { return }
        objeler.children.first { $0.name == id }?.removeFromParent()
        cesmeler[id] = nil
        k.objeler = (k.objeler ?? []).filter { $0.id != id }
        kayit = k
        try? Depo.kaydet(k, klasor: klasor)
        secili = nil
        seciliAd = nil
    }

    var proje: ProjeTuru { kayit?.projeTuru ?? .bahce }

    // MARK: - Gece, büyüme, video

    private func geceUygula() {
        if gece {
            if geceModu == nil { geceModu = GeceModu(cihaz: MTLCreateSystemDefaultDevice()) }
            if let g = geceModu, g.hazir {
                arView.renderCallbacks.postProcess = { [weak g] c in g?.uygula(c) }
            } else {
                uyari = String(localized: "Gece görünümü bu cihazda açılamadı; yalnız lambalar yanar.")
            }
        } else {
            arView.renderCallbacks.postProcess = nil
        }
        for e in objeler.children { e.children.first { $0.name == "geceIsigi" }?.isEnabled = gece }
    }

    private func buyumeUygula() {
        for o in kayit?.objeler ?? [] {
            objeler.children.first { $0.name == o.id }?.scale = SIMD3<Float>(repeating: BuyumeGorunumu.katsayi(tur: o.tur, yil: yil))
        }
    }

    func kaydiBaslat() {
        secili = nil
        seciliAd = nil
        EkranKaydi.baslat { [weak self] hata in
            if let hata { self?.uyari = hata } else { self?.kayitta = true }
        }
    }

    func kaydiDurdur() {
        EkranKaydi.durdur { [weak self] url, hata in
            self?.kayitta = false
            if let url { self?.video = PaylasimDosyasi(url: url) } else { self?.uyari = hata ?? String(localized: "Video kaydedilemedi.") }
        }
    }

    private func opaklikUygula() {
        for case let m as ModelEntity in zemin.children {
            guard var mal = m.model?.materials.first as? UnlitMaterial else { continue }
            mal.blending = .transparent(opacity: .init(floatLiteral: Float(opaklik)))
            m.model?.materials = [mal]
        }
        for case let m as ModelEntity in bolgeKatmani.children {
            guard var mal = m.model?.materials.first as? PhysicallyBasedMaterial else { continue }
            mal.blending = opaklik > 0.99 ? .opaque : .transparent(opacity: .init(floatLiteral: Float(opaklik)))
            m.model?.materials = [mal]
        }
    }

    private func gorunurlukUygula() {
        zemin.isEnabled = konseptGorunur && yansitma
        bolgeKatmani.isEnabled = konseptGorunur
        objeler.isEnabled = konseptGorunur
    }

    // MARK: - Tasarım bölgeleri

    private var bolgeSurumu = 0

    /// Bölgeleri gerçek ölçekte döşer (doku üretimi arka planda).
    func bolgeleriKur() {
        guard let k = kayit else { return }
        bolgeSurumu += 1
        let surum = bolgeSurumu
        Task.detached { [weak self] in
            let parcalar = BolgeKatmani.parcalar(k)
            await MainActor.run {
                guard let self, surum == self.bolgeSurumu else { return }
                self.bolgeKatmani.children.removeAll()
                for p in parcalar { if let e = BolgeKatmani.varlik(p) { self.bolgeKatmani.addChild(e) } }
                self.opaklikUygula()
            }
        }
    }

    func bolgeCizimBaslat() {
        bolgeCizim = []
        secili = nil; seciliAd = nil
        durum = String(localized: "Bölge çiz: ekranın ortasını köşeye getir, \"Köşe ekle\"ye bas.")
    }

    func bolgeKoseEkle() {
        guard var l = bolgeCizim else { return }
        let orta = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
        guard let i = arView.raycast(from: orta, allowing: .estimatedPlane, alignment: .horizontal).first else {
            durum = String(localized: "Zemin bulunamadı; telefonu zemine doğru eğ.")
            return
        }
        let w = i.worldTransform.columns.3
        var p = kok.convert(position: SIMD3<Float>(w.x, w.y, w.z), from: nil)
        if let z = zeminKotu { p.y = Float(z.deger(Double(p.x), Double(p.z))) }
        l.append(p)
        bolgeCizim = l
        cizimiGoster()
    }

    func bolgeGeriAl() {
        guard var l = bolgeCizim, !l.isEmpty else { return }
        l.removeLast()
        bolgeCizim = l
        cizimiGoster()
    }

    func bolgeCizimIptal() {
        bolgeCizim = nil
        cizimKatmani.children.removeAll()
    }

    func bolgeBitir(malzeme: String) {
        guard let l = bolgeCizim, l.count >= 3, var k = kayit else { return }
        let b = OlcumKaydi.KayitliBolge(id: UUID().uuidString, malzeme: malzeme, noktalar: l.map { [Double($0.x), Double($0.z)] })
        k.bolgeler = (k.bolgeler ?? []) + [b]
        kayit = k
        try? Depo.kaydet(k, klasor: klasor)
        bolgeCizimIptal()
        bolgeVar = true
        bolgeleriKur()
        durum = String(localized: "Bölge eklendi. Ebat, renk ve bordürü Tasarım ekranından değiştirebilirsin.")
    }

    private func cizimiGoster() {
        cizimKatmani.children.removeAll()
        guard let l = bolgeCizim else { return }
        for (i, p) in l.enumerated() {
            let k = ARAraclari.kure(.systemOrange, yaricap: 0.03)
            k.position = p + [0, 0.02, 0]
            cizimKatmani.addChild(k)
            if i > 0 { cizimKatmani.addChild(ARAraclari.cizgi(l[i - 1] + [0, 0.02, 0], p + [0, 0.02, 0], renk: .systemOrange)) }
        }
        if l.count >= 3 { cizimKatmani.addChild(ARAraclari.cizgi(l.last! + [0, 0.02, 0], l[0] + [0, 0.02, 0], renk: .systemYellow)) }
    }

    // MARK: - Fotoğraf noktası (önce / sonra)

    var konseptliFotolar: [String] { (kayit?.konseptler ?? []).map(\.foto) }

    func fotoNoktasiAc(_ ad: String?) {
        fotoNoktasi = ad
        fotoIsareti.children.removeAll()
        fotoHizali = false
        guard let ad, let k = kayit, let f = k.fotograflar?.first(where: { $0.ad == ad }),
              let kons = k.konseptler?.first(where: { $0.foto == ad }) else { fotoKonsept = nil; return }
        fotoKonsept = UIImage(contentsOfFile: klasor.appendingPathComponent(kons.etkinDosya).path)
        // Fotoğrafın çekildiği yere yeşil direk
        let x = Float(f.kameraDunya[12]), zz = Float(f.kameraDunya[14])
        let y = zeminKotu.map { Float($0.deger(Double(x), Double(zz))) } ?? Float(f.kameraDunya[13]) - 1.4
        let direk = ModelEntity(mesh: .generateBox(size: [0.04, 1.2, 0.04]), materials: [UnlitMaterial(color: .systemGreen)])
        direk.position = [x, y + 0.6, zz]
        let halka = ModelEntity(mesh: .generateBox(size: [0.6, 0.01, 0.6], cornerRadius: 0.004), materials: [UnlitMaterial(color: UIColor.systemGreen.withAlphaComponent(0.5))])
        halka.position = [x, y + 0.01, zz]
        fotoIsareti.addChild(direk)
        fotoIsareti.addChild(halka)
    }

    private var sonRehber = Date.distantPast

    private func fotoRehberGuncelle(_ kare: ARFrame) {
        guard Date().timeIntervalSince(sonRehber) > 0.2, let ad = fotoNoktasi, let f = kayit?.fotograflar?.first(where: { $0.ad == ad }) else { return }
        sonRehber = Date()
        let t = kare.camera.transform
        let p = kok.convert(position: SIMD3<Float>(t.columns.3.x, t.columns.3.y, t.columns.3.z), from: nil)
        let hedef = SIMD3<Float>(Float(f.kameraDunya[12]), Float(f.kameraDunya[13]), Float(f.kameraDunya[14]))
        let fark = hedef - p
        let yatay = (fark.x * fark.x + fark.z * fark.z).squareRoot()
        // Bakış yönleri (kameranın -Z ekseni), yatayda açı farkı
        let simdi = -SIMD2<Float>(t.columns.2.x, t.columns.2.z)
        let foto = -SIMD2<Float>(Float(f.kameraDunya[8]), Float(f.kameraDunya[10]))
        let aci = atan2(simdi.x * foto.y - simdi.y * foto.x, simdi.x * foto.x + simdi.y * foto.y) * 180 / .pi
        let boy = fark.y
        fotoHizali = yatay < 0.4 && abs(aci) < 12 && abs(boy) < 0.3
        if fotoHizali {
            fotoRehber = String(localized: "Fotoğraf noktasındasın: önce / sonra için kaydırıcıyı kullan.")
        } else if yatay >= 0.4 {
            fotoRehber = String(format: String(localized: "Yeşil direğe yürü: %.1f m"), yatay)
        } else if abs(aci) >= 12 {
            fotoRehber = aci > 0 ? String(localized: "Biraz sola dön") : String(localized: "Biraz sağa dön")
        } else {
            fotoRehber = boy > 0 ? String(localized: "Telefonu biraz yukarı kaldır") : String(localized: "Telefonu biraz indir")
        }
    }
}

struct SahaGosterimi: View {
    @StateObject private var m: GosterimModeli
    @Environment(\.dismiss) private var kapat
    @State private var ekleAcik = false
    @State private var bolgeMalzemeAcik = false
    @State private var fotoOpak = 0.0

    init(klasor: URL) { _m = StateObject(wrappedValue: GosterimModeli(klasor: klasor)) }

    /// Fotoğraf noktası: yön tarifi; noktaya gelince konsept görseli kaydırıcıyla açılır.
    private var fotoKatmani: some View {
        VStack {
            Spacer()
            VStack(spacing: 8) {
                Text(m.fotoRehber).font(.footnote.weight(.semibold)).multilineTextAlignment(.center)
                if m.fotoHizali {
                    HStack {
                        Text("Önce").font(.caption)
                        Slider(value: $fotoOpak, in: 0...1)
                        Text("Sonra").font(.caption)
                    }
                }
                HStack {
                    Button { m.kaydiBaslat() } label: { Label("Kaydet", systemImage: "record.circle").font(.footnote) }
                        .buttonStyle(.bordered)
                    Spacer()
                    Button("Çık") { m.fotoNoktasiAc(nil) }.buttonStyle(.borderedProminent)
                }
            }
            .padding(12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            .padding()
        }
    }

    /// Kayıt sırasında ekranda yalnız önce/sonra ve durdur düğmeleri kalır (videoya az şey girer).
    private var kayitKatmani: some View {
        VStack {
            Spacer()
            HStack(spacing: 16) {
                Button { m.konseptGorunur.toggle() } label: {
                    Text(m.konseptGorunur ? "Önceki hal" : "Konsept").font(.footnote.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                Button { m.kaydiDurdur() } label: { Image(systemName: "stop.circle.fill").font(.system(size: 44)).foregroundStyle(.red) }
            }
            .padding(.bottom, 24)
        }
    }

    var body: some View {
        ZStack {
            ARKap(arView: m.arView).ignoresSafeArea()
            if m.fotoHizali, let img = m.fotoKonsept {
                // Fotoğraf noktasında: konsept görseli canlı kameranın üstünde (önce / sonra)
                Image(uiImage: img).resizable().scaledToFill().ignoresSafeArea().opacity(fotoOpak).allowsHitTesting(false)
            }
            if m.hazir && !m.kayitta && m.fotoNoktasi == nil { Nisangah(bulundu: true).opacity(0.7) } // "+" ile eklenen obje buraya konur
            if m.kayitta { kayitKatmani } else if m.fotoNoktasi != nil { fotoKatmani } else {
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
                if m.hazir, let cizim = m.bolgeCizim {
                    VStack(spacing: 10) {
                        Text("Bölge çiziliyor: \(cizim.count) köşe").font(.footnote.weight(.semibold))
                        Button { m.bolgeKoseEkle() } label: {
                            Label("Köşe ekle (ekran ortası)", systemImage: "plus.viewfinder").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        HStack {
                            Button("Geri al") { m.bolgeGeriAl() }.disabled(cizim.isEmpty)
                            Spacer()
                            Button("İptal", role: .cancel) { m.bolgeCizimIptal() }
                            Spacer()
                            Button("Bitti") { bolgeMalzemeAcik = true }.bold().disabled(cizim.count < 3)
                        }
                    }
                    .padding(12)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                } else if m.hazir {
                    VStack(spacing: 8) {
                        HStack(spacing: 10) {
                            Button { m.bolgeCizimBaslat() } label: { Label("Bölge çiz", systemImage: "pencil.and.outline").font(.footnote) }
                                .buttonStyle(.bordered)
                            if !m.konseptliFotolar.isEmpty {
                                Menu {
                                    ForEach(m.konseptliFotolar, id: \.self) { f in Button(f) { fotoOpak = 0; m.fotoNoktasiAc(f) } }
                                } label: { Label("Fotoğraf noktası", systemImage: "photo.on.rectangle").font(.footnote) }
                                .buttonStyle(.bordered)
                            }
                            Spacer()
                        }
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
                            Button { m.kaydiBaslat() } label: { Image(systemName: "record.circle").foregroundStyle(.red) }
                                .buttonStyle(YuvarlakDugme())
                            Button { ekleAcik = true } label: { Image(systemName: "plus") }
                                .buttonStyle(YuvarlakDugme())
                        }
                        Picker("", selection: $m.konseptGorunur) {
                            Text("Mevcut hali").tag(false)
                            Text("Konsept").tag(true)
                        }
                        .pickerStyle(.segmented)
                        if !m.bolgeVar {
                            Text("Zemin tasarımı yok. Önce proje ekranında 2 · Çiz'de zemini ve bölgeleri çiz; burada gerçek ölçüsünde döşenir.")
                                .font(.footnote.weight(.semibold)).foregroundStyle(.orange)
                        }
                        HStack {
                            Image(systemName: "circle.lefthalf.filled")
                            Slider(value: $m.opaklik, in: 0.2...1)
                        }
                        DisclosureGroup("Görünüm: gece, büyüme") {
                            Toggle("Gece görünümü (lambalar yanar)", isOn: $m.gece).font(.footnote)
                            if !m.konseptliFotolar.isEmpty {
                                Toggle("Eski yöntem: konsepti zemine yansıt (deneysel)", isOn: $m.yansitma).font(.footnote)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.yil == 0 ? "Bitkiler: dikim günü" : "Bitkiler: \(Int(m.yil)) yıl sonra (tahmini)").font(.footnote)
                                Slider(value: $m.yil, in: 0...5, step: 1)
                            }
                        }
                        .font(.footnote)
                        DisclosureGroup("Sorun giderme") {
                            Button { m.zemineOturt() } label: {
                                Label("Zemine oturt (ekran ortasındaki zemine)", systemImage: "arrow.down.to.line")
                            }
                            .font(.footnote)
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
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { m.baslat() }
        .onDisappear { m.durdur() }
        .sheet(item: $m.video) { PaylasimSayfasi(dosya: $0.url) }
        .alert("Bilgi", isPresented: Binding(get: { m.uyari != nil }, set: { if !$0 { m.uyari = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(m.uyari ?? "") }
        .sheet(isPresented: $bolgeMalzemeAcik) {
            MalzemeSecici { malz in bolgeMalzemeAcik = false; m.bolgeBitir(malzeme: malz.id) }
        }
        .sheet(isPresented: $ekleAcik) {
            ObjeSecici(proje: m.proje) { tur, boy in m.ekle(tur: tur, boy: boy) }
        }
    }
}
