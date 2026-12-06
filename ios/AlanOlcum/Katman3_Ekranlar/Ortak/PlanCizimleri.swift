import AlanCekirdek
import SwiftUI
import UIKit

// Ortak plan çizimleri: halihazır planı ekranda ve PDF'te aynı çizim.

extension OlcumKaydi {
    /// Kaydı kuşbakışı plana çevirir.
    var plan: Plan {
        func n(_ k: KayitliNokta) -> Nokta { Nokta(k.x, k.y, k.z) }
        return Plan(sinir: zip(noktalar, sinir).map { ($0.ad, $1) },
                    kotNoktalari: (kotNoktalari ?? []).map { ($0.ad, n($0)) },
                    sifir: sifir.map(n),
                    kapali: kapali,
                    otoKotlar: (otoKotlar ?? []).map { Nokta($0[0], $0[1], $0[2]) },
                    olcek: olcekKatsayisi ?? 1)
    }

    /// Dosya adı için güvenli ad.
    var dosyaAdi: String {
        let izinli = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " _-"))
        let temiz = String(ad.unicodeScalars.filter { izinli.contains($0) }).trimmingCharacters(in: .whitespaces)
        return temiz.isEmpty ? "olcum" : temiz
    }
}

struct FotoKucuk: View {
    let url: URL
    var body: some View {
        Group {
            if let g = UIImage(contentsOfFile: url.path) { Image(uiImage: g).resizable().scaledToFill() } else { Color.gray.opacity(0.2) }
        }
        .frame(width: 54, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

/// Ekrandaki kuşbakışı plan önizlemesi.
struct PlanCizimi: View {
    let plan: Plan
    var body: some View {
        Canvas { ctx, boyut in
            PlanCizer.ciz(plan, ctx: &ctx, alan: CGRect(origin: .zero, size: boyut), koyu: false)
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// Planı bir dikdörtgene ölçekleyip çizer (ekran ve PDF aynı çizimi kullanır).
enum PlanCizer {
    static func donusum(_ plan: Plan, alan: CGRect) -> (Double, Double) -> CGPoint {
        let (u0, v0, u1, v1) = plan.kutu
        let pay: CGFloat = 60
        let w = max(u1 - u0, 0.5), h = max(v1 - v0, 0.5)
        let olcek = min((alan.width - 2 * pay) / w, (alan.height - 2 * pay) / h)
        let ox = alan.minX + (alan.width - CGFloat(w) * olcek) / 2
        let oy = alan.minY + (alan.height - CGFloat(h) * olcek) / 2
        // v yukarı → ekranda yukarı (y aşağı büyüdüğü için ters çevir)
        return { u, v in CGPoint(x: ox + CGFloat(u - u0) * olcek, y: oy + CGFloat(v1 - v) * olcek) }
    }

    static func ciz(_ plan: Plan, ctx: inout GraphicsContext, alan: CGRect, koyu: Bool) {
        let t = donusum(plan, alan: alan)
        let yesil = Color(red: 0.1, green: 0.55, blue: 0.3)
        if plan.sinir.count >= 2 {
            var yol = Path()
            yol.move(to: t(plan.sinir[0].u, plan.sinir[0].v))
            for p in plan.sinir.dropFirst() { yol.addLine(to: t(p.u, p.v)) }
            if plan.kapali { yol.closeSubpath(); ctx.fill(yol, with: .color(yesil.opacity(0.08))) }
            ctx.stroke(yol, with: .color(yesil), lineWidth: 2)
        }
        // Etiketler çizgiye binmesin: şeklin ağırlık merkezinden dışa doğru itilir.
        let n = Double(max(plan.sinir.count, 1))
        let orta = t(plan.sinir.map(\.u).reduce(0, +) / n, plan.sinir.map(\.v).reduce(0, +) / n)
        func disari(_ p: CGPoint, _ mesafe: CGFloat) -> CGPoint {
            let dx = p.x - orta.x, dy = p.y - orta.y, l = max(hypot(dx, dy), 0.001)
            return CGPoint(x: p.x + dx / l * mesafe, y: p.y + dy / l * mesafe)
        }
        for (a, b, l) in plan.kenarlar {
            let pa = t(a.u, a.v), pb = t(b.u, b.v)
            let m = CGPoint(x: (pa.x + pb.x) / 2, y: (pa.y + pb.y) / 2)
            // kenara dik, dışa bakan yön
            var nx = -(pb.y - pa.y), ny = pb.x - pa.x
            let nl = max(hypot(nx, ny), 0.001); nx /= nl; ny /= nl
            if (m.x - orta.x) * nx + (m.y - orta.y) * ny < 0 { nx = -nx; ny = -ny }
            ctx.draw(Text(Bicim.metre(l)).font(.system(size: 11, weight: .semibold)).foregroundColor(.black),
                     at: CGPoint(x: m.x + nx * 16, y: m.y + ny * 12))
        }
        for p in plan.sinir {
            let c = t(p.u, p.v)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)), with: .color(yesil))
            ctx.draw(Text("\(p.ad) \(Zemin.kotMetni(p.kot))").font(.system(size: 9)).foregroundColor(.gray), at: disari(c, 22))
        }
        for p in plan.kotNoktalari {
            let c = t(p.u, p.v)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)), with: .color(.blue))
            ctx.draw(Text(Zemin.kotMetni(p.kot)).font(.system(size: 10, weight: .medium)).foregroundColor(.blue), at: CGPoint(x: c.x, y: c.y - 10))
        }
        if let z = plan.sifir {
            let c = t(z.u, z.v)
            var ucgen = Path()
            ucgen.move(to: CGPoint(x: c.x, y: c.y - 6)); ucgen.addLine(to: CGPoint(x: c.x + 6, y: c.y + 5)); ucgen.addLine(to: CGPoint(x: c.x - 6, y: c.y + 5)); ucgen.closeSubpath()
            ctx.fill(ucgen, with: .color(.orange))
            ctx.draw(Text("±0.00").font(.system(size: 10, weight: .bold)).foregroundColor(.orange), at: CGPoint(x: c.x + 22, y: c.y - 10))
        }
    }
}

