import AlanCekirdek
import CoreGraphics
import Foundation
import RealityKit
import UIKit

/// Tasarım bölgelerinin 3B geometrisi: ölçülen zeminin üstüne gerçek ölçekte döşenmiş malzeme,
/// yükseltilmiş yatakların yan duvarları ve bordürler. Aynı geometri AR'da ve USDZ'de kullanılır.
enum BolgeKatmani {
    struct Parca {
        var konum: [SIMD3<Float>]
        var uv: [SIMD2<Float>]          // v görüntüde aşağı yönlü (0 üst)
        var dizin: [UInt32]
        var doku: CGImage
        var isik = false                // LED: ışık gibi parlak (gölgesiz)
    }

    /// Kaydın zemin yüksekliği fonksiyonu (sınır + elle + otomatik kotlar, ters mesafe ağırlıklı).
    /// Zemin kilidiyle ölçülmüş eski kayıtlarda köşe yükseklikleri ilk noktaya sabitlendiği için (eğimde yanlış)
    /// otomatik kot varsa köşeler yükseklik yüzeyine katılmaz.
    static func zemin(_ k: OlcumKaydi) -> YerelIDW {
        let oto = (k.otoKotlar ?? []).filter { $0.count == 3 }.map { Nokta($0[0], $0[1], $0[2]) }
        let elle = (k.kotNoktalari ?? []).map { Nokta($0.x, $0.y, $0.z) }
        let koseler = (k.zeminKilidi == true && oto.count >= 4) ? [] : k.sinir
        return YerelIDW(koseler + elle + oto)
    }

    static func parcalar(_ k: OlcumKaydi) -> [Parca] {
        guard let bolgeler = k.bolgeler, !bolgeler.isEmpty, k.sinir.count >= 2 else { return [] }
        let eksen = Bolge.Eksen(sinir: k.sinir)
        let z = zemin(k)
        var sonuc: [Parca] = []
        for (sira, b) in bolgeler.enumerated() {
            let plan = b.noktalar.filter { $0.count == 2 }.map { eksen.plana($0[0], $0[1]) }
            guard plan.count >= 3 else { continue }
            let m = Malzemeler.malzeme(b.malzeme)
            // Doku yüklenemezse bölge düz gri döşenir (atlanmaz).
            guard let (img, aralik) = DokuUretici.gorsel(m, ebat: b.ebatCm, renk: b.renk)
                    ?? DokuUretici.duz((0.6, 0.6, 0.6)).map({ ($0, (1.0, 1.0)) }) else { continue }
            let yuksek = max(0, b.yukseklik ?? 0)
            let kaldir = 0.006 + 0.002 * Double(sira) + yuksek   // üst üste binen bölgeler titreşmesin
            let ag = Bolge.ag(cokgen: plan, eksen: eksen, doku: aralik) { x, zz in z.deger(x, zz) + kaldir }
            if !ag.dizin.isEmpty {
                sonuc.append(Parca(konum: ag.konum.map { SIMD3<Float>(Float($0.x), Float($0.y), Float($0.z)) },
                                   uv: ag.uv.map { SIMD2<Float>(Float($0.x), Float(1 - $0.y)) },
                                   dizin: ag.dizin, doku: img))
            }
            let dunya = plan.map { eksen.dunyaya($0) }
            // Yükseltilmiş yatak / basamak: yan duvarlar
            if yuksek > 0.015, let yan = DokuUretici.gorsel(Malzemeler.malzeme("beton"), ebat: nil, renk: nil)?.0 {
                sonuc.append(serit(dunya, zemin: z, alt: 0, ust: kaldir, ic: 0, doku: yan))
            }
            // Bordür: kenar boyunca, bölge yüzeyinden biraz yükselen şerit
            if let bd = Malzemeler.bordur(b.bordur), let renk = DokuUretici.duz(bd.renk) {
                var p = serit(dunya, zemin: z, alt: kaldir - 0.03, ust: kaldir + bd.yukseklik, ic: bd.genislik, doku: renk)
                p.isik = bd.isik
                sonuc.append(p)
            }
        }
        return sonuc
    }

