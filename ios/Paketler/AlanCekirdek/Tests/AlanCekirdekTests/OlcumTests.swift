import XCTest
@testable import AlanCekirdek

final class OlcumTests: XCTestCase {
    let dikdortgen: [Nokta] = [Nokta(0, 0, 0), Nokta(4, 0, 0), Nokta(4, 0, 3), Nokta(0, 0, 3)]

    func testMesafeVeCevre() {
        XCTAssertEqual(Olcum.mesafe(Nokta(0, 0, 0), Nokta(3, 0, 4)), 5, accuracy: 1e-12)
        XCTAssertEqual(Olcum.cevre(dikdortgen, kapali: true), 14, accuracy: 1e-12)
        XCTAssertEqual(Olcum.cevre(dikdortgen, kapali: false), 11, accuracy: 1e-12)
    }

    func testAlanDuzVeEgimli() {
        XCTAssertEqual(Olcum.alan(dikdortgen), 12, accuracy: 1e-12)
        XCTAssertEqual(Olcum.yatayAlan(dikdortgen), 12, accuracy: 1e-12)
        // 3 m'lik kenar boyunca 4 m yükselen eğim: yüzey 4 × 5 = 20 m², plan 4 × 3 = 12 m²
        let egimli = [Nokta(0, 0, 0), Nokta(4, 0, 0), Nokta(4, 4, 3), Nokta(0, 4, 3)]
        XCTAssertEqual(Olcum.alan(egimli), 20, accuracy: 1e-9)
        XCTAssertEqual(Olcum.yatayAlan(egimli), 12, accuracy: 1e-9)
        XCTAssertEqual(Olcum.kotFarki(egimli), 4, accuracy: 1e-12)
    }

    func testYerlesimKenarBoyunca() throws {
        let a = Nokta(1, 0.2, 1), b = Nokta(1 + 3, 0.5, 1 + 4) // yatayda 5 m, biraz yukarıda
        let y = try XCTUnwrap(Yerlesim(a: a, b: b))
        let dort = y.dunyaya(Nokta(5, 0, 0))
        XCTAssertEqual(dort.x, 4, accuracy: 1e-9)
        XCTAssertEqual(dort.z, 5, accuracy: 1e-9)
        XCTAssertEqual(dort.y, 0.2, accuracy: 1e-9) // tasarım A'nın zeminine oturur, eğilmez
        XCTAssertEqual(ic(y.x, y.z), 0, accuracy: 1e-12)
        XCTAssertEqual(uzunluk(capraz(y.x, y.y) - y.z), 0, accuracy: 1e-12) // sağ el sistemi
        XCTAssertEqual(Olcum.mesafe(y.dunyaya(Nokta(4, 0, 3)), a), 5, accuracy: 1e-9) // ölçü korunur
    }

    func testYerlesimCeyrekDonus() throws {
        let a = Nokta(0, 0, 0), b = Nokta(1, 0, 0)
        let d0 = try XCTUnwrap(Yerlesim(a: a, b: b, ceyrek: 0))
        let d1 = try XCTUnwrap(Yerlesim(a: a, b: b, ceyrek: 1))
        let d4 = try XCTUnwrap(Yerlesim(a: a, b: b, ceyrek: 4))
        XCTAssertEqual(d4, d0)
        XCTAssertEqual(ic(d0.x, d1.x), 0, accuracy: 1e-12)
        XCTAssertEqual(uzunluk(capraz(d1.x, d1.y) - d1.z), 0, accuracy: 1e-12)
    }

    func testYakinNoktalarYonVermez() {
        XCTAssertNil(Yerlesim(a: Nokta(0, 0, 0), b: Nokta(0.01, 1, 0)))
    }

    func testZemineIndir() {
        // 1.5 m yükseklikten 45° aşağı bakan ışın, y = 0 zeminini 1.5 m ileride keser.
        let p = Zemin.zemineIndir(baslangic: Nokta(0, 1.5, 0), yon: birim(Nokta(0, -1, -1)), zeminY: 0)!
        XCTAssertEqual(p.z, -1.5, accuracy: 1e-9)
        XCTAssertEqual(p.y, 0, accuracy: 1e-9)
        // Yukarı bakan ve yatay ışın zemine inmez.
        XCTAssertNil(Zemin.zemineIndir(baslangic: Nokta(0, 1.5, 0), yon: Nokta(0, 1, 0), zeminY: 0))
        XCTAssertNil(Zemin.zemineIndir(baslangic: Nokta(0, 1.5, 0), yon: Nokta(1, 0, 0), zeminY: 0))
    }

    func testYatayCevreYukseklikFarkiniSaymaz() {
        // 4,70 × 2,15 oda; köşeler farklı yükseklikte olsa da plan çevresi 13,70.
        let p = [Nokta(0, 0, 0), Nokta(4.70, 0.5, 0), Nokta(4.70, -1, 2.15), Nokta(0, 0.3, 2.15)]
        XCTAssertEqual(Olcum.yatayCevre(p, kapali: true), 13.70, accuracy: 1e-9)
        XCTAssertGreaterThan(Olcum.cevre(p, kapali: true), 13.70)
    }

    func testKapanmaVeKot() {
        let p = [Nokta(0, 0, 0), Nokta(4, 0, 0), Nokta(4, 0, 3)]
        XCTAssertTrue(Zemin.kapanmayaYakin(Nokta(0.1, 0, 0.05), noktalar: p))
        XCTAssertFalse(Zemin.kapanmayaYakin(Nokta(0.3, 0, 0), noktalar: p))
        XCTAssertFalse(Zemin.kapanmayaYakin(Nokta(0, 0, 0), noktalar: Array(p.prefix(2))))
        XCTAssertEqual(Zemin.kotMetni(Zemin.kot(Nokta(0, -0.35, 0), sifirY: 0)), "−0.35")
        XCTAssertEqual(Zemin.kotMetni(0.2), "+0.20")
        XCTAssertEqual(Zemin.kotMetni(0.001), "±0.00")
    }

    func testDogrulama() {
        XCTAssertEqual(Dogrulama(olculen: 2.13, serit: 2.15), .dogrulandi(fark: 2.13 - 2.15))
        XCTAssertEqual(Dogrulama(olculen: 4.66, serit: 4.70), .sinirda(fark: 4.66 - 4.70))
        XCTAssertEqual(Dogrulama(olculen: 4.46, serit: 4.70), .asildi(fark: 4.46 - 4.70))
    }

    func testKosePayi() {
        // 4.50 × 1.95 m içeriden işaretlenmiş, köşe payı 10 cm → 4.70 × 2.15.
        for sira in [[Nokta(0, 0, 0), Nokta(4.5, 0, 0), Nokta(4.5, 0, -1.95), Nokta(0, 0, -1.95)],
                     [Nokta(0, 0, 0), Nokta(0, 0, -1.95), Nokta(4.5, 0, -1.95), Nokta(4.5, 0, 0)]] {
            let d = Olcum.disaKaydir(sira, pay: 0.10)
            XCTAssertEqual(Olcum.yatayCevre(d, kapali: true), 2 * (4.70 + 2.15), accuracy: 1e-9)
            XCTAssertEqual(Olcum.yatayAlan(d), 4.70 * 2.15, accuracy: 1e-9)
        }
    }
}
