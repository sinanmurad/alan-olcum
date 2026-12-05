import XCTest
@testable import AlanCekirdek

final class IyilestirmeTests: XCTestCase {
    private let kare = [Nokta(0, 0, 0), Nokta(4, 0, 0), Nokta(4, 0, -4), Nokta(0, 0, -4)]

    func testKotIzgarasiAykiriNoktalariEler() {
        // Zemin x yönünde 0 → 0.4 eğimli; bulutta zemin noktaları + 1 m yükseklikte çalı noktaları.
        var bulut: [Nokta] = []
        var r = SystemRandomNumberGenerator()
        for _ in 0..<4000 {
            let x = Double.random(in: 0...4, using: &r), z = Double.random(in: -4...0, using: &r)
            bulut.append(Nokta(x, 0.1 * x + Double.random(in: -0.01...0.01, using: &r), z))
        }
        for _ in 0..<500 { bulut.append(Nokta(Double.random(in: 1...1.5, using: &r), 1.2, Double.random(in: -2 ... -1.5, using: &r))) }
        let elle = [Nokta(0, 0, 0), Nokta(4, 0.4, 0), Nokta(4, 0.4, -4), Nokta(0, 0, -4)]
        let k = KotIzgarasi.olustur(bulut: bulut, sinir: kare, elle: elle)
        XCTAssertGreaterThan(k.count, 40)
        for p in k { XCTAssertEqual(p.y, 0.1 * p.x, accuracy: 0.03) } // çalı elendi, eğim doğru
    }

    func testKoseyeYapisma() {
        let d = [Yapisma.DikeyDuzlem(nokta: Nokta(0, 0, 0), normal: Nokta(1, 0, 0)),   // x = 0 duvarı
                 Yapisma.DikeyDuzlem(nokta: Nokta(0, 0, 0), normal: Nokta(0, 0, 1))]   // z = 0 duvarı
        let (k, t) = Yapisma.yapistir(Nokta(0.06, -0.8, 0.05), duzlemler: d)
        XCTAssertEqual(t, .kose)
        XCTAssertEqual(k.x, 0, accuracy: 1e-9); XCTAssertEqual(k.z, 0, accuracy: 1e-9); XCTAssertEqual(k.y, -0.8)
        let (c, t2) = Yapisma.yapistir(Nokta(0.08, 0, 2), duzlemler: d)
        XCTAssertEqual(t2, .cizgi)
        XCTAssertEqual(c.x, 0, accuracy: 1e-9)
        XCTAssertEqual(Yapisma.yapistir(Nokta(1, 0, 2), duzlemler: d).1, .yok)
    }

    func testOlcekDuzeltme() {
        // Telefon her şeyi %1 kısa ölçmüş.
        let s = OlcekDuzeltme.hesapla(olculen: [4.653, 2.1285], serit: [4.70, 2.15])!
        XCTAssertEqual(s.katsayi, 1.0101, accuracy: 0.001)
        XCTAssertTrue(s.uygulanabilir)
        // Tek kenar yanlış konmuşsa ölçek düzeltmesi uygulanmaz.
        XCTAssertFalse(OlcekDuzeltme.hesapla(olculen: [4.70, 2.07], serit: [4.70, 2.15])!.uygulanabilir)
        // Tek kenarla uygulanmaz.
        XCTAssertFalse(OlcekDuzeltme.hesapla(olculen: [4.66], serit: [4.70])!.uygulanabilir)
        let p = OlcekDuzeltme.uygula(Nokta(2, 0, 0), merkez: Nokta(0, 0, 0), katsayi: 1.01)
        XCTAssertEqual(p.x, 2.02, accuracy: 1e-12)
    }

    func testObjeAdayi() {
        // 20×20 ızgara; x 8…10, y 4…15 arası dikey bir fark bölgesi (ağaç) + küçük gürültü.
        var f = [Double](repeating: 0, count: 400)
        for y in 4...15 { for x in 8...10 { f[y * 20 + x] = 0.5 } }
        f[2 * 20 + 2] = 0.9
        let a = ObjeAdayi.bul(fark: f, w: 20, h: 20, enAzAlan: 0.01)
        XCTAssertEqual(a.count, 1)
        XCTAssertEqual(a[0].u, 9.5 / 20, accuracy: 1e-9)
        XCTAssertEqual(a[0].v, 16.0 / 20, accuracy: 1e-9)
    }

    func testGercekOlcumlerdeKosePayiOnerilir() {
        // Test2 (5 Aralık, iç mekân): uygulama 4.65/4.65/2.10/2.11, şerit 4.70/2.15 → sabit ~5 cm kısa.
        if case .kosePayi(let d) = OlcekDuzeltme.oneri(olculen: [4.65, 2.10, 4.65, 2.11], serit: [4.70, 2.15, 4.70, 2.15]) {
            XCTAssertEqual(d, 0.0225, accuracy: 0.005)
        } else { XCTFail("köşe payı önerilmeliydi") }
        // Test1: 4.56/2.07/4.56/2.10 — kenarlar farklı miktarda kısa (14 ve 5–8 cm): tek tip değil.
        // Ölçek düzeltmesi KESİNLİKLE önerilmemeli (uzun kenarlara yanlış yayılır).
        if case .olcek = OlcekDuzeltme.oneri(olculen: [4.56, 2.07, 4.56, 2.10], serit: [4.70, 2.15, 4.70, 2.15]) {
            XCTFail("ölçek önerilmemeli")
        }
        // Gerçek ölçek kayması (%1 kısa, uzun ve kısa kenar orantılı): ölçek önerilir.
        if case .olcek(let s) = OlcekDuzeltme.oneri(olculen: [19.80, 4.95], serit: [20.0, 5.0]) {
            XCTAssertEqual(s, 1.0101, accuracy: 0.001)
        } else { XCTFail("ölçek önerilmeliydi") }
        // Zaten doğru: öneri yok.
        XCTAssertEqual(OlcekDuzeltme.oneri(olculen: [4.69, 2.16], serit: [4.70, 2.15]), .yok)
    }
}
