import AlanCekirdek
import SceneKit
import UIKit

/// KATMAN 2 · Tasarımı dışarı taşıma:
///  • 3B sahne (uygulama içi görünüm, yürüme),
///  • OBJ (SketchUp, Blender, 3ds Max içe aktarır),
///  • ölçülü kuşbakışı plan görseli + GPT/Higgsfield için fotogerçekçi görsel istemi.
enum DisaAktarim {

    // MARK: - 3B sahne

    /// Bölgeler (eğimli zemin, doku) ve objeler; ışık ve gökyüzü dahil. Merkez yatayda ortada, en alçak zemin y = 0.
    static func sahne(_ k: OlcumKaydi, klasor: URL? = nil) -> SCNScene? { sahneVeKayma(k, klasor: klasor)?.0 }

    /// Sahne ve dünyadan sahneye kayma (sahne = dünya − kayma). Yürüme, bölgeye gitme ve küçük harita için.
    static func sahneVeKayma(_ k: OlcumKaydi, klasor: URL? = nil) -> (SCNScene, SIMD3<Float>)? {
        // Plana oturtulmuş GPT görseli varsa zemin odur (görseldeki taş, bitki, mobilya gerçek ölçüde yerinde);
        // yoksa çizilen bölgeler dokularıyla döşenir.
        var zeminler = BolgeKatmani.usdzZeminleri(k)
        if let klasor, let g = gptZemini(k, klasor: klasor) { zeminler = [g] }
        let objeler: [USDZDisa.Obje] = (k.objeler ?? []).compactMap { o in
            Bundle.main.url(forResource: Kutuphane.eskiAdlar[o.tur] ?? o.tur, withExtension: "usdz").map {
                USDZDisa.Obje(dosya: $0, konum: SIMD3<Float>(Float(o.x), Float(o.y), Float(o.z)), aciDerece: Float(o.aci), boy: Float(o.boy))
            }
        }
        guard let s = try? USDZDisa.sahne(zeminler: zeminler, objeler: objeler) else { return nil }
        let tum = zeminler.flatMap(\.konum) + objeler.map(\.konum)
        let mn = tum.reduce(SIMD3<Float>(repeating: .greatestFiniteMagnitude)) { simd_min($0, $1) }
        let mx = tum.reduce(SIMD3<Float>(repeating: -.greatestFiniteMagnitude)) { simd_max($0, $1) }
        let kayma = SIMD3<Float>((mn.x + mx.x) / 2, mn.y, (mn.z + mx.z) / 2)
        s.rootNode.enumerateHierarchy { n, _ in
            n.geometry?.materials.forEach { if $0.lightingModel == .constant { $0.lightingModel = .lambert } }
        }
        s.background.contents = UIColor(red: 0.78, green: 0.86, blue: 0.95, alpha: 1)
        let gunes = SCNNode()
        gunes.light = SCNLight()
        gunes.light?.type = .directional
        gunes.light?.intensity = 900
        gunes.simdEulerAngles = SIMD3<Float>(-.pi / 3, .pi / 5, 0)
        s.rootNode.addChildNode(gunes)
        let ortam = SCNNode()
        ortam.light = SCNLight()
        ortam.light?.type = .ambient
        ortam.light?.intensity = 350
        s.rootNode.addChildNode(ortam)
        // Çevre: alanın dışı çim, ufka kadar
        let zeminDisi = SCNNode(geometry: SCNFloor())
        if let f = zeminDisi.geometry as? SCNFloor {
            f.reflectivity = 0
            f.firstMaterial?.diffuse.contents = UIColor(red: 0.42, green: 0.55, blue: 0.32, alpha: 1)
            f.firstMaterial?.lightingModel = .lambert
        }
        zeminDisi.name = "cevre"
        zeminDisi.position = SCNVector3(0, -0.02, 0)
        s.rootNode.addChildNode(zeminDisi)
        return (s, kayma)
    }

