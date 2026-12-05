import XCTest
@testable import AlanCekirdek

final class SahneTests: XCTestCase {
    /// 1.5 m yükseklikte, dik tutulmuş, −z yönüne (ileri) ve 30° aşağı bakan kamera.
    /// Sensör yatay (ev tuşu sağda) tanımlı; telefon dik tutulunca (90° saat yönü) kamera x ekseni aşağıyı, y ekseni sağı gösterir.
    private func kamera() -> FotoKamerasi {
        let a = 30.0 * .pi / 180
        let ileri = Nokta(0, -sin(a), -cos(a))       // bakış yönü
        let zEks = -ileri                              // kamera z geri
        let yEks = Nokta(1, 0, 0)                      // dik tutuşta sensör y → sağ
        let xEks = capraz(yEks, zEks)                  // x = y × z (sağ el)
        let c = Nokta(0, 1.5, 0)
        return FotoKamerasi(dunya: [xEks.x, xEks.y, xEks.z, 0, yEks.x, yEks.y, yEks.z, 0, zEks.x, zEks.y, zEks.z, 0, c.x, c.y, c.z, 1],
                            ic: [1500, 0, 0, 0, 1500, 0, 960, 720, 1],
                            genislik: 1920, yukseklik: 1440)
    }

    func testIzdusumVeIsinTersIslem() {
        let k = kamera()
        // Bakış doğrultusundaki nokta görüntünün ortasına düşer.
        let a = 30.0 * .pi / 180
        let orta = Nokta(0, 1.5, 0) + Nokta(0, -sin(a), -cos(a)) * 3
        let (u, v) = k.portreUV(orta)!
        XCTAssertEqual(u, 0.5, accuracy: 1e-9)
        XCTAssertEqual(v, 0.5, accuracy: 1e-9)
        // Sağdaki nokta görüntüde sağda (u > 0.5), aşağıdaki nokta aşağıda (v > 0.5).
        XCTAssertGreaterThan(k.portreUV(orta + Nokta(0.5, 0, 0))!.0, 0.5)
        XCTAssertGreaterThan(k.portreUV(orta + Nokta(0, -0.5, 0))!.1, 0.5)
        // Arkadaki nokta görünmez.
        XCTAssertNil(k.portreUV(Nokta(0, 1.5, 3)))
        // Ters işlem: pikselden çıkan ışın aynı noktadan geçer.
        let p = Nokta(0.7, 0, -2.5)
        let (pu, pv) = k.portreUV(p)!
        let (o, d) = k.isin(portreU: pu, v: pv)
        let t = AlanCekirdek.ic(p - o, d)
        XCTAssertEqual(uzunluk(o + d * t - p), 0, accuracy: 1e-9)
    }

    func testDonusVeTersIslemHerYonde() {
        let k = kamera()
        XCTAssertEqual(FotoKamerasi.donusBul(dunya: k.dunya), 90) // dik tutuş
        let p = Nokta(0.7, 0, -2.5)
        for d in [0, 90, 180, 270] {
            let kd = FotoKamerasi(dunya: k.dunya, ic: k.ic, genislik: k.genislik, yukseklik: k.yukseklik, donus: d)
            let (u, v) = kd.portreUV(p)!
            let (o, yon) = kd.isin(portreU: u, v: v)
            let t = AlanCekirdek.ic(p - o, yon)
            XCTAssertEqual(uzunluk(o + yon * t - p), 0, accuracy: 1e-9, "dönüş \(d)")
        }
        // Yatay tutuş (ev tarafı sağda): kamera x = sağ, y = yukarı.
        let a = 30.0 * .pi / 180
        let z = Nokta(0, sin(a), cos(a)), y = Nokta(0, cos(a), -sin(a)), x = capraz(y, z)
        XCTAssertEqual(FotoKamerasi.donusBul(dunya: [x.x, x.y, x.z, 0, y.x, y.y, y.z, 0, z.x, z.y, z.z, 0, 0, 1.5, 0, 1]), 0)
        // Dik ters: x yukarı.
        let y2 = Nokta(-1, 0, 0), x2 = capraz(y2, z)
        XCTAssertEqual(FotoKamerasi.donusBul(dunya: [x2.x, x2.y, x2.z, 0, y2.x, y2.y, y2.z, 0, z.x, z.y, z.z, 0, 0, 1.5, 0, 1]), 270)
    }

    func testZeminAgiVeKesisim() {
        let s = [Nokta(0, 0, 0), Nokta(4, 0, 0), Nokta(4, 0, -3), Nokta(0, 0, -3)]
        let ag = ZeminAgi(sinir: s, kotlar: s, hucre: 0.25)
        XCTAssertEqual(ag.hucreAlanlari.reduce(0, +), 12, accuracy: 1e-9)
        XCTAssertEqual(ag.ucgenler.count % 3, 0)
        // Izgaraya hizasız, döndürülmüş ve içbükey (L) sınır: alan tam tutar, sınırda basamak yok.
        let L = [Nokta(0.13, 0, 0.07), Nokta(3.13, 0, 0.07), Nokta(3.13, 0, -1.43), Nokta(1.63, 0, -1.43), Nokta(1.63, 0, -2.93), Nokta(0.13, 0, -2.93)]
        let agL = ZeminAgi(sinir: L, kotlar: L, hucre: 0.25)
        XCTAssertEqual(agL.hucreAlanlari.reduce(0, +), 3 * 1.5 + 1.5 * 1.5, accuracy: 1e-9)
        var ucgenAlani = 0.0
        for k in stride(from: 0, to: agL.ucgenler.count, by: 3) {
            let a = agL.noktalar[Int(agL.ucgenler[k])], b = agL.noktalar[Int(agL.ucgenler[k + 1])], c = agL.noktalar[Int(agL.ucgenler[k + 2])]
            ucgenAlani += abs((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)) / 2
        }
        XCTAssertEqual(ucgenAlani, 6.75, accuracy: 1e-9)

        let p = ag.kesisim(baslangic: Nokta(1, 2, -1), yon: Nokta(0, -1, 0))!
        XCTAssertEqual(p.y, 0, accuracy: 1e-9)
        XCTAssertNil(ag.kesisim(baslangic: Nokta(10, 2, -1), yon: Nokta(0, -1, 0)))
    }

    func testKumelemeVeSinir() {
        let yesil = Kumeleme.Renk(0.2, 0.6, 0.2), gri = Kumeleme.Renk(0.6, 0.6, 0.6)
        let r = Array(repeating: yesil, count: 30) + Array(repeating: gri, count: 10)
        let (m, e) = Kumeleme.kOrtalama(r, k: 2)
        XCTAssertEqual(m.count, 2)
        XCTAssertEqual(Set(e.prefix(30)).count, 1)
        XCTAssertNotEqual(e[0], e[39])
        // 2×1 hücre: çim | taş → aradaki sınır bir hücre boyu.
        let s = Kumeleme.sinirUzunluklari(indeksler: [(0, 0), (1, 0)], adlar: ["Çim", "Taş"], hucre: 0.25)
        XCTAssertEqual(s["Taş|Çim"] ?? s["Çim|Taş"], 0.25)
    }
}
