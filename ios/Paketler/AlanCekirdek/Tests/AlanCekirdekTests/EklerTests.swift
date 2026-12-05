import XCTest
@testable import AlanCekirdek

final class EklerTests: XCTestCase {
    func testTeklifToplamlari() {
        let k = [Teklif.Kalem(ad: "Çim", miktar: 12.345, birim: "m²", birimFiyat: 100),
                 Teklif.Kalem(ad: "Bordür", miktar: 8, birim: "m", birimFiyat: 55.5)]
        XCTAssertEqual(k[0].tutar, 1234.5, accuracy: 1e-9)
        let o = Teklif.ozet(k, iscilikYuzde: 10, kdvYuzde: 20)
        XCTAssertEqual(o.araToplam, 1678.5, accuracy: 1e-9)
        XCTAssertEqual(o.iscilik, 167.85, accuracy: 1e-9)
        XCTAssertEqual(o.kdv, 369.27, accuracy: 1e-9)
        XCTAssertEqual(o.genelToplam, 2215.62, accuracy: 1e-9)
        XCTAssertEqual(Teklif.ozet([], iscilikYuzde: 10, kdvYuzde: 20).genelToplam, 0)
    }

    func testBuyumeSinirli() {
        XCTAssertEqual(Buyume.katsayi(yillikArtis: 0.2, enFazla: 1.8, yil: 0), 1)
        XCTAssertEqual(Buyume.katsayi(yillikArtis: 0.2, enFazla: 1.8, yil: 2), 1.4, accuracy: 1e-9)
        XCTAssertEqual(Buyume.katsayi(yillikArtis: 0.2, enFazla: 1.8, yil: 10), 1.8)
        XCTAssertEqual(Buyume.katsayi(yillikArtis: 0, enFazla: 1, yil: 5), 1)
    }

    private func kamera() -> FotoKamerasi {
        let a = 30.0 * .pi / 180
        let zEks = -Nokta(0, -sin(a), -cos(a))
        let yEks = Nokta(1, 0, 0)
        let xEks = capraz(yEks, zEks)
        return FotoKamerasi(dunya: [xEks.x, xEks.y, xEks.z, 0, yEks.x, yEks.y, yEks.z, 0, zEks.x, zEks.y, zEks.z, 0, 0, 1.5, 0, 1],
                            ic: [1500, 0, 0, 0, 1500, 0, 960, 720, 1], genislik: 1920, yukseklik: 1440)
    }

    func testObjeMaskesiTabaniVeTepeyiKapsar() {
        let k = kamera()
        let taban = Nokta(0.3, 0, -4)
        let b = ObjeMaskesi.bolge(kamera: k, taban: taban, boy: 1.2, yaricap: 0.3)!
        let (u, v) = k.portreUV(taban)!
        XCTAssertTrue((b.u0...b.u1).contains(u) && (b.v0...b.v1).contains(v))
        let (ut, vt) = k.portreUV(taban + Nokta(0, 1.2, 0))!
        XCTAssertTrue((b.u0...b.u1).contains(ut) && (b.v0...b.v1).contains(vt))
        XCTAssertLessThan(b.v0, v)                          // tepe görüntüde yukarıda
        XCTAssertNil(ObjeMaskesi.bolge(kamera: k, taban: Nokta(0, 0, 5), boy: 1, yaricap: 0.3)) // arkada
    }

    func testDolguMaskeyiDoldururDigerineDokunmaz() {
        let w = 40, h = 30
        var p = [Float](repeating: 0, count: w * h * 3)
        var maske = [Bool](repeating: false, count: w * h)
        for y in 0..<h { for x in 0..<w {
            let i = y * w + x
            p[i * 3] = Float(x) / Float(w - 1); p[i * 3 + 1] = 0.5; p[i * 3 + 2] = Float(y) / Float(h - 1)
            if (15..<25).contains(x) && (10..<20).contains(y) { maske[i] = true; p[i * 3] = 9; p[i * 3 + 1] = 9; p[i * 3 + 2] = 9 }
        } }
        let once = p
        Dolgu.doldur(&p, w: w, h: h, kanal: 3, maske: maske)
        for i in 0..<(w * h) {
            if maske[i] {
                for j in 0..<3 { XCTAssertTrue(p[i * 3 + j].isFinite && (0...1).contains(p[i * 3 + j])) }
                XCTAssertEqual(p[i * 3 + 1], 0.5, accuracy: 0.01)        // sabit kanal korunur
            } else {
                XCTAssertEqual(p[i * 3], once[i * 3])
            }
        }
        // Ortadaki dolgu çevrenin ortalamasına yakın (gradyan ortası ≈ 0.5)
        let orta = (15 * w + 20) * 3
        XCTAssertEqual(p[orta], 0.5, accuracy: 0.2)
    }

    /// Sahada gösterim açılırken çalışır: 1600 px görüntüde makul sürede bitmeli.
    func testDolguHizi() {
        let w = 1600, h = 1200
        var p = [Float](repeating: 0.4, count: w * h * 3)
        var maske = [Bool](repeating: false, count: w * h)
        for y in 300..<900 { for x in 500..<900 { maske[y * w + x] = true } }
        let t = Date()
        Dolgu.doldur(&p, w: w, h: h, kanal: 3, maske: maske)
        let sure = Date().timeIntervalSince(t)
        print("Dolgu 1600x1200:", String(format: "%.2f", sure), "sn")
        XCTAssertEqual(p[(600 * w + 700) * 3], 0.4, accuracy: 1e-4)
        XCTAssertLessThan(sure, 20)   // hata ayıklama derlemesinde; sürüm derlemesi çok daha hızlı
    }
}
