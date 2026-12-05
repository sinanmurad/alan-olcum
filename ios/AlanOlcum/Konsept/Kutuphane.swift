import Foundation
import RealityKit

/// Yüksek objeler kütüphanesi. Dosyalar Kaynaklar/Kutuphane/<id>.usdz: metre, Y yukarı, taban orijinde.
/// Aynı adla daha gerçekçi bir model konunca kod değişmeden yerine geçer.
struct KutuphaneOgesi: Identifiable, Hashable {
    let id: String
    let ad: String
    let grup: String
    let varsayilanBoy: Double   // m
    let enAz: Double
    let enCok: Double
}

enum Kutuphane {
    static let ogeler: [KutuphaneOgesi] = [
        .init(id: "zeytin", ad: String(localized: "Zeytin ağacı"), grup: String(localized: "Ağaç"), varsayilanBoy: 3.0, enAz: 1.5, enCok: 7),
        .init(id: "yaprakli_agac", ad: String(localized: "Yapraklı ağaç"), grup: String(localized: "Ağaç"), varsayilanBoy: 4.5, enAz: 2, enCok: 12),
        .init(id: "palmiye", ad: String(localized: "Palmiye"), grup: String(localized: "Ağaç"), varsayilanBoy: 4.5, enAz: 2, enCok: 12),
        .init(id: "mazi", ad: String(localized: "Mazı / servi"), grup: String(localized: "Ağaç"), varsayilanBoy: 2.5, enAz: 1, enCok: 8),
        .init(id: "cali", ad: String(localized: "Çalı"), grup: String(localized: "Bitki"), varsayilanBoy: 0.8, enAz: 0.3, enCok: 2),
        .init(id: "lavanta", ad: String(localized: "Lavanta"), grup: String(localized: "Bitki"), varsayilanBoy: 0.5, enAz: 0.3, enCok: 1),
        .init(id: "saksi", ad: String(localized: "Saksıda bitki"), grup: String(localized: "Bitki"), varsayilanBoy: 1.2, enAz: 0.5, enCok: 2.5),
        .init(id: "pergola", ad: String(localized: "Pergola (3×3 m)"), grup: String(localized: "Yapı"), varsayilanBoy: 2.8, enAz: 2.2, enCok: 3.5),
        .init(id: "sezlong", ad: String(localized: "Şezlong"), grup: String(localized: "Mobilya"), varsayilanBoy: 0.8, enAz: 0.6, enCok: 1),
        .init(id: "bank", ad: String(localized: "Bank"), grup: String(localized: "Mobilya"), varsayilanBoy: 0.85, enAz: 0.7, enCok: 1),
        .init(id: "aydinlatma_direk", ad: String(localized: "Aydınlatma direği"), grup: String(localized: "Aydınlatma"), varsayilanBoy: 3.3, enAz: 2, enCok: 5),
        .init(id: "aydinlatma_bolar", ad: String(localized: "Bolar (yer lambası)"), grup: String(localized: "Aydınlatma"), varsayilanBoy: 0.8, enAz: 0.4, enCok: 1.2),
    ]

    static func oge(_ id: String) -> KutuphaneOgesi? { ogeler.first { $0.id == id } }

    /// Modeli yükler, istenen boya ölçekler ve döndürür (taban zeminde kalır).
    static func varlik(_ o: OlcumKaydi.KayitliObje) -> Entity? {
        guard let e = try? Entity.load(named: o.tur) else { return nil }
        let sinir = e.visualBounds(relativeTo: nil)
        let h = max(sinir.extents.y, 0.01)
        let olcek = Float(o.boy) / h
        e.scale = SIMD3<Float>(repeating: olcek)
        e.orientation = simd_quatf(angle: Float(o.aci) * .pi / 180, axis: [0, 1, 0])
        e.position = SIMD3<Float>(Float(o.x), Float(o.y) - sinir.min.y * olcek, Float(o.z))
        return e
    }
}