    /// Kapalı çokgen kenarı boyunca dikey şerit (dış yüz + üst yüz, `ic` > 0 ise genişlik içe doğru).
    /// `alt`/`ust`: zeminden yükseklik. Zemin eğimini 0,5 m aralıklarla izler.
    private static func serit(_ dunya: [(x: Double, z: Double)], zemin z: YerelIDW, alt: Double, ust: Double, ic: Double, doku: CGImage) -> Parca {
        var konum: [SIMD3<Float>] = [], uv: [SIMD2<Float>] = [], dizin: [UInt32] = []
        // Merkez (içe yön için)
        let mx = dunya.map(\.x).reduce(0, +) / Double(dunya.count), mz = dunya.map(\.z).reduce(0, +) / Double(dunya.count)
        func ekle(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ c: SIMD3<Double>, _ d: SIMD3<Double>) {
            let t = UInt32(konum.count)
            for (p, q) in [(a, SIMD2<Float>(0, 1)), (b, SIMD2<Float>(1, 1)), (c, SIMD2<Float>(1, 0)), (d, SIMD2<Float>(0, 0))] {
                konum.append(SIMD3<Float>(Float(p.x), Float(p.y), Float(p.z))); uv.append(q)
            }
            dizin += [t, t + 1, t + 2, t, t + 2, t + 3]
        }
        for i in 0..<dunya.count {
            let a = dunya[i], b = dunya[(i + 1) % dunya.count]
            let l = ((b.x - a.x) * (b.x - a.x) + (b.z - a.z) * (b.z - a.z)).squareRoot()
            guard l > 1e-4 else { continue }
            let n = max(1, Int((l / 0.5).rounded(.up)))
            // içe doğru birim normal
            var nx = -(b.z - a.z) / l, nz = (b.x - a.x) / l
            let ox = (a.x + b.x) / 2, oz = (a.z + b.z) / 2
            if nx * (mx - ox) + nz * (mz - oz) < 0 { nx = -nx; nz = -nz }
            for s in 0..<n {
                let t0 = Double(s) / Double(n), t1 = Double(s + 1) / Double(n)
                let p0 = (a.x + (b.x - a.x) * t0, a.z + (b.z - a.z) * t0), p1 = (a.x + (b.x - a.x) * t1, a.z + (b.z - a.z) * t1)
                let y0 = z.deger(p0.0, p0.1), y1 = z.deger(p1.0, p1.1)
                let a0 = SIMD3(p0.0, y0 + alt, p0.1), a1 = SIMD3(p1.0, y1 + alt, p1.1)
                let u0 = SIMD3(p0.0, y0 + ust, p0.1), u1 = SIMD3(p1.0, y1 + ust, p1.1)
                ekle(a0, a1, u1, u0)
                if ic > 0 {
                    let i0 = SIMD3(p0.0 + nx * ic, y0 + ust, p0.1 + nz * ic), i1 = SIMD3(p1.0 + nx * ic, y1 + ust, p1.1 + nz * ic)
                    ekle(u0, u1, i1, i0)
                    let j0 = SIMD3(p0.0 + nx * ic, y0 + alt, p0.1 + nz * ic), j1 = SIMD3(p1.0 + nx * ic, y1 + alt, p1.1 + nz * ic)
                    ekle(i0, i1, j1, j0)
                }
            }
        }
        return Parca(konum: konum, uv: uv, dizin: dizin, doku: doku)
    }

    /// RealityKit varlığı (ana kuyrukta çağrılır). Üçgenler iki yüzlü.
    @MainActor
    static func varlik(_ p: Parca, opaklik: Float = 1) -> ModelEntity? {
        guard !p.dizin.isEmpty else { return nil }
        var d = MeshDescriptor(name: "bolge")
        d.positions = MeshBuffers.Positions(p.konum)
        d.textureCoordinates = MeshBuffers.TextureCoordinates(p.uv)
        var dizin = p.dizin
        for t in stride(from: 0, to: p.dizin.count, by: 3) { dizin += [p.dizin[t], p.dizin[t + 2], p.dizin[t + 1]] }
        d.primitives = .triangles(dizin)
        guard let mesh = try? MeshResource.generate(from: [d]),
              let tex = try? TextureResource.generate(from: p.doku, options: .init(semantic: .color)) else { return nil }
        let malzeme: RealityKit.Material
        if p.isik {
            var m = UnlitMaterial()
            m.color = .init(tint: .white, texture: .init(tex))
            if opaklik < 0.999 { m.blending = .transparent(opacity: .init(floatLiteral: opaklik)) }
            malzeme = m
        } else {
            var m = PhysicallyBasedMaterial()
            m.baseColor = .init(tint: .white, texture: .init(tex))
            m.roughness = .init(floatLiteral: 0.85)
            m.metallic = .init(floatLiteral: 0)
            if opaklik < 0.999 { m.blending = .transparent(opacity: .init(floatLiteral: opaklik)) }
            malzeme = m
        }
        return ModelEntity(mesh: mesh, materials: [malzeme])
    }

    /// USDZ dışa aktarma için (dokular görüntü düzeninde, v aşağı).
    static func usdzZeminleri(_ k: OlcumKaydi) -> [USDZDisa.Zemin] {
        parcalar(k).map { p in
            USDZDisa.Zemin(konum: p.konum, uv: p.uv.map { SIMD2<Float>($0.x, 1 - $0.y) }, dizin: p.dizin, doku: p.doku)
        }
    }
}