    /// GPT görselinin plana düzeltilmiş hali, ölçülen sınırın şeklinde ve kotunda bir zemin olarak.
    /// `uv` görüntü düzeninde (v aşağı) döner: AR (RealityKit) bunu doğrudan, SceneKit/USDZ ters çevirerek kullanır.
    static func gptParcasi(_ k: OlcumKaydi, klasor: URL) -> BolgeKatmani.Parca? {
        guard let d = PlanGorseliMotoru.duzelt(k, klasor: klasor, enUzun: 1400) else { return nil }
        let e = Bolge.Eksen(sinir: k.sinir)
        let sinir = Bolge.saatTersi(k.sinir.map { e.plana($0.x, $0.z) })
        let ucgen = Kesim.ucgenle(sinir)
        guard ucgen.count >= 3 else { return nil }
        let zemin = BolgeKatmani.zemin(k)
        let gx = max(d.maxx - d.minx, 1e-6), gy = max(d.maxy - d.miny, 1e-6)
        var konum: [SIMD3<Float>] = [], uv: [SIMD2<Float>] = [], dizin: [UInt32] = []
        for p in ucgen {
            let w = e.dunyaya(p)
            konum.append(SIMD3<Float>(Float(w.x), Float(zemin.deger(w.x, w.z) + 0.005), Float(w.z)))
            uv.append(SIMD2<Float>(Float((p.x - d.minx) / gx), Float((d.maxy - p.y) / gy)))
            dizin.append(UInt32(dizin.count))
        }
        var parca = BolgeKatmani.Parca(konum: konum, uv: uv, dizin: dizin, doku: d.gorsel)
        parca.isik = true   // GPT görseli zaten ışıklı çizilmiş: sahnede/AR'da kararmasın, görseldeki gibi parlak dursun
        return parca
    }

    /// Aynı zemin, 3B/USDZ düzeninde (usdzZeminleri ile aynı dönüşüm).
    static func gptZemini(_ k: OlcumKaydi, klasor: URL) -> USDZDisa.Zemin? {
        guard let p = gptParcasi(k, klasor: klasor) else { return nil }
        return USDZDisa.Zemin(konum: p.konum, uv: p.uv.map { SIMD2<Float>($0.x, 1 - $0.y) }, dizin: p.dizin, doku: p.doku)
    }

    // MARK: - OBJ (SketchUp / Blender)

