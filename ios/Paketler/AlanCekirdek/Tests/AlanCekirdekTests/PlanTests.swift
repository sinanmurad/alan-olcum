import XCTest
@testable import AlanCekirdek

final class PlanTests: XCTestCase {
    /// 4 × 3 m dikdörtgen, dünyada rastgele bir yöne dönük; zemin sıfırın 10 cm altında.
    private func dikdortgen(kot: Double = -0.10, aci: Double = 0.7) -> Plan {
        let c = cos(aci), s = sin(aci)
        func d(_ u: Double, _ v: Double) -> Nokta {
            // plan (u, v) → dünya: X = u·c − v·s, Y(kuşbakışı) = u·s + v·c, z = −Y
            Nokta(5 + u * c - v * s, kot, 2 - (u * s + v * c))
        }
        return Plan(sinir: [("P1", d(0, 0)), ("P2", d(4, 0)), ("P3", d(4, 3)), ("P4", d(0, 3))],
                    kotNoktalari: [], sifir: Nokta(5, 0, 2), kapali: true)
    }

    func testPlanYonuVeOlculer() {
        let p = dikdortgen()
        XCTAssertEqual(p.sinir[0].u, 0, accuracy: 1e-9)
        XCTAssertEqual(p.sinir[1].u, 4, accuracy: 1e-9)
        XCTAssertEqual(p.sinir[1].v, 0, accuracy: 1e-9)
        XCTAssertEqual(p.sinir[2].v, 3, accuracy: 1e-9) // ayna yok: P3 sol tarafta (v > 0)
        XCTAssertEqual(p.alan, 12, accuracy: 1e-9)
        XCTAssertEqual(p.cevre, 14, accuracy: 1e-9)
        XCTAssertEqual(p.sinir[0].kot, -0.10, accuracy: 1e-9)
        XCTAssertTrue(p.icinde(2, 1.5))
        XCTAssertFalse(p.icinde(5, 1.5))
    }

    func testHafriyatDuzZemin() {
        // Zemin −0.10, hedef −0.20 → 12 m² × 0.10 m = 1.2 m³ kazı.
        let s = Hafriyat.hesapla(dikdortgen(), hedefKot: -0.20)!
        XCTAssertEqual(s.alanM2, 12, accuracy: 1e-6)
        XCTAssertEqual(s.kaziM3, 1.2, accuracy: 1e-6)
        XCTAssertEqual(s.dolguM3, 0, accuracy: 1e-9)
        let d = Hafriyat.hesapla(dikdortgen(), hedefKot: 0)!
        XCTAssertEqual(d.dolguM3, 1.2, accuracy: 1e-6)
    }

    func testHafriyatEgimliSimetrik() {
        // u yönünde 0'dan 0.4'e eğimli zemin, hedef 0.2: kazı ve dolgu simetrik olmalı.
        let p = Plan(sinir: [("P1", Nokta(0, 0, 0)), ("P2", Nokta(4, 0.4, 0)), ("P3", Nokta(4, 0.4, -3)), ("P4", Nokta(0, 0, -3))],
                     kotNoktalari: [], sifir: Nokta(0, 0, 0), kapali: true)
        let s = Hafriyat.hesapla(p, hedefKot: 0.2)!
        XCTAssertEqual(s.kaziM3, s.dolguM3, accuracy: 1e-6)
        XCTAssertGreaterThan(s.kaziM3, 0.3)
    }

    func testDXF() {
        let dxf = DXF.yaz(dikdortgen(), baslik: "Ahmet Bey bahçe")
        XCTAssertEqual(dxf.components(separatedBy: "\nLINE\n").count - 1, 4)
        XCTAssertTrue(dxf.hasSuffix("EOF\n"))
        XCTAssertTrue(dxf.contains("%%p0.00"))
        XCTAssertTrue(dxf.contains("bah\\U+00E7e"))
        XCTAssertTrue(dxf.contains("-0.10"))
    }
}
