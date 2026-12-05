import ARKit
import AlanCekirdek
import Combine
import ImageIO
import RealityKit
import SwiftUI

/// Ölçüm ekranının durumu ve AR mantığı.
/// Akış (sistem tarifi, Saha 1):
///   1. Sıfır noktası (±0.00, ör. kapı eşiği) — atlanırsa ilk sınır noktası ±0.00 sayılır.
///   2. Sınır noktaları — zemine kilitli; ilk noktaya yaklaşınca şekil kendiliğinden kapanır.
///   3. Kot noktaları — kapattıktan sonra zemindeki iniş çıkışlar tek tek işaretlenir.
/// Kenarlar yatay (plan) uzunlukla gösterilir; şerit metreyle doğrulanabilir.
/// Arka planda kareler ve kamera pozları kaydedilir (sonradan ince ayar için).
final class OlcumModeli: NSObject, ObservableObject, ARSessionDelegate {
    enum Asama { case sifir, sinir, kot }

    struct Etiket: Identifiable {
        let id: String
        let konum: CGPoint
        let metin: String
        let kot: Bool
    }

    struct Kenar: Identifiable {
        let id: Int
        let ad: String
        let yatay: Double
    }

    @Published private(set) var asama: Asama = .sifir
    @Published private(set) var sifir: SIMD3<Float>?
    @Published private(set) var noktalar: [SIMD3<Float>] = []
    @Published private(set) var kotNoktalari: [SIMD3<Float>] = []
    @Published private(set) var kapali = false
    @Published var zeminKilidi = true
    @Published var seritOlculeri: [Int: Double] = [:] // kenar sırası → şerit metre (m)

    @Published private(set) var nisanVar = false
    @Published private(set) var engelVar = false
    @Published private(set) var kapanacak = false
    @Published private(set) var canliMesafe: Double?
    @Published private(set) var canliKot: Double?
    @Published private(set) var etiketler: [Etiket] = []
    @Published private(set) var kareSayisi = 0
    @Published private(set) var takipMesaji: String?
    @Published private(set) var fotograflar: [OlcumKaydi.KayitliFoto] = []
    @Published private(set) var flas = false
    @Published private(set) var yapisma: Yapisma.Tur = .yok
    @Published private(set) var zeminAlcaliyor = false
    @Published var yapismaAcik = true
    @Published private(set) var bulutSayisi = 0
    /// Şeritle ölçek düzeltmesi; ham koordinatlara dokunmaz, çıktılarda uygulanır.
    @Published var olcekKatsayisi: Double = 1

    // Otomatik kot için zemin noktası bulutu: 5 cm'lik vokseller (her vokselde ilk nokta).
    private var bulut = [Int64: SIMD3<Float>]()
    private var sonBulut: TimeInterval = 0
    private let enFazlaBulut = 400_000
    private var taslakAdi = "Taslak (kaydedilmedi)"

    let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
    private let kok = AnchorEntity(world: .zero)
    private let cizimler = Entity()
    private let nisanKure = ARAraclari.kure(.white, yaricap: 0.006)
    private let canliCizgi = ARAraclari.cizgi(.zero, .zero, renk: .white)
    private var nisan: SIMD3<Float>?
    private var guncelleme: Cancellable?
    private var sonEtiket: TimeInterval = 0
    private(set) var kaydedici: Kaydedici?
    private var klasor: URL?

    private let vurgu = UIColor(red: 0.24, green: 0.81, blue: 0.49, alpha: 1)
    private let sifirRengi = UIColor.systemYellow
    private let kotRengi = UIColor.systemCyan

