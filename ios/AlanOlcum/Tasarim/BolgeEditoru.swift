import AlanCekirdek
import SwiftUI
import UIKit

/// Planın üstünde tasarım: bölge çiz (serbest, dikdörtgen, daire, kenar şeridi, tüm alan, konseptten öneri),
/// malzeme / ebat / renk / yükseltme / bordür seç, köşeleri sürükle. Metraj ve teklif bölgelerden çıkar.
struct BolgeEditoru: View {
    let klasor: URL

    enum Mod: Equatable { case bos, serbest, dikdortgen, daire, kement, yol }

    @State private var kayit: OlcumKaydi?
    @State private var secili: String?
    @State private var mod: Mod = .bos
    @State private var cizim: [Bolge.N2] = []
    @State private var daireYaricap = 1.0
    @State private var suruklenen: Int?
    @State private var surukBasladi = false
    @State private var seritAcik = false
    @State private var seritKenar = 0
    @State private var seritGenislik = 0.6
    @State private var malzemeAcik = false
    @State private var alanlar: [Double] = []
    @State private var bilgi: String?
    @State private var oneriyor = false
    @State private var tumunuSil = false
    @State private var iz: [Bolge.N2] = []          // elle çizim / yol izi
    @State private var yolGenislik = 1.0
    @State private var bosDoldur = false
    @State private var ucBoyut = false
    @AppStorage("sonMalzeme") private var sonMalzeme = "porselen"

    private var eksen: Bolge.Eksen? { kayit.map { Bolge.Eksen(sinir: $0.sinir) } }
    private var sinirPlan: [Bolge.N2] { guard let k = kayit, let e = eksen else { return [] }; return k.sinir.map { e.plana($0.x, $0.z) } }
    private var bolgeler: [OlcumKaydi.KayitliBolge] { kayit?.bolgeler ?? [] }

    private func plan(_ b: OlcumKaydi.KayitliBolge) -> [Bolge.N2] {
        guard let e = eksen else { return [] }
        return b.noktalar.filter { $0.count == 2 }.map { e.plana($0[0], $0[1]) }
    }

    private var ipucu: String {
        switch mod {
        case .kement: return String(localized: "Parmağınla alanın çevresini çiz, bırakınca malzeme seç.")
        case .yol: return String(localized: "Parmağınla yolun ortasından çizgi çek. Genişlik: ") + "\(Int((yolGenislik * 100).rounded())) cm"
        case .serbest: return String(localized: "Köşelere sırayla dokun; ilk noktaya dokununca kapanır.")
        case .dikdortgen: return cizim.isEmpty ? String(localized: "Dikdörtgenin bir köşesine dokun.") : String(localized: "Karşı köşeye dokun.")
        case .daire: return String(localized: "Dairenin merkezine dokun.")
        case .bos:
            if bolgeler.isEmpty { return String(localized: "1. adım: açık renkli boş alana dokun, ana zemini seç (ör. karo).") }
            if secili != nil { return String(localized: "Seçili bölge: aşağıdan malzeme, ebat, renk, bordür. Köşeleri sürükle.") }
            return String(localized: "Kalem: alan çiz · Yol: çizgi çek · Bölgeye dokun: düzenle · Boş alana dokun: doldur")
        }
    }

