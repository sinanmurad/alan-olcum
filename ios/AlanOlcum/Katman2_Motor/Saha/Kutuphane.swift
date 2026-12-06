import Foundation
import RealityKit

/// Yüksek objeler kütüphanesi. Dosyalar Kaynaklar/Kutuphane/<id>.usdz: metre, Y yukarı, taban orijinde.
/// Aynı adla daha gerçekçi bir model konunca kod değişmeden yerine geçer.
struct KutuphaneOgesi: Identifiable, Hashable {
    enum Ortam: Hashable { case bahce, kisBahcesi, ikisi }
    let id: String
    let ad: String
    let grup: String
    let varsayilanBoy: Double   // m (gerçekçi modellerde modelin kendi boyu)
    let enAz: Double
    let enCok: Double
    let ortam: Ortam
    /// Fotogerçekçi (Poly Haven, CC0) mı, şematik mi.
    var gercekci: Bool { id.hasPrefix("ph_") }

    func uygun(_ p: ProjeTuru) -> Bool {
        switch ortam {
        case .ikisi: return true
        case .bahce: return p == .bahce
        case .kisBahcesi: return p == .kisBahcesi
        }
    }
}

enum Kutuphane {
    private static let agac = String(localized: "Ağaç"), bitki = String(localized: "Bitki"), saksi = String(localized: "Saksı / tarh")
    private static let peyzaj = String(localized: "Peyzaj"), mobilya = String(localized: "Mobilya"), yapi = String(localized: "Yapı")
    private static let isik = String(localized: "Aydınlatma")

    /// Gerçekçi modeller önce; şematikler yalnız gerçekçi karşılığı olmayan türler için.
    static let ogeler: [KutuphaneOgesi] = [
        .init(id: "ph_agac", ad: String(localized: "Ağaç (geniş taçlı)"), grup: agac, varsayilanBoy: 5.0, enAz: 2.5, enCok: 10, ortam: .bahce),
        .init(id: "ph_kucuk_agac", ad: String(localized: "Ağaç (ince, genç)"), grup: agac, varsayilanBoy: 4.5, enAz: 2, enCok: 8, ortam: .bahce),
        .init(id: "ph_goknar", ad: String(localized: "Göknar fidanı (iğne yapraklı)"), grup: agac, varsayilanBoy: 1.3, enAz: 0.6, enCok: 3, ortam: .bahce),
        .init(id: "zeytin", ad: String(localized: "Zeytin ağacı (şematik)"), grup: agac, varsayilanBoy: 3.0, enAz: 1.5, enCok: 7, ortam: .bahce),
        .init(id: "palmiye", ad: String(localized: "Palmiye (şematik)"), grup: agac, varsayilanBoy: 4.5, enAz: 2, enCok: 12, ortam: .bahce),
        .init(id: "mazi", ad: String(localized: "Mazı / servi (şematik)"), grup: agac, varsayilanBoy: 2.5, enAz: 1, enCok: 8, ortam: .bahce),
        .init(id: "ph_pachira", ad: String(localized: "Para ağacı (pachira)"), grup: bitki, varsayilanBoy: 1.3, enAz: 0.6, enCok: 2.2, ortam: .ikisi),
        .init(id: "ph_saksi_bitki_1", ad: String(localized: "Saksıda süs bitkisi (büyük)"), grup: bitki, varsayilanBoy: 1.35, enAz: 0.8, enCok: 2, ortam: .ikisi),
        .init(id: "ph_saksi_bitki_2", ad: String(localized: "Saksıda singonyum"), grup: bitki, varsayilanBoy: 0.84, enAz: 0.5, enCok: 1.4, ortam: .ikisi),
        .init(id: "ph_saksi_bitki_4", ad: String(localized: "Saksıda sukulent"), grup: bitki, varsayilanBoy: 0.27, enAz: 0.15, enCok: 0.6, ortam: .ikisi),
        .init(id: "ph_calathea", ad: String(localized: "Kalatya"), grup: bitki, varsayilanBoy: 0.42, enAz: 0.3, enCok: 0.9, ortam: .kisBahcesi),
        .init(id: "ph_anthurium", ad: String(localized: "Antoryum"), grup: bitki, varsayilanBoy: 0.5, enAz: 0.3, enCok: 0.9, ortam: .kisBahcesi),
        .init(id: "ph_egrelti", ad: String(localized: "Eğrelti"), grup: bitki, varsayilanBoy: 0.43, enAz: 0.3, enCok: 1, ortam: .ikisi),
        .init(id: "cali", ad: String(localized: "Çalı (şematik)"), grup: bitki, varsayilanBoy: 0.8, enAz: 0.3, enCok: 2, ortam: .bahce),
        .init(id: "lavanta", ad: String(localized: "Lavanta (şematik)"), grup: bitki, varsayilanBoy: 0.5, enAz: 0.3, enCok: 1, ortam: .bahce),
        .init(id: "ph_saksi_kutu_1", ad: String(localized: "Ahşap saksı kutusu"), grup: saksi, varsayilanBoy: 0.42, enAz: 0.3, enCok: 0.8, ortam: .ikisi),
        .init(id: "ph_saksi_kutu_3", ad: String(localized: "Yüksek ahşap tarh"), grup: saksi, varsayilanBoy: 0.86, enAz: 0.5, enCok: 1.2, ortam: .ikisi),
        .init(id: "ph_kaya", ad: String(localized: "Kaya"), grup: peyzaj, varsayilanBoy: 1.0, enAz: 0.3, enCok: 2, ortam: .bahce),
        .init(id: "ph_kutuk", ad: String(localized: "Kütük"), grup: peyzaj, varsayilanBoy: 0.57, enAz: 0.3, enCok: 1, ortam: .bahce),
        .init(id: "cesme", ad: String(localized: "Taş çanaklı çeşme (akan su, dokunulabilir)"), grup: peyzaj, varsayilanBoy: 1.05, enAz: 0.7, enCok: 1.6, ortam: .ikisi),
        .init(id: "ph_bank", ad: String(localized: "Ahşap bank"), grup: mobilya, varsayilanBoy: 0.89, enAz: 0.75, enCok: 1, ortam: .ikisi),
        .init(id: "ph_masa_takimi", ad: String(localized: "Bistro masa takımı"), grup: mobilya, varsayilanBoy: 0.86, enAz: 0.75, enCok: 1, ortam: .ikisi),
        .init(id: "sezlong", ad: String(localized: "Şezlong (şematik)"), grup: mobilya, varsayilanBoy: 0.8, enAz: 0.6, enCok: 1, ortam: .bahce),
        .init(id: "pergola", ad: String(localized: "Pergola 3×3 m (şematik)"), grup: yapi, varsayilanBoy: 2.8, enAz: 2.2, enCok: 3.5, ortam: .bahce),
        .init(id: "ph_lamba_1", ad: String(localized: "Klasik aydınlatma direği"), grup: isik, varsayilanBoy: 3.87, enAz: 2.5, enCok: 5, ortam: .bahce),
        .init(id: "ph_lamba_2", ad: String(localized: "Fener"), grup: isik, varsayilanBoy: 1.68, enAz: 0.8, enCok: 2.5, ortam: .ikisi),
        .init(id: "aydinlatma_bolar", ad: String(localized: "Bolar (şematik)"), grup: isik, varsayilanBoy: 0.8, enAz: 0.4, enCok: 1.2, ortam: .bahce),
    ]