/// A4 yatay PDF: başlık, kotlu plan, ölçü tablosu, doğrulama ve (varsa) hafriyat.
enum PlanPDF {
    @MainActor static func olustur(_ k: OlcumKaydi, hedefKot: Double?) -> Data {
        let sayfa = CGRect(x: 0, y: 0, width: 842, height: 595)
        let p = k.plan
        return UIGraphicsPDFRenderer(bounds: sayfa).pdfData { r in
            r.beginPage()
            let cg = r.cgContext
            let baslik: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 18)]
            let normal: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 10)]
            let kalin: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 10)]
            let f = DateFormatter()
            f.dateStyle = .long
            f.timeStyle = .short
            (k.ad as NSString).draw(at: CGPoint(x: 30, y: 24), withAttributes: baslik)
            ("Kotlu plan · \(f.string(from: k.tarih))" as NSString).draw(at: CGPoint(x: 30, y: 48), withAttributes: normal)

            // Plan çizimi (sol)
            let planAlani = CGRect(x: 30, y: 70, width: 560, height: 495)
            cg.setStrokeColor(UIColor.lightGray.cgColor)
            cg.stroke(planAlani)
            var hv = HalihazirCizim.veri(k)
            hv.analiz = ProjeHesap.analiz(k)
            let cizici = ImageRenderer(content: HalihazirPlanGorunumu(veri: hv)
                .frame(width: planAlani.width, height: planAlani.height)
                .environment(\.colorScheme, .light))
            cizici.scale = 3
            let gorsel = cizici.uiImage ?? UIImage()
            gorsel.draw(in: planAlani)

            // Bilgi sütunu (sağ)
            var y: CGFloat = 76
            func yaz(_ m: String, _ a: [NSAttributedString.Key: Any] = normal) {
                (m as NSString).draw(in: CGRect(x: 606, y: y, width: 210, height: 40), withAttributes: a)
                y += 15
            }
            yaz("ÖLÇÜLER", kalin)
            yaz("Köşe: \(p.sinir.count)")
            yaz("Çevre (plan): \(Bicim.metre(p.cevre))")
            if p.kapali { yaz("Alan (plan): \(Bicim.metrekare(p.alan))") }
            yaz("Sıfır noktası: " + (k.sifir == nil ? "P1 (±0.00)" : "işaretli (±0.00)"))
            y += 8
            yaz("KENARLAR", kalin)
            for (a, b, l) in p.kenarlar {
                var m = "\(a.ad)–\(b.ad): \(Bicim.metre(l))"
                if let e = k.kenarlar?.first(where: { $0.ad == "\(a.ad)–\(b.ad)" }), let s = e.seritM {
                    m += String(format: "  (şerit %.2f, %+.1f cm)", s, (e.yatayM - s) * 100)
                }
                yaz(m)
            }
            y += 8
            yaz("KOTLAR", kalin)
            for n in p.sinir + p.kotNoktalari { yaz("\(n.ad): \(Zemin.kotMetni(n.kot))") }
            if let h = hedefKot, let s = Hafriyat.hesapla(p, hedefKot: h) {
                y += 8
                yaz("HAFRİYAT / DOLGU (hedef \(Zemin.kotMetni(h)))", kalin)
                yaz(String(format: "Kazı: %.2f m³", s.kaziM3))
                yaz(String(format: "Dolgu: %.2f m³", s.dolguM3))
            }
            ("Alan Ölçüm · ARKit ölçümü; kotlar sıfır noktasına göredir (m)." as NSString)
                .draw(at: CGPoint(x: 30, y: 572), withAttributes: [.font: UIFont.systemFont(ofSize: 8), .foregroundColor: UIColor.gray])
        }
    }
}

/// Halihazır planı (mevcut ögeler, fotoğraf noktaları, su yönü dahil) — PDF için beyaz zeminde.
struct HalihazirPlanGorunumu: View {
    let veri: HalihazirCizim.Veri
    var body: some View {
        GeometryReader { geo in
            let d = PlanDonusum(plan: veri.plan, boyut: geo.size)
            Canvas { ctx, _ in HalihazirCizim.ciz(ctx, veri, d) }
        }
        .background(Color.white)
    }
}
