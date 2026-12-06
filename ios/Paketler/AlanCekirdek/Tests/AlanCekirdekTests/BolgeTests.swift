import XCTest
@testable import AlanCekirdek

final class BolgeTests: XCTestCase {
    let kare: [Bolge.N2] = [(0, 0), (4, 0), (4, 3), (0, 3)]

    func testEksenGidisDonus() {
        let sinir = [Nokta(1, 0, 1), Nokta(4, 0, 5), Nokta(0, 0, 8)]
        let e = Bolge.Eksen(sinir: sinir)
        let p = e.plana(4, 5)
        XCTAssertEqual(p.x, 5, accuracy: 1e-9)
        XCTAssertEqual(p.y, 0, accuracy: 1e-9)
        let d = e.dunyaya(e.plana(2.5, 7.25))
        XCTAssertEqual(d.x, 2.5, accuracy: 1e-9)
        XCTAssertEqual(d.z, 7.25, accuracy: 1e-9)
    }

    func testKenarSeridiAlani() {
        let s = Bolge.kenarSeridi(kare, kenar: 0, genislik: 0.6)
        XCTAssertEqual(Bolge.alan(s), 4 * 0.6, accuracy: 1e-6)
        XCTAssertTrue(s.allSatisfy { $0.y >= -1e-9 && $0.y <= 0.6 + 1e-9 })
        // Ters yönlü sınırda da içe doğru
        let t = Bolge.kenarSeridi(Array(kare.reversed()), kenar: 1, genislik: 0.5)
        XCTAssertEqual(Bolge.alan(t), 3 * 0.5, accuracy: 1e-6)
    }

    func testKesisimIcbukeyKonu() {
        let L: [Bolge.N2] = [(0, 0), (3, 0), (3, 1), (1, 1), (1, 3), (0, 3)]
        let k = Bolge.kesisim(L, disbukey: Bolge.dikdortgen((0, 0), (2, 2)))
        XCTAssertEqual(Bolge.alan(k), 3, accuracy: 1e-9)
    }

    func testGorunurAlanlarUstUsteVeToplam() {
        let alt = kare
        let ust = Bolge.dikdortgen((1, 1), (2, 2))
        let a = Bolge.gorunurAlanlar(sinir: kare, bolgeler: [alt, ust])
        XCTAssertEqual(a.reduce(0, +), 12, accuracy: 1e-6)
        XCTAssertEqual(a[1], 1, accuracy: 0.05)
        XCTAssertEqual(a[0], 11, accuracy: 0.05)
        XCTAssertEqual(a[2], 0, accuracy: 0.05)
        let bos = Bolge.gorunurAlanlar(sinir: kare, bolgeler: [ust])
        XCTAssertEqual(bos[1], 11, accuracy: 0.05)
    }

    func testHucrelerdenCokgen() {
        var h = Set<[Int]>()
        for i in 0..<3 { for j in 0..<2 { h.insert([i, j]) } }
        h.insert([10, 10])
        let c = Bolge.hucrelerdenCokgen(h, h: 0.5)
        XCTAssertEqual(c.count, 2)
        let alanlar = c.map(Bolge.alan).sorted()
        XCTAssertEqual(alanlar[0], 0.25, accuracy: 1e-9)
        XCTAssertEqual(alanlar[1], 1.5, accuracy: 1e-9)
        XCTAssertEqual(c.first { Bolge.alan($0) > 1 }!.count, 4)   // doğrusal köşeler atıldı
    }

    func testDosemeAgiAlanVeUV() {
        let sinir = [Nokta(0, 0, 0), Nokta(4, 0, 0), Nokta(4, 0, -3), Nokta(0, 0, -3)]
        let e = Bolge.Eksen(sinir: sinir)
        let plan = sinir.map { e.plana($0.x, $0.z) }
        let a = Bolge.ag(cokgen: plan, eksen: e, doku: (1.2, 0.6)) { x, _ in 0.1 * x }
        XCTAssertEqual(a.dizin.count % 3, 0)
        XCTAssertTrue(a.uv.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) })
        var t = 0.0
        for k in stride(from: 0, to: a.dizin.count, by: 3) {
            let p = a.konum[Int(a.dizin[k])], q = a.konum[Int(a.dizin[k + 1])], r = a.konum[Int(a.dizin[k + 2])]
            t += abs((q.x - p.x) * (r.z - p.z) - (r.x - p.x) * (q.z - p.z)) / 2
        }
        XCTAssertEqual(t, 12, accuracy: 1e-6)
        XCTAssertTrue(a.konum.allSatisfy { abs($0.y - 0.1 * $0.x) < 1e-9 })
    }

    func testSadelestirMerdiveni() {
        // 45° merdiven kenarlı üçgen: sadeleşince birkaç köşe kalır, alan korunur
        var c: [Bolge.N2] = [(0, 0), (5, 0)]
        for k in 0..<10 { c.append((5 - Double(k) * 0.5, Double(k) * 0.5 + 0.5)); c.append((5 - Double(k + 1) * 0.5, Double(k) * 0.5 + 0.5)) }
        let s = Bolge.sadelestir(c, tolerans: 0.4)   // basamak sapması 0,35 m
        XCTAssertLessThanOrEqual(s.count, 5)
        XCTAssertEqual(Bolge.alan(s), Bolge.alan(c), accuracy: 1.0)
    }

    func testCogunlukSuzgeci() {
        var e = [Int](repeating: 1, count: 25)
        e[12] = 7                                   // ortada tek gürültü
        let s = Bolge.cogunlukSuzgeci(e, w: 5, h: 5)
        XCTAssertEqual(s[12], 1)
    }

    func testKementSinirlaKirpilir() {
        // Kement sınırın dışına taşar: sonuç sınırın içinde kalan kısım
        let kement = Bolge.daire((0, 1.5), r: 1.5, n: 60)
        let b = Bolge.izgaraBolgesi(sinir: kare) { Bolge.icinde($0, kement) }
        XCTAssertEqual(b.count, 1)
        XCTAssertEqual(Bolge.alan(b[0]), Double.pi * 1.5 * 1.5 / 2, accuracy: 0.25)
        XCTAssertTrue(b[0].allSatisfy { $0.x >= -1e-9 })
    }

    func testYolGenisligi() {
        let cizgi: [Bolge.N2] = [(0.5, 1.5), (3.5, 1.5)]
        let b = Bolge.izgaraBolgesi(sinir: kare) { Bolge.cizgiyeUzaklik($0, cizgi) <= 0.5 }
        XCTAssertEqual(b.count, 1)
        XCTAssertEqual(Bolge.alan(b[0]), 3 * 1.0 + Double.pi * 0.25, accuracy: 0.3)
    }
}
