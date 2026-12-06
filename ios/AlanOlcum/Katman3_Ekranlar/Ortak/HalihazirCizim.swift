import AlanCekirdek
import SwiftUI

/// Plan koordinatı (u, v metre) ↔ ekran. Kuzey yukarı değil, P1→P2 sağa (ölçüm ekseni).
struct PlanDonusum {
    let u0: Double, v1: Double, olcek: Double, ox: Double, oy: Double

    init(plan: Plan, boyut: CGSize, pay: Double = 44) {
        let (a, b, c, d) = plan.kutu
        let w = max(c - a, 0.5), h = max(d - b, 0.5)
        olcek = max(0.0001, min((Double(boyut.width) - 2 * pay) / w, (Double(boyut.height) - 2 * pay) / h))
        u0 = a; v1 = d
        ox = (Double(boyut.width) - w * olcek) / 2
        oy = (Double(boyut.height) - h * olcek) / 2
    }

    func ekran(_ p: Bolge.N2) -> CGPoint { CGPoint(x: ox + (p.x - u0) * olcek, y: oy + (v1 - p.y) * olcek) }
    func plan(_ q: CGPoint) -> Bolge.N2 { ((Double(q.x) - ox) / olcek + u0, v1 - (Double(q.y) - oy) / olcek) }
}

/// Halihazır, proje ve altyapı katmanlarını aynı planda çizer (Halihazır ve Altyapı ekranları kullanır).
enum HalihazirCizim {
    struct MevcutOge { let id: String; let tur: MevcutTur; let noktalar: [Bolge.N2] }
    struct Foto { let ad: String; let konum: Bolge.N2; let yon: Bolge.N2 }
    struct BolgeCizim { let renk: Color; let cokgen: [Bolge.N2] }

    struct Veri {
        var plan: Plan
        var mevcut: [MevcutOge] = []
        var fotolar: [Foto] = []
        var bolgeler: [BolgeCizim] = []
        var altyapi: Altyapi.Sonuc?
        var analiz: Arazi.Analiz?
    }

    static func veri(_ k: OlcumKaydi, bolgelerle: Bool = false) -> Veri {
        let c = ProjeHesap.planCevir(k)
        var v = Veri(plan: k.plan)
        v.mevcut = (k.mevcut ?? []).compactMap { m in
            guard let t = MevcutTur(rawValue: m.tur) else { return nil }
            return MevcutOge(id: m.id, tur: t, noktalar: m.noktalar.filter { $0.count == 2 }.map { c($0[0], $0[1]) })
        }
        v.fotolar = (k.fotograflar ?? []).compactMap { f in
            let d = f.kameraDunya
            guard d.count == 16 else { return nil }
            let p = c(d[12], d[14]), q = c(d[12] - d[8], d[14] - d[10])
            let dx = q.x - p.x, dy = q.y - p.y, l = max((dx * dx + dy * dy).squareRoot(), 1e-6)
            return Foto(ad: f.ad, konum: p, yon: (dx / l, dy / l))
        }
        if bolgelerle {
            v.bolgeler = (k.bolgeler ?? []).map { b in
                BolgeCizim(renk: Color(DokuUretici.ortalamaRenk(Malzemeler.malzeme(b.malzeme), renk: b.renk)),
                           cokgen: b.noktalar.filter { $0.count == 2 }.map { c($0[0], $0[1]) })
            }
        }
        return v
    }