    static func ogeler(_ p: ProjeTuru) -> [KutuphaneOgesi] { ogeler.filter { $0.uygun(p) } }

    /// Eski kayıtlardaki kaldırılmış şematik türler gerçekçi karşılığına yönlendirilir.
    static let eskiAdlar = ["yaprakli_agac": "ph_agac", "bank": "ph_bank", "saksi": "ph_saksi_bitki_1", "aydinlatma_direk": "ph_lamba_1"]

    static func oge(_ id: String) -> KutuphaneOgesi? { let i = eskiAdlar[id] ?? id; return ogeler.first { $0.id == i } }

    /// Modeli yükler, istenen boya ölçekler, tabanını zemine oturtur. Dokunulabilir/sürüklenebilir bir kap içinde döner
    /// (kap adı = obje kimliği; çarpışma kutusu modelin boyunda).
    static func varlik(_ o: OlcumKaydi.KayitliObje) -> ModelEntity? {
        guard let e = try? Entity.load(named: eskiAdlar[o.tur] ?? o.tur) else { return nil }
        let sinir = e.visualBounds(relativeTo: nil)
        let h = max(sinir.extents.y, 0.01)
        let olcek = Float(o.boy) / h
        e.scale = SIMD3<Float>(repeating: olcek)
        e.position = SIMD3<Float>(-sinir.center.x * olcek, -sinir.min.y * olcek, -sinir.center.z * olcek)
        let kap = ModelEntity()
        kap.name = o.id
        kap.addChild(e)
        let boyut = sinir.extents * olcek
        kap.collision = CollisionComponent(shapes: [ShapeResource.generateBox(size: boyut).offsetBy(translation: [0, boyut.y / 2, 0])])
        kap.orientation = simd_quatf(angle: Float(o.aci) * .pi / 180, axis: [0, 1, 0])
        kap.position = SIMD3<Float>(Float(o.x), Float(o.y), Float(o.z))
        return kap
    }
}
