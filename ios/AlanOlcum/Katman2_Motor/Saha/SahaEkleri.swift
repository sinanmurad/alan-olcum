import AlanCekirdek
import ARKit
import AVFoundation
import Combine
import Metal
import RealityKit
import ReplayKit
import UIKit
import Vision

// Saha gösterimine eklenen, varsayılanı kapalı görünüm katmanları: gece, büyüme, ekran kaydı, çeşme.
// Hiçbiri kayda yazmaz; yalnız görüntüyü değiştirir.

// MARK: - Gece görünümü

/// RealityKit son işlemesi: gerçek dünya karartılır, sanal bahçe ve lamba ışıkları öne çıkar (Gece.metal).
final class GeceModu {
    private var boru: MTLComputePipelineState?
    private(set) var hazir = false

    init(cihaz: MTLDevice?) {
        // Gölgelendirici çalışırken derlenir (derleme makinesinde Metal araç zinciri gerekmez).
        guard let cihaz, let kitaplik = try? cihaz.makeLibrary(source: Self.kaynak, options: nil), let f = kitaplik.makeFunction(name: "geceFiltresi"),
              let b = try? cihaz.makeComputePipelineState(function: f) else { return }
        boru = b
        hazir = true
    }

    static let kaynak = #"""
#include <metal_stdlib>
using namespace metal;

// Gece görünümü: kameradan gelen gerçek dünya (sanal içerik olmayan pikseller) karartılıp maviye çekilir;
// sanal bahçe (zemin, bitkiler, lambalar) hafif kararır, lambaların ışığı öne çıkar.
// Derinlik 0 ya da 1: o pikselde sanal içerik yok (RealityKit ters-Z; iki kural da kapsanır).
kernel void geceFiltresi(texture2d<float, access::read> renk [[texture(0)]],
                         texture2d<float, access::read> derinlik [[texture(1)]],
                         texture2d<float, access::write> hedef [[texture(2)]],
                         constant float &guc [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= hedef.get_width() || gid.y >= hedef.get_height()) return;
    float4 c = renk.read(gid);
    uint2 dg = uint2(min(gid.x * derinlik.get_width() / hedef.get_width(), derinlik.get_width() - 1),
                     min(gid.y * derinlik.get_height() / hedef.get_height(), derinlik.get_height() - 1));
    float d = derinlik.read(dg).r;
    bool sanal = d > 0.000001 && d < 0.999999;
    float parlak = dot(c.rgb, float3(0.299, 0.587, 0.114));
    float3 gece = mix(float3(parlak), c.rgb, 0.35) * float3(0.16, 0.19, 0.30);
    float3 sonuc = sanal ? c.rgb * 0.75 : gece;
    hedef.write(float4(mix(c.rgb, sonuc, guc), 1.0), gid);
}
"""#

    func uygula(_ c: ARView.PostProcessContext) {
        guard let boru, let kodlayici = c.commandBuffer.makeComputeCommandEncoder() else {
            // Filtre kurulamadıysa görüntüyü olduğu gibi aktar (siyah ekran olmasın).
            if let b = c.commandBuffer.makeBlitCommandEncoder() { b.copy(from: c.sourceColorTexture, to: c.targetColorTexture); b.endEncoding() }
            return
        }
        var guc: Float = 1
        kodlayici.setComputePipelineState(boru)
        kodlayici.setTexture(c.sourceColorTexture, index: 0)
        kodlayici.setTexture(c.sourceDepthTexture, index: 1)
        kodlayici.setTexture(c.targetColorTexture, index: 2)
        kodlayici.setBytes(&guc, length: MemoryLayout<Float>.size, index: 0)
        let w = boru.threadExecutionWidth, h = max(1, boru.maxTotalThreadsPerThreadgroup / w)
        let grup = MTLSize(width: w, height: h, depth: 1)
        let izgara = MTLSize(width: (c.targetColorTexture.width + w - 1) / w, height: (c.targetColorTexture.height + h - 1) / h, depth: 1)
        kodlayici.dispatchThreadgroups(izgara, threadsPerThreadgroup: grup)
        kodlayici.endEncoding()
    }

    /// Lamba objesine ışık ve parlayan ampul ekler (gece açıkken görünür).
    static func lambaIsigi(boy: Float) -> Entity {
        let kap = Entity()
        kap.name = "geceIsigi"
        let isik = PointLight()
        isik.light.color = UIColor(red: 1, green: 0.85, blue: 0.6, alpha: 1)
        isik.light.intensity = 9000
        isik.light.attenuationRadius = 6
        isik.position = [0, boy * 0.92, 0]
        kap.addChild(isik)
        var m = UnlitMaterial(color: UIColor(red: 1, green: 0.9, blue: 0.65, alpha: 1))
        m.blending = .transparent(opacity: 0.9)
        let ampul = ModelEntity(mesh: .generateSphere(radius: max(0.04, boy * 0.03)), materials: [m])
        ampul.position = [0, boy * 0.92, 0]
        kap.addChild(ampul)
        var hale = UnlitMaterial(color: UIColor(red: 1, green: 0.85, blue: 0.5, alpha: 1))
        hale.blending = .transparent(opacity: 0.18)
        let h = ModelEntity(mesh: .generateSphere(radius: max(0.12, boy * 0.09)), materials: [hale])
        h.position = [0, boy * 0.92, 0]
        kap.addChild(h)
        kap.isEnabled = false
        return kap
    }

    static func lambaMi(_ tur: String) -> Bool { tur.hasPrefix("ph_lamba") || tur.hasPrefix("aydinlatma") }
}

// MARK: - Büyüme

enum BuyumeGorunumu {
    /// Gruba göre yıllık artış ve üst sınır (dikimdeki boya göre; görsel tahmin).
    static func katsayi(tur: String, yil: Double) -> Float {
        let grup = Kutuphane.oge(tur)?.grup
        if grup == String(localized: "Ağaç") { return Float(Buyume.katsayi(yillikArtis: 0.18, enFazla: 2.2, yil: yil)) }
        if grup == String(localized: "Bitki") { return Float(Buyume.katsayi(yillikArtis: 0.25, enFazla: 2.0, yil: yil)) }
        return 1
    }
}

// MARK: - Ekran kaydı (önce / sonra videosu)

final class EkranKaydi {
    static func baslat(_ bitti: @escaping (String?) -> Void) {
        let k = RPScreenRecorder.shared()
        guard k.isAvailable else { bitti(String(localized: "Ekran kaydı bu cihazda kullanılamıyor.")); return }
        k.isMicrophoneEnabled = false
        k.startRecording { hata in DispatchQueue.main.async { bitti(hata?.localizedDescription) } }
    }

    static func durdur(_ bitti: @escaping (URL?, String?) -> Void) {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Bahce tasarim \(f.string(from: Date())).mp4")
        try? FileManager.default.removeItem(at: url)
        RPScreenRecorder.shared().stopRecording(withOutput: url) { hata in
            DispatchQueue.main.async { hata == nil ? bitti(url, nil) : bitti(nil, hata?.localizedDescription) }
        }
    }
}

// MARK: - Çeşme: akan su, ses, dokununca halka + titreşim

final class CesmeEfekti {
    let kap: Entity
    private let s: Float            // model ölçeği (çeşme modeli 1.05 m boyunda üretildi)
    private var damlalar: [(e: ModelEntity, faz: Float, aci: Float, tur: Int)] = []
    private var halkalar: [(e: ModelEntity, yas: Float)] = []
    private var zaman: Float = 0
    private var sonDokunma = Date.distantPast
    private static var halkaDokusu: TextureResource?
    private var damlaSesi: AudioFileResource?

    init(kap: Entity, boy: Double) {
        self.kap = kap
        s = Float(boy) / 1.05
        let su = Entity()
        su.name = "akanSu"
        kap.addChild(su)
        var m = UnlitMaterial(color: UIColor(red: 0.75, green: 0.88, blue: 1, alpha: 1))
        m.blending = .transparent(opacity: 0.55)
        let kure = MeshResource.generateSphere(radius: 0.012 * s)
        for i in 0..<64 {
            let e = ModelEntity(mesh: kure, materials: [m])
            su.addChild(e)
            damlalar.append((e, Float(i % 16) / 16, Float(i) * 2.399, i < 24 ? 0 : 1)) // 0: fıskiye, 1: taşma
        }
        // Sessiz anahtarı açık olsa da su sesi duyulsun; müzik vb. ile karışabilir.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        if let ses = try? AudioFileResource.load(named: "su.wav", inputMode: .spatial, loadingStrategy: .preload, shouldLoop: true) {
            kap.playAudio(ses)
        }
        damlaSesi = try? AudioFileResource.load(named: "damla.wav", inputMode: .spatial, loadingStrategy: .preload, shouldLoop: false)
    }

    func guncelle(_ dt: Float) {
        zaman += dt
        for d in damlalar {
            let t = (d.faz + zaman * (d.tur == 0 ? 0.9 : 1.3)).truncatingRemainder(dividingBy: 1)
            var p: SIMD3<Float>
            if d.tur == 0 {
                // fıskiye: borudan yukarı fışkırır, üst çanağa düşer
                let r = 0.16 * t
                let y = 1.05 + 0.6 * t - 0.75 * t * t
                p = [r * cos(d.aci), y, r * sin(d.aci)]
            } else {
                // taşma: üst çanağın ağzından alt çanağa perde gibi düşer
                let y = 0.97 - 0.52 * t * t
                let r = 0.29 + 0.05 * t
                p = [r * cos(d.aci), y, r * sin(d.aci)]
            }
            d.e.position = p * s
        }
        for i in halkalar.indices.reversed() {
            halkalar[i].yas += dt
            let y = halkalar[i].yas
            if y > 1.2 { halkalar[i].e.removeFromParent(); halkalar.remove(at: i); continue }
            halkalar[i].e.scale = SIMD3<Float>(repeating: 0.2 + y * 1.4)
            if var m = halkalar[i].e.model?.materials.first as? UnlitMaterial {
                m.blending = .transparent(opacity: .init(floatLiteral: max(0, 0.8 * (1 - y / 1.2))))
                halkalar[i].e.model?.materials = [m]
            }
        }
    }

    /// Dünya noktası suyun içinde mi (el payı dahil)? İçindeyse su yüzeyindeki yerel nokta.
    func suNoktasi(_ dunya: SIMD3<Float>, pay: Float = 0.1) -> SIMD3<Float>? {
        let p = kap.convert(position: dunya, from: nil)  // kabın yerelinde (ölçek s modelde, kapta değil)
        let r = (p.x * p.x + p.z * p.z).squareRoot()
        if r < 0.6 * s + pay * 0.5, abs(p.y - 0.45 * s) < 0.12 + pay { return [p.x, 0.455 * s, p.z] }
        if r < 0.27 * s + pay * 0.5, abs(p.y - 0.95 * s) < 0.10 + pay { return [p.x, 0.955 * s, p.z] }
        if r < 0.2 * s + pay * 0.5, p.y > 0.95 * s, p.y < 1.25 * s { return [p.x, 0.955 * s, p.z] }
        return nil
    }

    /// Ekrandan çeşmeye dokunuş (çarpışma kutusundaki nokta) → alt çanaktaki su yüzeyinde bir nokta.
    func ekranDokunusu(dunya: SIMD3<Float>) {
        var p = kap.convert(position: dunya, from: nil)
        let r = (p.x * p.x + p.z * p.z).squareRoot()
        if r > 0.5 * s { let k = 0.5 * s / r; p.x *= k; p.z *= k }
        dokun(yerel: [p.x, 0.455 * s, p.z])
    }

    /// Dokunma: halka, şıpırtı, titreşim (yarım saniyede bir).
    @discardableResult
    func dokun(yerel p: SIMD3<Float>) -> Bool {
        guard Date().timeIntervalSince(sonDokunma) > 0.5 else { return false }
        sonDokunma = Date()
        if Self.halkaDokusu == nil { Self.halkaDokusu = Self.halkaUret() }
        var m = UnlitMaterial(color: .white)
        if let d = Self.halkaDokusu { m.color = .init(tint: .white, texture: .init(d)) }
        m.blending = .transparent(opacity: 0.8)
        let h = ModelEntity(mesh: .generatePlane(width: 0.3 * s, depth: 0.3 * s), materials: [m])
        h.position = p + [0, 0.004, 0]
        kap.addChild(h)
        halkalar.append((h, 0))
        if let d = damlaSesi { kap.playAudio(d) }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        return true
    }

    private static func halkaUret() -> TextureResource? {
        let n = 256
        let r = UIGraphicsImageRenderer(size: CGSize(width: n, height: n))
        let img = r.image { c in
            UIColor.clear.setFill(); c.fill(CGRect(x: 0, y: 0, width: n, height: n))
            for (k, a) in [(0.0, 0.9), (14.0, 0.45), (26.0, 0.2)] {
                UIColor(white: 1, alpha: a).setStroke()
                let yol = UIBezierPath(ovalIn: CGRect(x: 20 + k, y: 20 + k, width: Double(n) - 40 - 2 * k, height: Double(n) - 40 - 2 * k))
                yol.lineWidth = 6
                yol.stroke()
            }
        }
        guard let cg = img.cgImage else { return nil }
        return try? TextureResource.generate(from: cg, options: .init(semantic: .color))
    }
}

// MARK: - El takibi (iPhone 13: LiDAR yok; kişi derinliği tahmini, 5–10 cm şaşabilir)

final class ElTakibi {
    private let kuyruk = DispatchQueue(label: "el-takibi")
    private var mesgul = false
    private var son = Date.distantPast
    private let istek: VNDetectHumanHandPoseRequest = { let r = VNDetectHumanHandPoseRequest(); r.maximumHandCount = 2; return r }()

    /// Kareyi saniyede ~6 kez işler; bulunan işaret parmağı uçlarını (dünya) ana kuyrukta döndürür.
    func isle(_ kare: ARFrame, gorunum: ARView, sonuc: @escaping ([SIMD3<Float>]) -> Void) {
        guard !mesgul, Date().timeIntervalSince(son) > 0.16, let derinlik = kare.estimatedDepthData else { return }
        mesgul = true
        son = Date()
        let goruntu = kare.capturedImage
        let boyut = gorunum.bounds.size
        let donusum = kare.displayTransform(for: .portrait, viewportSize: boyut)
        let kameraIleri = -SIMD3<Float>(kare.camera.transform.columns.2.x, kare.camera.transform.columns.2.y, kare.camera.transform.columns.2.z)
        kuyruk.async { [weak self] in
            guard let self else { return }
            var uclar: [(CGPoint, Float)] = []
            let h = VNImageRequestHandler(cvPixelBuffer: goruntu, orientation: .up)
            if (try? h.perform([istek])) != nil {
                for el in istek.results ?? [] {
                    guard let p = try? el.recognizedPoint(.indexTip), p.confidence > 0.4 else { continue }
                    let g = CGPoint(x: p.location.x, y: 1 - p.location.y)   // ham görüntü, sol üst köken
                    if let z = Self.derinlikOku(derinlik, g), z > 0.1, z < 4 { uclar.append((g, z)) }
                }
            }
            DispatchQueue.main.async {
                self.mesgul = false
                let dunya: [SIMD3<Float>] = uclar.compactMap { g, z in
                    let v = g.applying(donusum)
                    let ekran = CGPoint(x: v.x * boyut.width, y: v.y * boyut.height)
                    guard let isin = gorunum.ray(through: ekran) else { return nil }
                    let cos = simd_dot(simd_normalize(isin.direction), simd_normalize(kameraIleri))
                    guard cos > 0.2 else { return nil }
                    return isin.origin + simd_normalize(isin.direction) * (z / cos)
                }
                sonuc(dunya)
            }
        }
    }

    private static func derinlikOku(_ b: CVPixelBuffer, _ g: CGPoint) -> Float? {
        CVPixelBufferLockBaseAddress(b, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        guard CVPixelBufferGetPixelFormatType(b) == kCVPixelFormatType_DepthFloat32, let taban = CVPixelBufferGetBaseAddress(b) else { return nil }
        let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b), satir = CVPixelBufferGetBytesPerRow(b)
        let x = min(w - 1, max(0, Int(g.x * CGFloat(w)))), y = min(h - 1, max(0, Int(g.y * CGFloat(h))))
        let deger = taban.advanced(by: y * satir + x * 4).assumingMemoryBound(to: Float32.self).pointee
        return deger.isFinite ? deger : nil
    }
}