    func baslat() {
        let k = Depo.yeniKlasor()
        klasor = k
        kaydedici = Kaydedici(klasor: k)
        arView.session.delegate = self
        ARAraclari.oturumuBaslat(arView)
        arView.scene.addAnchor(kok)
        kok.addChild(cizimler)
        kok.addChild(nisanKure)
        kok.addChild(canliCizgi)
        guncelleme = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] _ in self?.kareGuncelle() }
    }

    func durdur() {
        guncelleme?.cancel()
        arView.session.pause()
        kaydedici?.bitir()
    }

    // MARK: - Hesaplanan değerler

    /// ±0.00 yüksekliği: sıfır noktası, yoksa ilk sınır noktası.
    var sifirY: Double? { (sifir ?? noktalar.first).map { Double($0.y) } }
    /// Kilitli zemin yüksekliği: ilk sınır noktası.
    private var zeminY: Float? { noktalar.first?.y }

    var noktalarCift: [Nokta] { noktalar.map(nokta) }
    var yatayCevre: Double { Olcum.yatayCevre(noktalarCift, kapali: kapali) }
    var yatayAlan: Double? { kapali ? Olcum.yatayAlan(noktalarCift) : nil }
    var yuzeyAlan: Double? { kapali ? Olcum.alan(noktalarCift) : nil }

    /// Kot aralığı (en düşük, en yüksek) — sınır ve kot noktalarının hepsi.
    var kotAraligi: (Double, Double)? {
        guard let s = sifirY else { return nil }
        let k = (noktalar + kotNoktalari).map { Zemin.kot(nokta($0), sifirY: s) }
        guard let a = k.min(), let b = k.max() else { return nil }
        return (a, b)
    }

    var kenarlar: [Kenar] {
        let p = noktalarCift
        guard p.count >= 2 else { return [] }
        var k: [Kenar] = []
        for i in 1..<p.count { k.append(Kenar(id: i - 1, ad: "P\(i)–P\(i + 1)", yatay: Olcum.yatayMesafe(p[i - 1], p[i]) * olcekKatsayisi)) }
        if kapali { k.append(Kenar(id: p.count - 1, ad: "P\(p.count)–P1", yatay: Olcum.yatayMesafe(p[p.count - 1], p[0]) * olcekKatsayisi)) }
        return k
    }

    /// Girilen şerit ölçülerinden ölçek düzeltmesi önerisi (ham, düzeltmesiz kenarlarla hesaplanır).
    var olcekOnerisi: OlcekDuzeltme.Sonuc? {
        let girilen = kenarlar.compactMap { k in seritOlculeri[k.id].map { (k.yatay / olcekKatsayisi, $0) } }
        return OlcekDuzeltme.hesapla(olculen: girilen.map(\.0), serit: girilen.map(\.1))
    }

    func dogrulama(_ k: Kenar) -> Dogrulama? {
        seritOlculeri[k.id].map { Dogrulama(olculen: k.yatay, serit: $0) }
    }

    /// Ana düğmenin yazısı.
    var anaEylemMetni: String {
        switch asama {
        case .sifir: return String(localized: "Sıfır noktası (±0.00)")
        case .sinir: return kapanacak ? String(localized: "Şekli kapat") : String(localized: "Nokta ekle")
        case .kot: return String(localized: "Kot noktası ekle")
        }
    }

    var yonerge: String {
        switch asama {
        case .sifir: return String(localized: "Sıfır noktasını işaretle: kapı eşiği ya da sabit bir nokta (rögar kapağı, bahçe kapısı). Yoksa \"Atla\".")
        case .sinir:
            if noktalar.isEmpty { return String(localized: "Sınırın ilk köşesini işaretle (zemine).") }
            return kapanacak ? String(localized: "İlk noktaya geldin: bas, şekil kapansın.") : String(localized: "Sonraki köşeye git. Kapatmak için ilk noktaya dön.")
        case .kot: return String(localized: "Zeminin inip çıktığı yerleri işaretle (çukur, tümsek, basamak, rögar).")
        }
    }

    // MARK: - Kullanıcı eylemleri

    func anaEylem() {
        guard let p = nisan else { return }
        switch asama {
        case .sifir:
            sifir = p
            asama = .sinir
        case .sinir:
            if kapanacak { kapat(); return }
            noktalar.append(p)
        case .kot:
            kotNoktalari.append(p)
        }
        yenidenCiz()
        taslakKaydet()
    }

    func sifiriAtla() {
        guard asama == .sifir else { return }
        sifir = nil
        asama = .sinir
        yenidenCiz()
    }

    func kapat() {
        guard noktalar.count >= 3, !kapali else { return }
        kapali = true
        asama = .kot
        yenidenCiz()
        taslakKaydet()
    }

    func geriAl() {
        switch asama {
        case .kot:
            if !kotNoktalari.isEmpty { kotNoktalari.removeLast() } else { kapali = false; asama = .sinir; seritOlculeri[noktalar.count - 1] = nil }
        case .sinir:
            if !noktalar.isEmpty {
                noktalar.removeLast()
                seritOlculeri[noktalar.count] = nil
            } else { sifir = nil; asama = .sifir }
        case .sifir:
            break
        }
        yenidenCiz()
        taslakKaydet()
    }

    /// Konumu ve açısı kayıtlı fotoğraf çeker (konsept için ChatGPT'ye bu fotoğraflar gider).
    func fotoCek() {
        guard let klasor, let frame = arView.session.currentFrame, case .normal = frame.camera.trackingState else { return }
        let ad = "F\(fotograflar.count + 1)"
        let dosya = "fotograflar/\(ad).jpg"
        let t = frame.camera.transform, k = frame.camera.intrinsics, boyut = frame.camera.imageResolution
        let kd = [t.columns.0, t.columns.1, t.columns.2, t.columns.3].flatMap { [$0.x, $0.y, $0.z, $0.w] }.map(Double.init)
        let donus = FotoKamerasi.donusBul(dunya: kd) // telefon nasıl tutulduysa fotoğraf o yönde dik çevrilir
        let foto = OlcumKaydi.KayitliFoto(
            ad: ad, dosya: dosya,
            kameraDunya: kd,
            ic: [k.columns.0, k.columns.1, k.columns.2].flatMap { [$0.x, $0.y, $0.z] }.map(Double.init),
            genislik: Double(boyut.width), yukseklik: Double(boyut.height), donus: donus)
        let yon: CGImagePropertyOrientation = donus == 0 ? .up : donus == 180 ? .down : donus == 270 ? .left : .right
        let goruntu = CIImage(cvPixelBuffer: frame.capturedImage).oriented(yon)
        let hedef = klasor.appendingPathComponent(dosya)
        DispatchQueue.global(qos: .userInitiated).async {
            try? FileManager.default.createDirectory(at: hedef.deletingLastPathComponent(), withIntermediateDirectories: true)
            let ci = CIContext()
            if let renk = CGColorSpace(name: CGColorSpace.sRGB),
               let veri = ci.jpegRepresentation(of: goruntu, colorSpace: renk, options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.92]) {
                try? veri.write(to: hedef)
            }
        }
        fotograflar.append(foto)
        taslakKaydet()
        flas = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.flas = false }
    }

    /// Dünya haritasını kaydeder (sahaya dönünce konsept aynı yere otursun). Bitince `tamam` ana iş parçacığında çağrılır.
    func haritayiKaydet(tamam: @escaping (Bool) -> Void) {
        guard let klasor else { tamam(false); return }
        arView.session.getCurrentWorldMap { harita, _ in
            var oldu = false
            if let harita { oldu = (try? Depo.haritaYaz(harita, klasor: klasor)) != nil }
            DispatchQueue.main.async { tamam(oldu) }
        }
    }

    /// Ölçümü kaydeder; kayıt klasörünü döndürür.
    @discardableResult
    func kaydet(ad: String, taslak: Bool = false) throws -> URL? {
        guard let klasor else { return nil }
        if !taslak { kaydedici?.bitir() }
        let p = noktalarCift
        let s = sifirY ?? 0
        func kayitli(_ ad: String, _ v: SIMD3<Float>) -> OlcumKaydi.KayitliNokta {
            let n = nokta(v)
            return .init(ad: ad, x: n.x, y: n.y, z: n.z, kot: Zemin.kot(n, sifirY: s))
        }
        let kayit = OlcumKaydi(
            ad: ad,
            tarih: Date(),
            noktalar: noktalar.enumerated().map { kayitli("P\($0.offset + 1)", $0.element) },
            kapali: kapali,
            cevreM: Olcum.cevre(p, kapali: kapali),
            alanM2: yuzeyAlan,
            yatayAlanM2: yatayAlan,
            kareSayisi: kaydedici?.sayi ?? 0,
            cihaz: UIDevice.current.model + " " + UIDevice.current.systemVersion,
            yatayCevreM: yatayCevre,
            sifir: sifir.map { kayitli("±0.00", $0) },
            zeminKilidi: zeminKilidi,
            kotNoktalari: kotNoktalari.enumerated().map { kayitli("K\($0.offset + 1)", $0.element) },
            kenarlar: kenarlar.map { k in
                let d = dogrulama(k)
                return .init(ad: k.ad, yatayM: k.yatay, seritM: seritOlculeri[k.id], durum: d.map(OlcumKaydi.durumMetni))
            },
            fotograflar: fotograflar,
            otoKotlar: taslak ? nil : otomatikKotlar().map { [$0.x, $0.y, $0.z] },
            olcekKatsayisi: olcekKatsayisi == 1 ? nil : olcekKatsayisi
        )
        try Depo.kaydet(kayit, klasor: klasor)
        return klasor
    }

    /// Çökme ya da kapanmaya karşı: her değişiklikte ölçüm "taslak" olarak diske yazılır.
    private func taslakKaydet() {
        guard !noktalar.isEmpty || sifir != nil || !fotograflar.isEmpty else { return }
        _ = try? kaydet(ad: taslakAdi, taslak: true)
    }

    /// Bulut + elle ölçülen zeminden otomatik kot ızgarası.
    func otomatikKotlar() -> [Nokta] {
        guard kapali else { return [] }
        let elle = noktalarCift + kotNoktalari.map(nokta)
        return KotIzgarasi.olustur(bulut: bulut.values.map(nokta), sinir: noktalarCift, elle: elle)
    }

    // MARK: - Çizim

    private func yenidenCiz() {
        cizimler.children.removeAll()
        if let s = sifir {
            let k = ARAraclari.kure(sifirRengi, yaricap: 0.015)
            k.position = s
            cizimler.addChild(k)
        }
        for p in noktalar {
            let k = ARAraclari.kure(vurgu)
            k.position = p
            cizimler.addChild(k)
        }
        for (a, b) in zip(noktalar, noktalar.dropFirst()) { cizimler.addChild(ARAraclari.cizgi(a, b, renk: vurgu)) }
        if kapali, let ilk = noktalar.first, let son = noktalar.last { cizimler.addChild(ARAraclari.cizgi(son, ilk, renk: vurgu)) }
        for p in kotNoktalari {
            let k = ARAraclari.kure(kotRengi, yaricap: 0.01)
            k.position = p
            cizimler.addChild(k)
        }
    }

    // MARK: - Her karede

    private func kareGuncelle() {
        nisanBul()
        if let n = nisan {
            nisanKure.isEnabled = true
            nisanKure.position = n
        } else {
            nisanKure.isEnabled = false
        }
        if asama == .sinir, let son = noktalar.last, let n = nisan {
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
        canliMesafe = (asama == .sinir && noktalar.last != nil && nisan != nil) ? Olcum.yatayMesafe(nokta(noktalar.last!), nokta(nisan!)) : nil
        if let n = nisan, let s = sifirY ?? (asama == .sifir ? nil : Double(n.y)) {
            canliKot = Zemin.kot(nokta(n), sifirY: s)
        } else {
            canliKot = nil
        }
        kareSayisi = kaydedici?.sayi ?? 0

        var yeni: [Etiket] = []
        var parcalar: [(SIMD3<Float>, SIMD3<Float>)] = zip(noktalar, noktalar.dropFirst()).map { ($0, $1) }
        if kapali, let ilk = noktalar.first, let son = noktalar.last { parcalar.append((son, ilk)) }
        for (i, (a, b)) in parcalar.enumerated() {
            if let ekran = arView.project((a + b) / 2) {
                yeni.append(Etiket(id: "k\(i)", konum: ekran, metin: Bicim.metre(Olcum.yatayMesafe(nokta(a), nokta(b))), kot: false))
            }
        }
        if let s = sifirY {
            if let z = sifir, let ekran = arView.project(z) {
                yeni.append(Etiket(id: "s", konum: CGPoint(x: ekran.x, y: ekran.y - 22), metin: "±0.00", kot: true))
            }
            for (i, p) in kotNoktalari.enumerated() {
                if let ekran = arView.project(p) {
                    yeni.append(Etiket(id: "q\(i)", konum: CGPoint(x: ekran.x, y: ekran.y - 22), metin: Zemin.kotMetni(Zemin.kot(nokta(p), sifirY: s)), kot: true))
                }
            }
        }
        etiketler = yeni
    }

    /// Nişangâhın düştüğü nokta, aşamaya ve zemin kilidine göre.
    private func nisanBul() {
        var yeniEngel = false
        var yeniKapanacak = false
        var yeniYapisma: Yapisma.Tur = .yok
        var yeniAlcalma = false
        switch asama {
        case .sifir:
            nisan = ARAraclari.ortadanIsin(arView) // eşik basamak olabilir: her yüzey
        case .sinir:
            if zeminKilidi, let zy = zeminY, let isin = ARAraclari.kameraIsini(arView) {
                // Kilitli zemin: ışın ilk noktanın yüksekliğindeki yatay düzleme indirilir.
                nisan = Zemin.zemineIndir(baslangic: nokta(isin.baslangic), yon: nokta(isin.yon), zeminY: Double(zy))
                    .map { SIMD3<Float>(Float($0.x), Float($0.y), Float($0.z)) }
                if let ham = ARAraclari.ortadanIsin(arView), let n = nisan,
                   simd_distance(isin.baslangic, ham) < simd_distance(isin.baslangic, n),
                   Double(ham.y - zy) > Zemin.engelEsigi {
                    yeniEngel = true // nişangâh zemine değil önündeki bir şeye (duvar, mobilya) ya da yükselen zemine bakıyor
                }
                // Zemin kilit düzleminden aşağıdaysa (çukur, eğim aşağı) gerçek yüzey kullanılır: zeminin altında engel olamaz.
                if let yatay = ARAraclari.ortadanIsin(arView, hizalama: .horizontal), Double(zy - yatay.y) > Zemin.esikAlcalma {
                    nisan = yatay
                    yeniAlcalma = true
                }
            } else {
                // Eğimli arazi: önce yatay yüzey, yoksa (eğimde) herhangi bir yüzey.
                nisan = ARAraclari.ortadanIsin(arView, hizalama: .horizontal) ?? ARAraclari.ortadanIsin(arView)
            }
            if let n = nisan, Zemin.kapanmayaYakin(nokta(n), noktalar: noktalarCift) {
                yeniKapanacak = true
                nisan = noktalar.first // mıknatıs: ilk noktaya yapışır
            } else if yapismaAcik, let n = nisan {
                // Duvar / bordür dibine ve köşesine yapışma (algılanan dikey yüzeylerden, yalnızca yüzeyin kendi
                // genişliği içinde: duvarın hayali uzantısı bahçeye çekmesin).
                let duzlemler = (arView.session.currentFrame?.anchors ?? []).compactMap { a -> Yapisma.DikeyDuzlem? in
                    guard let d = a as? ARPlaneAnchor, d.alignment == .vertical else { return nil }
                    let t = d.transform
                    let yerel = simd_inverse(t) * SIMD4<Float>(n.x, n.y, n.z, 1)
                    let e = d.planeExtent
                    let c = cos(-e.rotationOnYAxis), s = sin(-e.rotationOnYAxis)
                    let lx = (yerel.x - d.center.x) * c + (yerel.z - d.center.z) * s
                    guard abs(lx) <= e.width / 2 + 0.3 else { return nil }
                    let merkez = t * SIMD4<Float>(d.center.x, d.center.y, d.center.z, 1)
                    return Yapisma.DikeyDuzlem(nokta: Nokta(Double(merkez.x), Double(merkez.y), Double(merkez.z)),
                                               normal: Nokta(Double(t.columns.1.x), Double(t.columns.1.y), Double(t.columns.1.z)))
                }
                let (y, tur) = Yapisma.yapistir(nokta(n), duzlemler: duzlemler)
                nisan = SIMD3<Float>(Float(y.x), Float(y.y), Float(y.z))
                yeniYapisma = tur
            }
        case .kot:
            nisan = ARAraclari.ortadanIsin(arView, hizalama: .horizontal) ?? ARAraclari.ortadanIsin(arView)
        }
        if engelVar != yeniEngel { DispatchQueue.main.async { self.engelVar = yeniEngel } }
        if kapanacak != yeniKapanacak { DispatchQueue.main.async { self.kapanacak = yeniKapanacak } }
        if yapisma != yeniYapisma { DispatchQueue.main.async { self.yapisma = yeniYapisma } }
        if zeminAlcaliyor != yeniAlcalma { DispatchQueue.main.async { self.zeminAlcaliyor = yeniAlcalma } }
    }

    // MARK: - ARSessionDelegate

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        kaydedici?.degerlendir(frame)
        bulutTopla(frame)
    }

    /// Yürürken zemin noktası toplar (otomatik kot için). 5 cm voksel, sınırlı bellek.
    private func bulutTopla(_ frame: ARFrame) {
        guard case .normal = frame.camera.trackingState, frame.timestamp - sonBulut >= 0.25,
              bulut.count < enFazlaBulut, let noktalar = frame.rawFeaturePoints?.points else { return }
        sonBulut = frame.timestamp
        for p in noktalar {
            let k = (Int64((p.x / 0.05).rounded(.down)) & 0x1FFFFF) << 42
                  | (Int64((p.y / 0.05).rounded(.down)) & 0x1FFFFF) << 21
                  | (Int64((p.z / 0.05).rounded(.down)) & 0x1FFFFF)
            if bulut[k] == nil { bulut[k] = p }
        }
        if bulut.count / 500 != bulutSayisi / 500 { bulutSayisi = bulut.count }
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