    /// OBJ + MTL + dokular (PNG) tek ZIP. Zemin yüzeyleri gerçek ölçüde, dokulu; birim metre, Y yukarı.
    /// SketchUp: Dosya → İçe aktar → OBJ (birim metre, "Y ve Z'yi değiştir" işaretli). Blender, 3ds Max doğrudan açar.
    static func obj(_ k: OlcumKaydi, ad: String, klasor: URL? = nil) throws -> URL {
        var zeminler = BolgeKatmani.usdzZeminleri(k)
        if let klasor, let g = gptZemini(k, klasor: klasor) { zeminler = [g] }
        guard !zeminler.isEmpty else {
            throw NSError(domain: "AlanOlcum", code: 1, userInfo: [NSLocalizedDescriptionKey: String(localized: "Dışa aktarılacak bölge yok. Önce 2 · Proje'de çiz.")])
        }
        let hedef = FileManager.default.temporaryDirectory.appendingPathComponent("\(ad) 3B", isDirectory: true)
        try? FileManager.default.removeItem(at: hedef)
        try FileManager.default.createDirectory(at: hedef, withIntermediateDirectories: true)
        // Merkez: yatayda ortada, en alçak nokta y = 0 (3B görünümle aynı)
        let tum = zeminler.flatMap(\.konum)
        let mn = tum.reduce(SIMD3<Float>(repeating: .greatestFiniteMagnitude)) { simd_min($0, $1) }
        let mx = tum.reduce(SIMD3<Float>(repeating: -.greatestFiniteMagnitude)) { simd_max($0, $1) }
        let kayma = SIMD3<Float>((mn.x + mx.x) / 2, mn.y, (mn.z + mx.z) / 2)
        var obj = "# Alan Ölçüm · \(k.ad) · metre, Y yukarı\nmtllib \(ad).mtl\n"
        var mtl = "# Alan Ölçüm\n"
        var v = 1, vt = 1
        for (i, z) in zeminler.enumerated() {
            let doku = "doku_\(i + 1).png"
            if let png = UIImage(cgImage: z.doku).pngData() { try png.write(to: hedef.appendingPathComponent(doku)) }
            mtl += "newmtl zemin_\(i + 1)\nKa 1 1 1\nKd 1 1 1\nKs 0 0 0\nd 1\nillum 1\nmap_Kd \(doku)\n\n"
            obj += "o zemin_\(i + 1)\nusemtl zemin_\(i + 1)\n"
            for p in z.konum { let q = p - kayma; obj += String(format: "v %.4f %.4f %.4f\n", q.x, q.y, q.z) }
            for t in z.uv { obj += String(format: "vt %.5f %.5f\n", t.x, t.y) }
            for f in stride(from: 0, to: z.dizin.count - 2, by: 3) {
                let a = Int(z.dizin[f]), b = Int(z.dizin[f + 1]), c = Int(z.dizin[f + 2])
                obj += "f \(v + a)/\(vt + a) \(v + b)/\(vt + b) \(v + c)/\(vt + c)\n"
            }
            v += z.konum.count; vt += z.uv.count
        }
        try obj.write(to: hedef.appendingPathComponent("\(ad).obj"), atomically: true, encoding: .utf8)
        try mtl.write(to: hedef.appendingPathComponent("\(ad).mtl"), atomically: true, encoding: .utf8)
        // Ağaç, bitki, mobilya modelleriyle tam sahne: USDZ (Blender, Reality Composer, iPhone'da Hızlı Bakış/AR açar).
        // Hata OBJ paketini bozmaz.
        let objeler: [USDZDisa.Obje] = (k.objeler ?? []).compactMap { o in
            Bundle.main.url(forResource: Kutuphane.eskiAdlar[o.tur] ?? o.tur, withExtension: "usdz").map {
                USDZDisa.Obje(dosya: $0, konum: SIMD3<Float>(Float(o.x), Float(o.y), Float(o.z)), aciDerece: Float(o.aci), boy: Float(o.boy))
            }
        }
        let tamSahne = (try? USDZDisa.yaz(zeminler: zeminler, objeler: objeler, hedef: hedef.appendingPathComponent("\(ad) sahne.usdz"))) != nil
        var oku = "SketchUp: Dosya > İçe aktar > OBJ. Seçenekler: birim Metre, 'Y ve Z eksenlerini değiştir' işaretli.\n" +
            "Blender / 3ds Max: doğrudan içe aktar. Dokular (PNG) aynı klasörde durmalı.\n"
        if tamSahne {
            oku += "'\(ad) sahne.usdz': zemin + ağaç/bitki/mobilya modelleriyle tam sahne. Blender (Dosya > İçe aktar > USD) ve iPhone'da doğrudan açılır.\n"
        }
        try oku.write(to: hedef.appendingPathComponent("BENIOKU.txt"), atomically: true, encoding: .utf8)
        return try Depo.zip(hedef)
    }

    // MARK: - Ölçülü plan görseli + istem

