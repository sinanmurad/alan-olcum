import AlanCekirdek
import RealityKit
import UIKit

/// Zemin katmanı: ölçülen arazinin ağı, konsept görseliyle kaplanır (izdüşümlü doku).
/// Ağın yalnızca fotoğrafta görünen üçgenleri çizilir; görünmeyen yer boş kalır (uydurma doku yok).
enum ZeminKatmani {
    /// Kayıttaki sınır + kot noktalarından zemin ağı (dünya koordinatı).
    static func ag(_ k: OlcumKaydi, hucre: Double = 0.25) -> ZeminAgi? {
        guard k.kapali, k.noktalar.count >= 3 else { return nil }
        let sinir = k.sinir
        let kotlar = sinir + (k.kotNoktalari ?? []).map { Nokta($0.x, $0.y, $0.z) } + (k.otoKotlar ?? []).map { Nokta($0[0], $0[1], $0[2]) }
        return ZeminAgi(sinir: sinir, kotlar: kotlar, hucre: hucre)
    }

    /// Fotoğrafta görünen zemin üçgenleri ve izdüşümlü doku koordinatları (u sağa, v aşağı; 0…1).
    static func ucgenler(ag: ZeminAgi, kamera: FotoKamerasi) -> (konum: [SIMD3<Float>], uv: [SIMD2<Float>], dizin: [UInt32]) {
        var konumlar: [SIMD3<Float>] = []
        var uvler: [SIMD2<Float>] = []
        var dizin: [UInt32] = []
        let pay = 0.002
        var i = 0
        while i + 2 < ag.ucgenler.count {
            let kose = (0..<3).map { ag.noktalar[Int(ag.ucgenler[i + $0])] }
            i += 3
            let uv = kose.compactMap { kamera.portreUV($0) }
            guard uv.count == 3, uv.allSatisfy({ $0.0 >= -pay && $0.0 <= 1 + pay && $0.1 >= -pay && $0.1 <= 1 + pay }) else { continue }
            for (p, t) in zip(kose, uv) {
                konumlar.append(SIMD3<Float>(Float(p.x), Float(p.y) + 0.005, Float(p.z))) // zeminin 5 mm üstü
                uvler.append(SIMD2<Float>(Float(t.0), Float(t.1)))
                dizin.append(UInt32(konumlar.count - 1))
            }
        }
        return (konumlar, uvler, dizin)
    }

    /// `vCevir`: doku koordinat kuralı cihazda ters çıkarsa düzeltmek için (Saha gösteriminde "Sorun giderme").
    static func varlik(ag: ZeminAgi, kamera: FotoKamerasi, doku: CGImage, opaklik: Float, vCevir: Bool = false) throws -> ModelEntity? {
        let u = ucgenler(ag: ag, kamera: kamera)
        let konumlar = u.konum
        var dizin = u.dizin
        let uvler = u.uv.map { SIMD2<Float>($0.x, vCevir ? $0.y : 1 - $0.y) } // RealityKit dokusu: v aşağıdan yukarı
        guard !dizin.isEmpty else { return nil }
        // İki yüzlü: alttan/üstten bakınca da görünsün.
        for t in stride(from: 0, to: dizin.count, by: 3) { dizin += [dizin[t], dizin[t + 2], dizin[t + 1]] }
        var tanim = MeshDescriptor(name: "zemin")
        tanim.positions = MeshBuffers.Positions(konumlar)
        tanim.textureCoordinates = MeshBuffers.TextureCoordinates(uvler)
        tanim.primitives = .triangles(dizin)
        let mesh = try MeshResource.generate(from: [tanim])
        var malzeme = UnlitMaterial()
        malzeme.color = .init(tint: .white, texture: .init(try TextureResource.generate(from: doku, options: .init(semantic: .color))))
        malzeme.blending = .transparent(opacity: .init(floatLiteral: opaklik))
        return ModelEntity(mesh: mesh, materials: [malzeme])
    }
}