    private var aracCubugu: some View {
        HStack(spacing: 8) {
            arac("Kalem", "pencil.tip", .kement)
            arac("Yol", "road.lanes", .yol)
            Menu {
                Button { ekle(sinirPlan) } label: { Label("Tüm alan", systemImage: "square.fill") }
                Button { seritKenar = 0; seritAcik = true } label: { Label("Kenar boyunca şerit", systemImage: "rectangle.split.1x2") }
                Button { secili = nil; cizim = []; mod = .dikdortgen } label: { Label("Dikdörtgen", systemImage: "rectangle") }
                Button { secili = nil; cizim = []; mod = .daire } label: { Label("Daire", systemImage: "circle") }
                Button { secili = nil; cizim = []; mod = .serbest } label: { Label("Köşe köşe çiz", systemImage: "point.topleft.down.to.point.bottomright.curvepath") }
            } label: { aracEtiket("Şekil", "square.on.circle", secili: [.dikdortgen, .daire, .serbest].contains(mod)) }
            Button { ucBoyut = true } label: { aracEtiket("3B", "cube", secili: false) }
                .disabled(bolgeler.isEmpty)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private func arac(_ ad: String, _ simge: String, _ m: Mod) -> some View {
        Button {
            secili = nil; cizim = []; iz = []
            mod = mod == m ? .bos : m
        } label: { aracEtiket(ad, simge, secili: mod == m) }
    }

    private func aracEtiket(_ ad: String, _ simge: String, secili: Bool) -> some View {
        VStack(spacing: 2) {
            Image(systemName: simge).font(.title3)
            Text(LocalizedStringKey(ad)).font(.caption2.weight(.semibold))
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(secili ? Color.green.opacity(0.35) : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
        .foregroundStyle(secili ? Color.green : Color.primary)
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(ipucu)
                .font(.footnote.weight(.semibold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(8)
                .background(Color.green.opacity(0.15))
            GeometryReader { geo in
                let d = Donusum(sinir: sinirPlan, ek: bolgeler.flatMap(plan) + cizim, boyut: geo.size)
                Canvas { ctx, _ in ciz(ctx, d) }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { g in surukle(g, d) }
                        .onEnded { g in birak(g, d) })
            }
            .frame(maxHeight: .infinity)
            .background(Color(.secondarySystemBackground))
            aracCubugu
            if mod == .yol {
                Stepper(value: $yolGenislik, in: 0.3...6, step: 0.1) { Text("Yol genişliği: \(Int((yolGenislik * 100).rounded())) cm").font(.footnote) }
                    .padding(.horizontal)
            }
            panel
                .frame(maxHeight: 330)
        }
        .navigationTitle("Tasarım")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { ekleMenusu }
        }
        .onAppear { kayit = try? Depo.oku(klasor) }
        .task(id: suruklenen == nil ? alanAnahtari : "surukleniyor") { if suruklenen == nil { await alanlariHesapla() } }
        .sheet(isPresented: $malzemeAcik) {
            MalzemeSecici { m in
                sonMalzeme = m.id
                if bosDoldur {
                    // Boş alanın tamamı: tüm sınır en alta ana zemin olarak eklenir (üstteki bölgeler örtmeye devam eder)
                    bosDoldur = false
                    if var k = kayit, let e = eksen {
                        let b = OlcumKaydi.KayitliBolge(id: UUID().uuidString, malzeme: m.id,
                                                        noktalar: sinirPlan.map { let w = e.dunyaya($0); return [w.x, w.z] })
                        k.bolgeler = [b] + (k.bolgeler ?? [])
                        kayit = k
                        kaydet()
                        secili = b.id
                    }
                } else if let id = secili {
                    degistir(id) { $0.malzeme = m.id; $0.ebatCm = nil; $0.renk = nil }
                }
                malzemeAcik = false
            }
        }
        .sheet(isPresented: $seritAcik) { seritSayfasi }
        .sheet(isPresented: $ucBoyut) { if let k = kayit { TasarimUcBoyut(kayit: k) } }
        .confirmationDialog("Tüm bölgeler silinsin mi?", isPresented: $tumunuSil, titleVisibility: .visible) {
            Button("Hepsini sil", role: .destructive) {
                guard var k = kayit else { return }
                k.bolgeler = []
                kayit = k
                secili = nil
                kaydet()
            }
        }
        .alert("Bilgi", isPresented: Binding(get: { bilgi != nil }, set: { if !$0 { bilgi = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(bilgi ?? "") }
    }

    // MARK: - Çizim

    struct Donusum {
        let s: Double, minx: Double, miny: Double, yuk: Double, pay: Double
        init(sinir: [Bolge.N2], ek: [Bolge.N2], boyut: CGSize) {
            let t = sinir + ek
            pay = 28
            let x0 = t.map(\.x).min() ?? 0, x1 = t.map(\.x).max() ?? 1, y0 = t.map(\.y).min() ?? 0, y1 = t.map(\.y).max() ?? 1
            s = min((Double(boyut.width) - 2 * pay) / max(x1 - x0, 0.5), (Double(boyut.height) - 2 * pay) / max(y1 - y0, 0.5))
            minx = x0; miny = y0; yuk = Double(boyut.height)
        }
        func ekran(_ p: Bolge.N2) -> CGPoint { CGPoint(x: pay + (p.x - minx) * s, y: yuk - pay - (p.y - miny) * s) }
        func plan(_ q: CGPoint) -> Bolge.N2 { ((Double(q.x) - pay) / s + minx, (yuk - pay - Double(q.y)) / s + miny) }
    }

    private func yol(_ c: [Bolge.N2], _ d: Donusum, kapali: Bool = true) -> Path {
        var p = Path()
        guard let f = c.first else { return p }
        p.move(to: d.ekran(f))
        for q in c.dropFirst() { p.addLine(to: d.ekran(q)) }
        if kapali { p.closeSubpath() }
        return p
    }

    private func ciz(_ ctx: GraphicsContext, _ d: Donusum) {
        let s = yol(sinirPlan, d)
        ctx.fill(s, with: .color(Color(white: 0.86)))                 // boş alan: açık renk
        if bolgeler.isEmpty || (alanlar.last ?? 0) > 0.3 {
            ctx.draw(Text("Boş alan — dokun, malzeme seç").font(.caption.weight(.semibold)).foregroundColor(.black.opacity(0.55)),
                     at: d.ekran(merkez(sinirPlan)))
        }
        for b in bolgeler {
            let c = plan(b)
            guard c.count >= 3 else { continue }
            let p = yol(c, d)
            let m = Malzemeler.malzeme(b.malzeme)
            if let (img, aralik) = DokuUretici.gorsel(m, ebat: b.ebatCm, renk: b.renk) {
                let olcek = aralik.0 * d.s / Double(img.width)
                ctx.fill(p, with: .tiledImage(Image(decorative: img, scale: 1), origin: d.ekran((0, 0)),
                                              sourceRect: CGRect(x: 0, y: 0, width: 1, height: 1), scale: CGFloat(olcek)))
            } else {
                ctx.fill(p, with: .color(Color(DokuUretici.ortalamaRenk(m, renk: b.renk))))
            }
            if (b.yukseklik ?? 0) > 0.015 { ctx.stroke(p, with: .color(.white), style: StrokeStyle(lineWidth: 4)) }
            if let bd = Malzemeler.bordur(b.bordur) {
                ctx.stroke(p, with: .color(Color(red: bd.renk.0, green: bd.renk.1, blue: bd.renk.2)), lineWidth: 3)
            }
            ctx.stroke(p, with: .color(b.id == secili ? .yellow : .black.opacity(0.35)), lineWidth: b.id == secili ? 2.5 : 1)
        }
        // Bölge etiketleri: ad + m²
        for (i, b) in bolgeler.enumerated() {
            let c = plan(b)
            guard c.count >= 3, i < alanlar.count, alanlar[i] > 0.4 else { continue }
            let m = Malzemeler.malzeme(b.malzeme)
            let ad = m.karo != nil ? m.tamAd(ebat: b.ebatCm, renk: nil) : m.ad
            let t = Text("\(ad)\n\(String(format: "%.1f", alanlar[i])) m²").font(.caption2.weight(.bold)).foregroundColor(.white)
            let p = d.ekran(merkez(c))
            ctx.fill(Path(roundedRect: CGRect(x: p.x - 62, y: p.y - 15, width: 124, height: 30), cornerRadius: 6), with: .color(.black.opacity(0.45)))
            ctx.draw(t, at: p)
        }
        ctx.stroke(s, with: .color(.green), lineWidth: 2)
        if !iz.isEmpty {
            let r = yol(iz, d, kapali: false)
            if mod == .yol {
                ctx.stroke(r, with: .color(.orange.opacity(0.45)), style: StrokeStyle(lineWidth: max(2, yolGenislik * d.s), lineCap: .round, lineJoin: .round))
            }
            ctx.stroke(r, with: .color(.red), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
        for (i, q) in sinirPlan.enumerated() {
            ctx.draw(Text("P\(i + 1)").font(.caption2).foregroundColor(.secondary), at: d.ekran(q) + CGPoint(x: 0, y: -12))
        }
        // Seçili bölgenin köşe tutamakları
        if let id = secili, let b = bolgeler.first(where: { $0.id == id }) {
            for q in plan(b) {
                let e = d.ekran(q)
                ctx.fill(Path(ellipseIn: CGRect(x: e.x - 6, y: e.y - 6, width: 12, height: 12)), with: .color(.yellow))
                ctx.stroke(Path(ellipseIn: CGRect(x: e.x - 6, y: e.y - 6, width: 12, height: 12)), with: .color(.black), lineWidth: 1)
            }
        }
        // Süren çizim
        if !cizim.isEmpty {
            ctx.stroke(yol(cizim, d, kapali: false), with: .color(.orange), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            for q in cizim { let e = d.ekran(q); ctx.fill(Path(ellipseIn: CGRect(x: e.x - 6, y: e.y - 6, width: 12, height: 12)), with: .color(.orange)) }
        }
    }

    // MARK: - Dokunma

    /// Yakındaki köşeye ya da sınır kenarına yapıştır (ekranda 14 pt).
    private func yapistir(_ q: CGPoint, _ d: Donusum, haric: (String, Int)? = nil) -> Bolge.N2 {
        var adaylar = sinirPlan + cizim
        for b in bolgeler {
            for (i, p) in plan(b).enumerated() where !(haric?.0 == b.id && haric?.1 == i) { adaylar.append(p) }
        }
        if let en = adaylar.min(by: { mesafe(d.ekran($0), q) < mesafe(d.ekran($1), q) }), mesafe(d.ekran(en), q) < 14 { return en }
        let p = d.plan(q)
        let s = sinirPlan
        for i in 0..<s.count {
            let a = s[i], b = s[(i + 1) % s.count]
            let dx = b.x - a.x, dy = b.y - a.y, l2 = dx * dx + dy * dy
            guard l2 > 1e-9 else { continue }
            let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / l2))
            let iz = (a.x + dx * t, a.y + dy * t)
            if mesafe(d.ekran(iz), q) < 10 { return iz }
        }
        return p
    }

    private func mesafe(_ a: CGPoint, _ b: CGPoint) -> Double { Double(hypot(a.x - b.x, a.y - b.y)) }

    private func merkez(_ c: [Bolge.N2]) -> Bolge.N2 {
        let a = Kesim.alanIsareti(c)
        guard abs(a) > 1e-9 else { return (c.map(\.x).reduce(0, +) / Double(max(c.count, 1)), c.map(\.y).reduce(0, +) / Double(max(c.count, 1))) }
        var cx = 0.0, cy = 0.0
        for k in 0..<c.count {
            let u = c[k], v = c[(k + 1) % c.count], t = u.x * v.y - v.x * u.y
            cx += (u.x + v.x) * t; cy += (u.y + v.y) * t
        }
        let m = (cx / (6 * a), cy / (6 * a))
        return Bolge.icinde(m, c) ? m : c[0]
    }

    private func surukle(_ g: DragGesture.Value, _ d: Donusum) {
        if mod == .kement || mod == .yol {
            let p = d.plan(g.location)
            if let son = iz.last, mesafe(d.ekran(son), g.location) < 4 { return }
            iz.append(p)
            return
        }
        if !surukBasladi {
            surukBasladi = true
            suruklenen = nil
            if mod == .bos, let id = secili, let b = bolgeler.first(where: { $0.id == id }) {
                suruklenen = plan(b).indices.first { mesafe(d.ekran(plan(b)[$0]), g.startLocation) < 22 }
            }
        }
        guard let k = suruklenen, let id = secili, let e = eksen, mesafe(g.startLocation, g.location) > 3 else { return }
        let p = yapistir(g.location, d, haric: (id, k))
        let w = e.dunyaya(p)
        guard var kk = kayit, var l = kk.bolgeler, let i = l.firstIndex(where: { $0.id == id }), k < l[i].noktalar.count else { return }
        l[i].noktalar[k] = [w.x, w.z]
        kk.bolgeler = l
        kayit = kk
    }

    private func birak(_ g: DragGesture.Value, _ d: Donusum) {
        defer { surukBasladi = false; suruklenen = nil }
        if mod == .kement || mod == .yol {
            let cizilen = iz, genislik = yolGenislik, kement = mod == .kement
            iz = []
            guard cizilen.count >= 2 else { return }
            let parcalar = kement
                ? Bolge.izgaraBolgesi(sinir: sinirPlan) { Bolge.icinde($0, cizilen) }
                : Bolge.izgaraBolgesi(sinir: sinirPlan) { Bolge.cizgiyeUzaklik($0, cizilen) <= genislik / 2 }
            guard !parcalar.isEmpty else { bilgi = String(localized: "Çizdiğin alan ölçülen sınırın içine düşmedi."); return }
            for p in parcalar { ekle(p, malzeme: kement ? sonMalzeme : "kilit_parke") }
            mod = .bos
            malzemeAcik = true          // çizdikten hemen sonra malzemesini seç
            return
        }
        if suruklenen != nil { kaydet(); return }
        guard mesafe(g.startLocation, g.location) < 8 else { return }
        let q = yapistir(g.location, d)
        switch mod {
        case .bos:
            let p = d.plan(g.location)
            secili = bolgeler.last { Bolge.icinde(p, plan($0)) }?.id
            if secili == nil, Bolge.icinde(p, sinirPlan) {
                bosDoldur = true
                malzemeAcik = true
            }
        case .serbest:
            if cizim.count >= 3, mesafe(d.ekran(cizim[0]), g.location) < 16 { bitir() } else { cizim.append(q) }
        case .dikdortgen:
            if let a = cizim.first { cizim = []; mod = .bos; ekle(Bolge.dikdortgen(a, q)) } else { cizim = [q] }
        case .daire:
            mod = .bos
            ekle(Bolge.daire(q, r: daireYaricap))
        case .kement, .yol:
            break
        }
    }

    private func bitir() {
        let c = cizim
        cizim = []
        mod = .bos
        if c.count >= 3 { ekle(c) }
    }

    // MARK: - Kayıt işlemleri

    private func ekle(_ c: [Bolge.N2], malzeme: String? = nil, renk: String? = nil, sec: Bool = true) {
        guard var k = kayit, let e = eksen, c.count >= 3, Bolge.alan(c) > 0.01 else { return }
        let b = OlcumKaydi.KayitliBolge(id: UUID().uuidString, malzeme: malzeme ?? sonMalzeme,
                                        noktalar: c.map { let w = e.dunyaya($0); return [w.x, w.z] }, renk: renk)
        k.bolgeler = (k.bolgeler ?? []) + [b]
        kayit = k
        kaydet()
        if sec { secili = b.id }
    }

    private func degistir(_ id: String, _ f: (inout OlcumKaydi.KayitliBolge) -> Void) {
        guard var k = kayit, var l = k.bolgeler, let i = l.firstIndex(where: { $0.id == id }) else { return }
        f(&l[i])
        k.bolgeler = l
        kayit = k
        kaydet()
    }

    private func kaydet() {
        guard let k = kayit else { return }
        do { try Depo.kaydet(k, klasor: klasor) } catch { bilgi = error.localizedDescription }
    }

    private func sil(_ id: String) {
        guard var k = kayit else { return }
        k.bolgeler = (k.bolgeler ?? []).filter { $0.id != id }
        kayit = k
        secili = nil
        kaydet()
    }

    private func tasi(_ id: String, yukari: Bool) {
        guard var k = kayit, var l = k.bolgeler, let i = l.firstIndex(where: { $0.id == id }) else { return }
        let j = yukari ? min(l.count - 1, i + 1) : max(0, i - 1)
        l.swapAt(i, j)
        k.bolgeler = l
        kayit = k
        kaydet()
    }

    private func kopyala(_ id: String) {
        guard let b = bolgeler.first(where: { $0.id == id }), var k = kayit else { return }
        var y = b
        y.id = UUID().uuidString
        y.noktalar = b.noktalar.map { [$0[0] + 0.3, $0[1] + 0.3] }
        k.bolgeler = (k.bolgeler ?? []) + [y]
        kayit = k
        secili = y.id
        kaydet()
    }

    private var alanAnahtari: String { bolgeler.map { "\($0.id)\($0.noktalar)" }.joined() }

    private func alanlariHesapla() async {
        let s = sinirPlan, b = bolgeler.map(plan)
        let o = kayit?.olcekKatsayisi ?? 1
        let a = await Task.detached { Bolge.gorunurAlanlar(sinir: s, bolgeler: b).map { $0 * o * o } }.value
        alanlar = a
    }

    // MARK: - Menü ve paneller

    private var ekleMenusu: some View {
        Menu {
            Button { ekle(sinirPlan) } label: { Label("Tüm alan", systemImage: "square.fill") }
            Button { seritKenar = 0; seritAcik = true } label: { Label("Kenar boyunca şerit (yatak, yol…)", systemImage: "rectangle.split.1x2") }
            Button { secili = nil; cizim = []; mod = .dikdortgen } label: { Label("Dikdörtgen (2 köşeye dokun)", systemImage: "rectangle") }
            Button { secili = nil; cizim = []; mod = .daire } label: { Label("Daire (merkeze dokun)", systemImage: "circle") }
            Button { secili = nil; cizim = []; mod = .serbest } label: { Label("Serbest çiz (köşelere dokun)", systemImage: "scribble") }
            let fotolar = (kayit?.konseptler ?? []).map(\.foto)
            if !fotolar.isEmpty {
                Menu {
                    ForEach(fotolar, id: \.self) { f in Button(f) { Task { await konseptOner(f) } } }
                } label: { Label("Konsept görselinden öner", systemImage: "wand.and.stars") }
            }
        } label: {
            Label("Bölge ekle", systemImage: "plus.circle.fill")
        }
    }

    @ViewBuilder private var panel: some View {
        List {
            if mod != .bos && mod != .kement && mod != .yol {
                Section {
                    switch mod {
                    case .serbest:
                        Text("Köşelere sırayla dokun. İlk noktaya dokununca ya da \"Bitti\" ile kapanır. Köşe ve kenarlara yapışır.").font(.footnote)
                        HStack {
                            Button("Geri al") { if !cizim.isEmpty { cizim.removeLast() } }.disabled(cizim.isEmpty)
                            Spacer()
                            Button("İptal", role: .cancel) { cizim = []; mod = .bos }
                            Button("Bitti") { bitir() }.bold().disabled(cizim.count < 3)
                        }
                        .buttonStyle(.borderless)
                    case .dikdortgen:
                        Text(cizim.isEmpty ? "Dikdörtgenin bir köşesine dokun." : "Karşı köşeye dokun.").font(.footnote)
                        Button("İptal", role: .cancel) { cizim = []; mod = .bos }
                    case .daire:
                        Stepper(value: $daireYaricap, in: 0.2...10, step: 0.1) { Text("Yarıçap: \(String(format: "%.1f", daireYaricap)) m") }
                        Text("Merkezine dokun (ör. ağaç çanağı, havuz, oturma adası).").font(.footnote)
                        Button("İptal", role: .cancel) { mod = .bos }
                    case .bos, .kement, .yol: EmptyView()
                    }
                }
            } else if let id = secili, let b = bolgeler.first(where: { $0.id == id }) {
                seciliPanel(b)
            } else {
                ozetPanel
            }
        }
        .listStyle(.insetGrouped)
    }

    @ViewBuilder private func seciliPanel(_ b: OlcumKaydi.KayitliBolge) -> some View {
        let m = Malzemeler.malzeme(b.malzeme)
        let i = bolgeler.firstIndex { $0.id == b.id } ?? 0
        Section {
            Button { malzemeAcik = true } label: {
                HStack {
                    Text("Malzeme"); Spacer()
                    Text(m.ad).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                }
            }
            if let karo = m.karo {
                Picker("Ebat (cm)", selection: Binding(get: { m.ebat(b.ebatCm) }, set: { e in degistir(b.id) { $0.ebatCm = e } })) {
                    ForEach(karo.ebatlar, id: \.self) { e in Text("\(Int(e[0]))×\(Int(e[1]))").tag(e) }
                }
            }
            if m.renkler.count > 1 {
                Picker("Renk", selection: Binding(get: { m.renk(b.renk).ad }, set: { r in degistir(b.id) { $0.renk = r } })) {
                    ForEach(m.renkler, id: \.ad) { r in Text(r.ad).tag(r.ad) }
                }
            }
            Stepper(value: Binding(get: { b.yukseklik ?? 0 }, set: { v in degistir(b.id) { $0.yukseklik = v < 0.01 ? nil : v } }),
                    in: 0...1.2, step: 0.05) {
                Text((b.yukseklik ?? 0) < 0.01 ? "Zemin seviyesinde" : "Yükseltilmiş: \(Int(((b.yukseklik ?? 0) * 100).rounded())) cm (yatak/basamak)")
            }
            Picker("Bordür", selection: Binding(get: { b.bordur ?? "" }, set: { v in degistir(b.id) { $0.bordur = v.isEmpty ? nil : v } })) {
                Text("Yok").tag("")
                ForEach(Malzemeler.bordurler) { bd in Text(bd.ad).tag(bd.id) }
            }
        } header: {
            Text(m.tamAd(ebat: b.ebatCm, renk: b.renk))
        } footer: {
            let a = i < alanlar.count ? alanlar[i] : Bolge.alan(plan(b))
            Text("Görünen alan: \(String(format: "%.2f", a)) m² · çevre \(String(format: "%.2f", Bolge.cevre(plan(b)))) m. Köşeleri sarı tutamaklardan sürükle.")
        }
        Section {
            HStack {
                Button { tasi(b.id, yukari: true) } label: { Label("Öne", systemImage: "square.3.layers.3d.top.filled") }
                Spacer()
                Button { tasi(b.id, yukari: false) } label: { Label("Arkaya", systemImage: "square.3.layers.3d.bottom.filled") }
                Spacer()
                Button { kopyala(b.id) } label: { Label("Kopyala", systemImage: "plus.square.on.square") }
            }
            .buttonStyle(.borderless)
            if b.noktalar.count > 8 {
                Button {
                    guard let e = eksen else { return }
                    let p = Bolge.sadelestir(plan(b), tolerans: 0.22)
                    degistir(b.id) { $0.noktalar = p.map { let w = e.dunyaya($0); return [w.x, w.z] } }
                } label: { Label("Köşeleri sadeleştir (\(b.noktalar.count) köşe)", systemImage: "wand.and.rays") }
            }
            Button(role: .destructive) { sil(b.id) } label: { Label("Bölgeyi sil", systemImage: "trash") }
            Button("Seçimi bırak") { secili = nil }
        }
    }

    @ViewBuilder private var ozetPanel: some View {
        Section {
            if bolgeler.isEmpty {
                Text("Sağ üstteki \"Bölge ekle\" ile başla: önce \"Tüm alan\"ı ana zemin yap (ör. karo), sonra üstüne çim, çakıl, yatak gibi bölgeler ekle. Üstteki bölge alttakini örter; metraj buna göre hesaplanır.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(Array(bolgeler.enumerated()), id: \.element.id) { i, b in
                Button { secili = b.id } label: {
                    HStack {
                        Circle().fill(Color(DokuUretici.ortalamaRenk(Malzemeler.malzeme(b.malzeme), renk: b.renk))).frame(width: 14, height: 14)
                        Text(Malzemeler.malzeme(b.malzeme).tamAd(ebat: b.ebatCm, renk: b.renk)).foregroundStyle(.primary)
                        Spacer()
                        Text(i < alanlar.count ? String(format: "%.2f m²", alanlar[i]) : "…").monospacedDigit().foregroundStyle(.secondary)
                    }
                }
            }
            if alanlar.count == bolgeler.count + 1, bolgeler.count > 0, alanlar.last! > 0.05 {
                HStack { Text("Tasarlanmamış alan").foregroundStyle(.secondary); Spacer(); Text(String(format: "%.2f m²", alanlar.last!)).monospacedDigit() }
            }
        } header: {
            Text("Bölgeler")
        }
        if !bolgeler.isEmpty {
            Section {
                NavigationLink {
                    TeklifEkrani(klasor: klasor, fotoAdi: kayit?.fotograflar?.first?.ad ?? "", baslangic: teklifKalemleri)
                } label: {
                    Label("Metraj ve fiyat teklifi", systemImage: "turkishlirasign.circle").font(.headline).foregroundStyle(.green)
                }
            } footer: {
                Text("Alanlar ölçülen plandan kesin hesaplanır (üst üste binen kısım bir kez sayılır). Sahada göster'de bölgeler gerçek ölçüsünde döşenmiş görünür.")
            }
        }
        if oneriyor { Section { HStack { ProgressView(); Text("Konsept görseli inceleniyor…") } } }
        if !bolgeler.isEmpty {
            Section {
                Button(role: .destructive) { tumunuSil = true } label: { Label("Tüm bölgeleri sil", systemImage: "trash") }
            }
        }
    }

    private var seritSayfasi: some View {
        NavigationStack {
            Form {
                Picker("Kenar", selection: $seritKenar) {
                    ForEach(0..<max(1, sinirPlan.count), id: \.self) { i in
                        Text("P\(i + 1)–P\((i + 1) % max(1, sinirPlan.count) + 1)").tag(i)
                    }
                }
                Stepper(value: $seritGenislik, in: 0.1...5, step: 0.05) { Text("Genişlik: \(Int((seritGenislik * 100).rounded())) cm") }
                Text("Ör. duvar dibine 60 cm bitki yatağı, çit boyunca 1 m çakıl, kenar boyunca yürüme yolu.").font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle("Kenar şeridi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("İptal") { seritAcik = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ekle") {
                        seritAcik = false
                        guard sinirPlan.count >= 3 else { return }
                        ekle(Bolge.kenarSeridi(sinirPlan, kenar: seritKenar, genislik: seritGenislik))
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Metraj kalemleri

    private var teklifKalemleri: [Teklif.Kalem] {
        var m2: [String: Double] = [:], sira: [String] = []
        var bordur: [String: Double] = [:]
        var yan = 0.0
        for (i, b) in bolgeler.enumerated() {
            let ad = Malzemeler.malzeme(b.malzeme).tamAd(ebat: b.ebatCm, renk: b.renk)
            if m2[ad] == nil { sira.append(ad) }
            m2[ad, default: 0] += i < alanlar.count ? alanlar[i] : Bolge.alan(plan(b))
            let c = Bolge.cevre(plan(b)) * (kayit?.olcekKatsayisi ?? 1)
            if let bd = Malzemeler.bordur(b.bordur) { bordur[bd.ad, default: 0] += c }
            if let h = b.yukseklik, h > 0.015 { yan += c * h }
        }
        var l = sira.map { Teklif.Kalem(ad: $0, miktar: (m2[$0]! * 100).rounded() / 100, birim: "m²", birimFiyat: 0) }
        l += bordur.keys.sorted().map { Teklif.Kalem(ad: $0, miktar: (bordur[$0]! * 100).rounded() / 100, birim: "m", birimFiyat: 0) }
        if yan > 0 { l.append(Teklif.Kalem(ad: String(localized: "Yükseltilmiş yatak / basamak yan yüzü"), miktar: (yan * 100).rounded() / 100, birim: "m²", birimFiyat: 0)) }
        let objeler = Dictionary(grouping: kayit?.objeler ?? [], by: { Kutuphane.oge($0.tur)?.ad ?? $0.tur })
        l += objeler.keys.sorted().map { Teklif.Kalem(ad: $0, miktar: Double(objeler[$0]!.count), birim: String(localized: "adet"), birimFiyat: 0) }
        return l
    }

    // MARK: - Konsept görselinden öneri

    /// Konsept görselindeki renk bölgelerini (fotoğrafın gördüğü zemin hücreleri) plana bölge olarak çıkarır.
    private func konseptOner(_ fotoAdi: String) async {
        guard let k = kayit, let foto = k.fotograflar?.first(where: { $0.ad == fotoAdi }),
              let kons = k.konseptler?.first(where: { $0.foto == fotoAdi }),
              let ham = UIImage(contentsOfFile: klasor.appendingPathComponent(kons.etkinDosya).path)?.cgImage,
              k.kapali else { bilgi = String(localized: "Bu fotoğraf için konsept ya da kapalı sınır yok."); return }
        oneriyor = true
        defer { oneriyor = false }
        let sonuc = await Task.detached { BolgeEditoru.oneriler(k: k, ham: ham, foto: foto) }.value
        guard var kk = kayit, let e = eksen, !sonuc.isEmpty else { bilgi = String(localized: "Konseptte ayırt edilebilir zemin bölgesi bulunamadı."); return }
        for (p, m, r) in sonuc {
            let n = p.map { q -> [Double] in let w = e.dunyaya(q); return [w.x, w.z] }
            kk.bolgeler = (kk.bolgeler ?? []) + [.init(id: UUID().uuidString, malzeme: m, noktalar: n, renk: r)]
        }
        kayit = kk
        kaydet()
        bilgi = String(localized: "Konseptten önerilen bölge:") + " \(sonuc.count). " + String(localized: "Her birine dokunup malzemesini ve köşelerini kontrol et.")
    }
}

extension BolgeEditoru {
    /// Konsept görselinden bölge önerileri (plan koordinatında): en yaygın malzeme tüm alanı kaplar (ana zemin),
    /// diğerleri sadeleştirilmiş adacıklar olarak üstüne gelir. Izgara plana hizalı, 25 cm.
    static func oneriler(k: OlcumKaydi, ham: CGImage, foto: OlcumKaydi.KayitliFoto) -> [([Bolge.N2], String, String?)] {
        let eksen = Bolge.Eksen(sinir: k.sinir)
        let sinir = k.sinir.map { eksen.plana($0.x, $0.z) }
        guard sinir.count >= 3 else { return [] }
        let zemin = BolgeKatmani.zemin(k)
        let gorsel = KonseptTemizleme.temiz(ham, kamera: foto.kamera, objeler: k.objeler ?? [])
        guard let ornek = PikselOrnekleyici(gorsel, enBoy: 640) else { return [] }
        let harita = Segmentasyon.calistir(gorsel)
        let h = 0.25
        let x0 = sinir.map(\.x).min()!, y0 = sinir.map(\.y).min()!
        let w = Int(((sinir.map(\.x).max()! - x0) / h).rounded(.up)), hh = Int(((sinir.map(\.y).max()! - y0) / h).rounded(.up))
        guard w > 0, hh > 0, w * hh < 400_000 else { return [] }
        var anahtarlar: [String] = []
        func dizin(_ a: String) -> Int { if let i = anahtarlar.firstIndex(of: a) { return i }; anahtarlar.append(a); return anahtarlar.count - 1 }
        var etiket = [Int](repeating: -1, count: w * hh)
        var renkKume: [Kumeleme.Renk] = [], renkHucre: [Int] = []
        for j in 0..<hh { for i in 0..<w {
            let c: Bolge.N2 = (x0 + (Double(i) + 0.5) * h, y0 + (Double(j) + 0.5) * h)
            guard Bolge.icinde(c, sinir) else { continue }
            let d = eksen.dunyaya(c)
            guard let (u, v) = foto.kamera.portreUV(Nokta(d.x, zemin.deger(d.x, d.z), d.z)), (0...1).contains(u), (0...1).contains(v) else { continue }
            let renk = ornek.renk(u: u, v: v)
            if let harita {
                guard let ad = harita.ad(u: u, v: v), let sec = Segmentasyon.malzeme(ad) else { continue }
                let r = sec.0 == "porselen" ? porselenRengi(renk) : sec.1
                etiket[j * w + i] = dizin("\(sec.0)|\(r ?? "")")
            } else {
                renkKume.append(renk); renkHucre.append(j * w + i)
            }
        } }
        if harita == nil, !renkKume.isEmpty {
            let merkezler = Kumeleme.kOrtalama(renkKume, k: 5).merkezler
            let esle: [Int: String] = [0: "cim_rulo|", 2: "malc|", 3: "deck_mese|", 4: "beton|"]
            for (n, r) in renkKume.enumerated() {
                let uzak: [Double] = merkezler.map { m in let dd = r - m; return (dd * dd).sum() }
                guard let e = uzak.indices.min(by: { uzak[$0] < uzak[$1] }) else { continue }
                let t = MetrajEkrani.tahminSirasi(merkezler[e])
                etiket[renkHucre[n]] = dizin(esle[t] ?? "porselen|" + porselenRengi(merkezler[e]))
            }
        }
        etiket = Bolge.cogunlukSuzgeci(etiket, w: w, h: hh, gecis: 3)
        var sayim: [Int: Int] = [:]
        for e in etiket where e >= 0 { sayim[e, default: 0] += 1 }
        guard let ana = sayim.max(by: { $0.value < $1.value })?.key else { return [] }
        func ayir(_ a: String) -> (String, String?) {
            let p = a.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            return (p[0], p.count > 1 && !p[1].isEmpty ? p[1] : nil)
        }
        let (am, ar) = ayir(anahtarlar[ana])
        var l: [([Bolge.N2], String, String?)] = [(sinir, am, ar)]
        for (e, n) in sayim.sorted(by: { $0.value > $1.value }) where e != ana && Double(n) * h * h >= 0.75 {
            var hucre = Set<[Int]>()
            for idx in etiket.indices where etiket[idx] == e { hucre.insert([idx % w, idx / w]) }
            let (m, r) = ayir(anahtarlar[e])
            for c in Bolge.hucrelerdenCokgen(hucre, h: h) where Bolge.alan(c) >= 0.75 {
                let p = Bolge.sadelestir(c.map { (x0 + $0.x, y0 + $0.y) }, tolerans: 0.22)
                l.append((p, m, r))
            }
        }
        return l
    }

    /// Döşeme rengini konseptteki ortalama renge göre seç.
    static func porselenRengi(_ c: Kumeleme.Renk) -> String {
        let p = (c.x + c.y + c.z) / 3
        if c.x > c.z * 1.12 && p > 0.4 { return String(localized: "Bej") }
        if p > 0.62 { return String(localized: "Açık gri") }
        if p < 0.2 { return String(localized: "Antrasit") }
        return String(localized: "Orta gri")
    }
}

private extension CGPoint {
    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
}

/// Malzeme seçimi: gruplu liste, doku önizlemeli.
struct MalzemeSecici: View {
    let sec: (Malzeme) -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(Malzeme.Grup.allCases) { g in
                    Section(g.ad) {
                        ForEach(Malzemeler.hepsi.filter { $0.grup == g }) { m in satir(m) }
                    }
                }
            }
            .navigationTitle("Malzeme")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func ebatMetni(_ k: Malzeme.Karo) -> String {
        let l: [String] = k.ebatlar.prefix(4).map { e in "\(Int(e[0]))×\(Int(e[1]))" }
        return String(localized: "Ebat seçilebilir:") + " " + l.joined(separator: ", ") + "…"
    }

    private func satir(_ m: Malzeme) -> some View {
        Button { sec(m) } label: {
            HStack(spacing: 12) {
                Onizleme(m: m).frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading) {
                    Text(m.ad).foregroundStyle(.primary)
                    if let k = m.karo { Text(ebatMetni(k)).font(.caption).foregroundStyle(.secondary) }
                }
            }
        }
    }

    struct Onizleme: View {
        let m: Malzeme
        @State private var img: UIImage?
        var body: some View {
            Group {
                if let img { Image(uiImage: img).resizable().scaledToFill() } else { Color.gray.opacity(0.3) }
            }
            .task {
                let m = m
                img = await Task.detached { DokuUretici.gorsel(m, ebat: nil, renk: nil).map { UIImage(cgImage: $0.0) } }.value
            }
        }
    }
}