    static func ciz(_ ctx: GraphicsContext, _ v: Veri, _ d: PlanDonusum, secili: String? = nil, gecici: [Bolge.N2] = []) {
        let p = v.plan
        let sinir: [Bolge.N2] = p.sinir.map { ($0.u, $0.v) }
        func yol(_ c: [Bolge.N2], kapali: Bool = true) -> Path {
            var y = Path()
            guard let f = c.first else { return y }
            y.move(to: d.ekran(f))
            for q in c.dropFirst() { y.addLine(to: d.ekran(q)) }
            if kapali { y.closeSubpath() }
            return y
        }
        let yesil = Color(red: 0.1, green: 0.55, blue: 0.3)
        let s = yol(sinir, kapali: p.kapali)
        ctx.fill(s, with: .color(yesil.opacity(0.08)))
        // Proje bölgeleri (soluk)
        for b in v.bolgeler where b.cokgen.count >= 3 {
            var k = ctx
            k.clip(to: s)
            k.fill(yol(b.cokgen), with: .color(b.renk.opacity(0.55)))
        }
        ctx.stroke(s, with: .color(yesil), lineWidth: 2.5)
        // Kenar ölçüleri
        let n = Double(max(sinir.count, 1))
        let orta = d.ekran((sinir.map(\.x).reduce(0, +) / n, sinir.map(\.y).reduce(0, +) / n))
        for (a, b, l) in p.kenarlar {
            let pa = d.ekran((a.u, a.v)), pb = d.ekran((b.u, b.v))
            let m = CGPoint(x: (pa.x + pb.x) / 2, y: (pa.y + pb.y) / 2)
            var nx = -(pb.y - pa.y), ny = pb.x - pa.x
            let nl = max(hypot(nx, ny), 0.001); nx /= nl; ny /= nl
            if (m.x - orta.x) * nx + (m.y - orta.y) * ny < 0 { nx = -nx; ny = -ny }
            ctx.draw(Text(Bicim.metre(l)).font(.system(size: 11, weight: .semibold)).foregroundColor(.primary),
                     at: CGPoint(x: m.x + nx * 14, y: m.y + ny * 12))
        }
        // Köşe kotları
        for q in p.sinir {
            let c = d.ekran((q.u, q.v))
            let dx = c.x - orta.x, dy = c.y - orta.y, l = max(hypot(dx, dy), 0.001)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3.5, y: c.y - 3.5, width: 7, height: 7)), with: .color(yesil))
            ctx.draw(Text("\(q.ad) \(Zemin.kotMetni(q.kot))").font(.system(size: 9, weight: .medium)).foregroundColor(.secondary),
                     at: CGPoint(x: c.x + dx / l * 24, y: c.y + dy / l * 14))
        }
        for q in p.kotNoktalari {
            let c = d.ekran((q.u, q.v))
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)), with: .color(.blue))
            ctx.draw(Text(Zemin.kotMetni(q.kot)).font(.system(size: 9, weight: .medium)).foregroundColor(.blue), at: CGPoint(x: c.x, y: c.y - 10))
        }
        if let z = p.sifir {
            let c = d.ekran((z.u, z.v))
            var u = Path()
            u.move(to: CGPoint(x: c.x, y: c.y - 6)); u.addLine(to: CGPoint(x: c.x + 6, y: c.y + 5)); u.addLine(to: CGPoint(x: c.x - 6, y: c.y + 5)); u.closeSubpath()
            ctx.fill(u, with: .color(.orange))
        }
        // Su akış yönü
        if let a = v.analiz, let f = a.akis {
            let m = d.ekran((sinir.map(\.x).reduce(0, +) / n, sinir.map(\.y).reduce(0, +) / n))
            let uzun = 46.0
            let uc = CGPoint(x: m.x + f.x * uzun, y: m.y - f.y * uzun)
            var ok = Path(); ok.move(to: m); ok.addLine(to: uc)
            ctx.stroke(ok, with: .color(.blue.opacity(0.75)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            let aci = atan2(Double(uc.y - m.y), Double(uc.x - m.x))
            var bas = Path()
            bas.move(to: uc)
            bas.addLine(to: CGPoint(x: uc.x - 10 * cos(aci - 0.5), y: uc.y - 10 * sin(aci - 0.5)))
            bas.move(to: uc)
            bas.addLine(to: CGPoint(x: uc.x - 10 * cos(aci + 0.5), y: uc.y - 10 * sin(aci + 0.5)))
            ctx.stroke(bas, with: .color(.blue.opacity(0.75)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            ctx.draw(Text(String(format: "su · %%%.1f", a.egimYuzde)).font(.system(size: 10, weight: .bold)).foregroundColor(.blue),
                     at: CGPoint(x: m.x, y: m.y + 12))
        }
        // Altyapı
        if let a = v.altyapi {
            if a.drenajHatti.count == 2 {
                ctx.stroke(yol(a.drenajHatti, kapali: false), with: .color(.blue), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                ctx.stroke(yol(a.drenajHatti, kapali: false), with: .color(.white), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            }
            for c in a.damlaBolgeleri {
                ctx.stroke(yol(c), with: .color(.cyan), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
            }
            if a.sulamaHatti.count > 1 {
                ctx.stroke(yol(a.sulamaHatti, kapali: false), with: .color(.cyan), style: StrokeStyle(lineWidth: 2.5, dash: [8, 4]))
            }
            for q in a.sprinkler {
                let c = d.ekran(q), r = 1.5 * d.olcek
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(.cyan.opacity(0.6)), lineWidth: 1)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8)), with: .color(.cyan))
            }
            if a.kablo.count > 1 {
                ctx.stroke(yol(a.kablo, kapali: false), with: .color(.yellow), style: StrokeStyle(lineWidth: 2.5, dash: [6, 3]))
            }
            for q in a.kablo {
                let c = d.ekran(q)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8)), with: .color(.yellow))
            }
        }
        // Mevcut ögeler
        for m in v.mevcut {
            let renk: Color = m.id == secili ? .red : (m.tur == .agac ? Color(red: 0.15, green: 0.5, blue: 0.2) : Color(white: 0.35))
            if m.tur.cizgi, m.noktalar.count >= 2 {
                ctx.stroke(yol(m.noktalar, kapali: false), with: .color(renk), style: StrokeStyle(lineWidth: 5, lineCap: .round))
            }
            if let q = m.noktalar.first {
                let c = d.ekran(q)
                if !m.tur.cizgi {
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - 13, y: c.y - 13, width: 26, height: 26)), with: .color(.white.opacity(0.9)))
                    ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 13, y: c.y - 13, width: 26, height: 26)), with: .color(renk), lineWidth: 2)
                    var g = ctx.resolve(Image(systemName: m.tur.simge))
                    g.shading = .color(renk)
                    ctx.draw(g, in: CGRect(x: c.x - 8, y: c.y - 8, width: 16, height: 16))
                }
                ctx.draw(Text(m.tur.kisaAd).font(.system(size: 9, weight: .semibold)).foregroundColor(renk), at: CGPoint(x: c.x, y: c.y + 20))
            }
        }
        // Fotoğraf noktaları (belge)
        for f in v.fotolar {
            let c = d.ekran(f.konum)
            let uc = CGPoint(x: c.x + f.yon.x * 16, y: c.y - f.yon.y * 16)
            var ok = Path(); ok.move(to: c); ok.addLine(to: uc)
            ctx.stroke(ok, with: .color(.purple), lineWidth: 2)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 6, y: c.y - 6, width: 12, height: 12)), with: .color(.purple))
            ctx.draw(Text(f.ad).font(.system(size: 9, weight: .bold)).foregroundColor(.purple), at: CGPoint(x: c.x, y: c.y - 13))
        }
        // Çizilmekte olan duvar
        if gecici.count >= 1 {
            for q in gecici { let c = d.ekran(q); ctx.fill(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(.red)) }
            if gecici.count >= 2 { ctx.stroke(yol(gecici, kapali: false), with: .color(.red), lineWidth: 3) }
        }
    }
}