    /// Kuşbakışı plan: bölgeler malzeme renginde, kenar ölçüleri, köşe adları, lejant. GPT'ye "bu geometriyi koru" diye verilir.
    static func planGorseli(_ k: OlcumKaydi, kalemler: [Teklif.Kalem]) -> UIImage {
        let e = Bolge.Eksen(sinir: k.sinir)
        let o = k.olcekKatsayisi ?? 1
        let sinir = k.sinir.map { e.plana($0.x, $0.z) }
        let bolgeler = (k.bolgeler ?? []).map { b in (b, b.noktalar.filter { $0.count == 2 }.map { e.plana($0[0], $0[1]) }) }
        let W: CGFloat = 1400, cizimH: CGFloat = 1300
        let renkler = Dictionary((k.bolgeler ?? []).map { b in
            (Malzemeler.malzeme(b.malzeme).tamAd(ebat: b.ebatCm, renk: b.renk), DokuUretici.ortalamaRenk(Malzemeler.malzeme(b.malzeme), renk: b.renk))
        }, uniquingKeysWith: { a, _ in a })
        let lejant = kalemler.filter { $0.birim == "m²" }
        let H = cizimH + CGFloat(max(1, lejant.count)) * 44 + 60
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: f).image { c in
            let g = c.cgContext
            UIColor.white.setFill()
            g.fill(CGRect(x: 0, y: 0, width: W, height: H))
            guard sinir.count >= 3, let x0 = sinir.map(\.x).min(), let x1 = sinir.map(\.x).max(),
                  let y0 = sinir.map(\.y).min(), let y1 = sinir.map(\.y).max() else { return }
            let pay: CGFloat = 210
            let s = min((W - 2 * pay) / CGFloat(max(x1 - x0, 0.1)), (cizimH - 2 * pay) / CGFloat(max(y1 - y0, 0.1)))
            let ox = (W - CGFloat(x1 - x0) * s) / 2, oy = (cizimH - CGFloat(y1 - y0) * s) / 2
            func p(_ q: Bolge.N2) -> CGPoint { CGPoint(x: ox + CGFloat(q.x - x0) * s, y: cizimH - oy - CGFloat(q.y - y0) * s) }
            func yol(_ c: [Bolge.N2]) -> UIBezierPath {
                let b = UIBezierPath()
                guard let f = c.first else { return b }
                b.move(to: p(f)); c.dropFirst().forEach { b.addLine(to: p($0)) }; b.close(); return b
            }
            // Bölgeler: sınırla kırpılmış
            g.saveGState()
            yol(sinir).addClip()
            UIColor(white: 0.93, alpha: 1).setFill(); yol(sinir).fill()
            for (b, c) in bolgeler where c.count >= 3 {
                let m = Malzemeler.malzeme(b.malzeme)
                DokuUretici.ortalamaRenk(m, renk: b.renk).setFill()
                yol(c).fill()
                UIColor.black.withAlphaComponent(0.35).setStroke()
                let y = yol(c); y.lineWidth = 2; y.stroke()
            }
            g.restoreGState()
            // Sınır, köşe adları ve kenar ölçüleri
            UIColor(red: 0.1, green: 0.45, blue: 0.2, alpha: 1).setStroke()
            let sy = yol(sinir); sy.lineWidth = 6; sy.stroke()
            let yazi: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 30), .foregroundColor: UIColor.black]
            let olcuYazi: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 28), .foregroundColor: UIColor(red: 0.75, green: 0.1, blue: 0.1, alpha: 1),
                                                         .backgroundColor: UIColor.white.withAlphaComponent(0.85)]
            let mx = sinir.map(\.x).reduce(0, +) / Double(sinir.count), my = sinir.map(\.y).reduce(0, +) / Double(sinir.count)
            let ofs = 70 / Double(s)        // etiketler sınırdan ~70 piksel dışarıda
            for i in sinir.indices {
                let a = sinir[i], b = sinir[(i + 1) % sinir.count]
                let ad = "P\(i + 1)" as NSString
                let dx = a.x - mx, dy = a.y - my, l = max((dx * dx + dy * dy).squareRoot(), 1e-6)
                let q = p((a.x + dx / l * ofs, a.y + dy / l * ofs))
                let ab = ad.size(withAttributes: yazi)
                ad.draw(at: CGPoint(x: q.x - ab.width / 2, y: q.y - ab.height / 2), withAttributes: yazi)
                let uz = ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot() * o
                let orta = (x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                let ndx = orta.x - mx, ndy = orta.y - my, nl = max((ndx * ndx + ndy * ndy).squareRoot(), 1e-6)
                let m = p((orta.x + ndx / nl * ofs * 0.8, orta.y + ndy / nl * ofs * 0.8))
                let olcu = String(format: "%.2f m", uz) as NSString
                let ob = olcu.size(withAttributes: olcuYazi)
                olcu.draw(at: CGPoint(x: min(max(m.x - ob.width / 2, 8), W - ob.width - 8), y: min(max(m.y - ob.height / 2, 8), cizimH - ob.height - 8)),
                          withAttributes: olcuYazi)
            }
            // Lejant
            UIColor(white: 0.85, alpha: 1).setFill()
            g.fill(CGRect(x: 40, y: cizimH, width: W - 80, height: 2))
            var ly = cizimH + 20
            let lyazi: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 30, weight: .semibold), .foregroundColor: UIColor.black]
            for kal in lejant {
                (renkler[kal.ad] ?? .gray).setFill()
                UIBezierPath(roundedRect: CGRect(x: 60, y: ly + 4, width: 34, height: 30), cornerRadius: 6).fill()
                ("\(kal.ad) — \(String(format: "%.2f", kal.miktar)) m²" as NSString).draw(at: CGPoint(x: 110, y: ly), withAttributes: lyazi)
                ly += 44
            }
        }
    }

    /// GPT / Higgsfield için istem: geometri sabit, sadece görselleştirme.
    static func istem(_ k: OlcumKaydi, kalemler: [Teklif.Kalem]) -> String {
        let e = Bolge.Eksen(sinir: k.sinir)
        let o = k.olcekKatsayisi ?? 1
        let s = k.sinir.map { e.plana($0.x, $0.z) }
        var kenarlar: [String] = []
        for i in s.indices {
            let a = s[i], b = s[(i + 1) % s.count]
            let uz = ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot() * o
            kenarlar.append("P\(i + 1)–P\((i + 1) % s.count + 1) \(String(format: "%.2f", uz)) m")
        }
        let alan = Bolge.alan(s) * o * o
        let malzeme: [String] = kalemler.map { km in
            km.birim == "m²" ? "\(km.ad): \(String(format: "%.2f", km.miktar)) m²" : "\(km.ad): \(String(format: "%g", km.miktar)) \(km.birim)"
        }
        return """
        Ekteki kuşbakışı plan, ölçülmüş gerçek bir bahçedir. Plandaki sınır şeklini, köşe sırasını (P1…P\(s.count)), kenar oranlarını ve renkli bölgelerin yerini ve şeklini BİREBİR koru; hiçbir bölgeyi taşıma, büyütme ya da yeni yürüme yolu ekleme.
        Toplam alan \(String(format: "%.2f", alan)) m². Kenarlar: \(kenarlar.joined(separator: ", ")).
        Bölgeler ve malzemeler: \(malzeme.joined(separator: "; ")).
        Bu planı fotogerçekçi, tam tepeden (kuşbakışı, ortografik) bir peyzaj görseline çevir: aynı çerçeve, aynı oranlar, akşamüstü yumuşak ışık, gerçek doku ve gölgeler. Yazı, ölçü ve etiketleri görselden kaldır.

        Görseli ürettikten sonra, görselde kullandığın HER malzemenin ölçülü listesini ver (metraj):
        • Sert zemin (karo, taş, deck…), çim, bitki yatağı (malç/toprak), çakıl gibi her yüzey m² olarak. Bu yüzeylerin toplamı tam \(String(format: "%.2f", alan)) m² olmalı.
        • Bitkiler tür adıyla (Türkçe ve Latince), adet olarak; boyu ya da saksı/kap ölçüsü varsa adın içinde yaz.
        • Ağaç, saksı, mobilya, aydınlatma, su ögesi adet olarak; bordür ve kenar şeritleri metre olarak.
        Listeyi tam olarak bu biçimde ver, başka açıklama ekleme:
        MALZEME LİSTESİ
        Malzeme adı | miktar | birim
        ...
        LİSTE SONU
        """
    }
}
