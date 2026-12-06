import CoreGraphics
import Foundation
import SceneKit

/// Tasarımı tek bir .usdz dosyasına yazar: konsept dokulu zemin + kütüphane objeleri, gerçek ölçüde.
/// Müşteri uygulamayı indirmeden WhatsApp/AirDrop ile gelen dosyaya dokunur; iPhone'un kendi AR görüntüleyicisi
/// (Quick Look) açar ve tasarımı önündeki zemine 1:1 koyar (gerçek yerine değil; serbestçe yerleştirilir).
/// Uygulama türlerine bağlı değildir (CI'da macOS'ta da derlenip sınanır).
enum USDZDisa {
    struct Zemin {
        var konum: [SIMD3<Float>]
        var uv: [SIMD2<Float>]      // u sağa, v aşağı (görüntü düzeni), 0…1
        var dizin: [UInt32]
        var doku: CGImage
    }

    struct Obje {
        var dosya: URL               // kütüphane .usdz
        var konum: SIMD3<Float>      // taban merkezi (dünya)
        var aciDerece: Float
        var boy: Float
    }

    enum Hata: Error { case bos, yazilamadi }

    /// `vCevir`: dokunun ters görünmesi durumunda (sahadaki "Sorun giderme" ayarıyla aynı).
    static func yaz(zeminler: [Zemin], objeler: [Obje], hedef: URL, vCevir: Bool = false) throws {
        let sahne = try sahne(zeminler: zeminler, objeler: objeler, vCevir: vCevir)
        try? FileManager.default.removeItem(at: hedef)
        guard sahne.write(to: hedef, options: nil, delegate: nil, progressHandler: nil),
              FileManager.default.fileExists(atPath: hedef.path) else { throw Hata.yazilamadi }
    }

    /// Aynı tasarımın SceneKit sahnesi (uygulama içi 3B görünüm de bunu kullanır).
    static func sahne(zeminler: [Zemin], objeler: [Obje], vCevir: Bool = false) throws -> SCNScene {
        let tum = zeminler.flatMap(\.konum) + objeler.map(\.konum)
        guard !tum.isEmpty else { throw Hata.bos }
        // Merkez: yatayda ortalanır, en alçak zemin y = 0 (Quick Look tabanı zemine koyar).
        let mn = tum.reduce(SIMD3<Float>(repeating: .greatestFiniteMagnitude)) { simd_min($0, $1) }
        let mx = tum.reduce(SIMD3<Float>(repeating: -.greatestFiniteMagnitude)) { simd_max($0, $1) }
        let kayma = SIMD3<Float>((mn.x + mx.x) / 2, mn.y, (mn.z + mx.z) / 2)

        let sahne = SCNScene()
        let kok = SCNNode()
        kok.name = "Tasarim"
        sahne.rootNode.addChildNode(kok)

        for (i, z) in zeminler.enumerated() where !z.dizin.isEmpty {
            let kaynak = SCNGeometrySource(vertices: z.konum.map { SCNVector3($0 - kayma) })
            let uv = SCNGeometrySource(textureCoordinates: z.uv.map { CGPoint(x: CGFloat($0.x), y: CGFloat(vCevir ? 1 - $0.y : $0.y)) })
            var dizin = z.dizin
            for t in stride(from: 0, to: z.dizin.count, by: 3) { dizin += [z.dizin[t], z.dizin[t + 2], z.dizin[t + 1]] } // iki yüzlü
            let eleman = SCNGeometryElement(indices: dizin, primitiveType: .triangles)
            let g = SCNGeometry(sources: [kaynak, uv], elements: [eleman])
            let m = SCNMaterial()
            m.diffuse.contents = z.doku
            m.lightingModel = .constant
            m.isDoubleSided = true
            g.materials = [m]
            let n = SCNNode(geometry: g)
            n.name = "Zemin\(i + 1)"
            kok.addChildNode(n)
        }

        for (i, o) in objeler.enumerated() {
            guard let ref = SCNReferenceNode(url: o.dosya) else { continue }
            ref.load()
            let (a, b) = ref.boundingBox
            let h = max(Float(b.y) - Float(a.y), 0.01)
            let s = o.boy / h
            ref.simdScale = SIMD3<Float>(repeating: s)
            ref.simdPosition = SIMD3<Float>(-(Float(a.x) + Float(b.x)) / 2 * s, -Float(a.y) * s, -(Float(a.z) + Float(b.z)) / 2 * s)
            let kap = SCNNode()
            kap.name = "Obje\(i + 1)"
            kap.simdPosition = o.konum - kayma
            kap.simdEulerAngles = SIMD3<Float>(0, o.aciDerece * .pi / 180, 0)
            kap.addChildNode(ref)
            kok.addChildNode(kap)
        }
        guard !kok.childNodes.isEmpty else { throw Hata.bos }
        return sahne
    }
}
