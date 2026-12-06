import AlanCekirdek
import SwiftUI
import UIKit

/// ADIM 2 · Proje. Halihazırın üstüne çizim; plan ekranı doldurur, altta 4 büyük araç: Zemin, Alan çiz, Yol çiz, GPT görseli.
/// Halihazırdaki mevcut ögeler (ağaç, duvar, rögar…) planda gri işaretle görünür.
/// Çizimin geometrisi Katman 0'da (`Cizim`, `Metraj`); bu ekran yalnızca dokunuşu alır ve gösterir.
struct BolgeEditoru: View {
    let klasor: URL

    enum Mod: Equatable { case bos, serbest, dikdortgen, daire, kement, yol, donati }

    @State private var kayit: OlcumKaydi?
    @State private var yeniler: [String] = []        // son çizimden çıkan parçalar: malzeme hepsine uygulanır
    @State private var gecmis: [[OlcumKaydi.KayitliBolge]] = []
    @State private var koseDuzenle = false
    @State private var ayrintiAcik = false
    @State private var gptAcik = false
    @State private var cikarBekliyor = false
    @State private var hesapliyor = false
    @State private var olcuGiris = false
    @State private var planAlti: PlanGorseliMotoru.Duzeltilmis?
    @State private var planAltiGoster = true
    @State private var olcuMetni = ""
    @State private var olcuHedef: String?            // nil: çizilecek yolun genişliği; dolu: o yol bölgesi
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
    @State private var donatiAday: String?          // GPT listesinden yerleştirilecek kalem
    @State private var seciliObje: String?          // taşınacak / silinecek donatı
    @State private var elleSecim: (tur: String, boy: Double)?   // kütüphaneden elle seçilen model
    @State private var objeSeciciAcik = false
    @AppStorage("sonMalzeme") private var sonMalzeme = "porselen"

    private var eksen: Bolge.Eksen? { kayit.map { Bolge.Eksen(sinir: $0.sinir) } }
    private var sinirPlan: [Bolge.N2] { guard let k = kayit, let e = eksen else { return [] }; return k.sinir.map { e.plana($0.x, $0.z) } }
    private var bolgeler: [OlcumKaydi.KayitliBolge] { kayit?.bolgeler ?? [] }

    private func plan(_ b: OlcumKaydi.KayitliBolge) -> [Bolge.N2] {
        guard let e = eksen else { return [] }
        return b.noktalar.filter { $0.count == 2 }.map { e.plana($0[0], $0[1]) }
    }

    private var ipucu: String {
        if hesapliyor { return String(localized: "Hesaplanıyor…") }
        switch mod {
        case .kement: return String(localized: "Parmağınla alanın çevresini çiz. Bırakınca malzemesini seçersin.")
        case .yol: return String(localized: "Yolun ortasından parmağını sürükle.") + " " + String(localized: "Genişlik:") + " \(Int((yolGenislik * 100).rounded())) cm"
        case .serbest: return String(localized: "Köşelere sırayla dokun; ilk noktaya dokununca kapanır.")
        case .dikdortgen: return cizim.isEmpty ? String(localized: "Dikdörtgenin bir köşesine dokun.") : String(localized: "Karşı köşeye dokun.")
        case .daire: return String(localized: "Dairenin merkezine dokun.")
        case .donati:
            if seciliObje != nil { return String(localized: "Donatı seçili: yeni yerine dokun ya da alttan sil.") }
            if donatiAday == "el", let e = elleSecim {
                return (Kutuphane.oge(e.tur)?.ad ?? e.tur) + ": " + String(localized: "planda yerine dokun.")
            }
            if let a = donatiAday, let k = kayit, let x = GptDonati.adaylar(k).first(where: { $0.id == a }) {
                return x.ad + ": " + String(localized: "görselde yerine dokun.")
            }
            return String(localized: "Alttan bir kalem seç, sonra GPT görselinde o kalemin yerine dokun. Model 3B'de ve sahada gerçek boyunda durur.")
        case .bos:
            if bolgeler.isEmpty, planAlti != nil { return String(localized: "GPT görseli oturdu. Alttaki düğmeyle bölgeleri çıkar (metraj buradan gelir).") }
            if bolgeler.isEmpty { return String(localized: "1 · \"Zemin\"e bas, ana zemini seç (ör. karo).  2 · Sonra yol ve alan çiz.") }
            if koseDuzenle { return String(localized: "Sarı köşeleri sürükle. Bitince \"Tamam\".") }
            if secili != nil { return String(localized: "Seçili bölge: alttan malzemesini değiştir ya da sil.") }
            return String(localized: "Alan çiz · Yol çiz · GPT görseli. Bölgeye dokun: seç.")
        }
    }

    private var aracCubugu: some View {
        HStack(spacing: 8) {
            Button {
                secili = nil; mod = .bos; bosDoldur = true; malzemeAcik = true
            } label: { aracEtiket("Zemin", "square.fill", secili: false) }
            arac("Alan çiz", "pencil.tip", .kement)
            arac("Yol çiz", "road.lanes", .yol)
            arac("Donatı", "cube", .donati)
            Button { secili = nil; mod = .bos; gptAcik = true } label: { aracEtiket("GPT görseli", "sparkles", secili: false) }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private func arac(_ ad: String, _ simge: String, _ m: Mod) -> some View {
        Button {
            secili = nil; cizim = []; iz = []; koseDuzenle = false; seciliObje = nil
            mod = mod == m ? .bos : m
            if mod == .donati, donatiAday == nil, let k = kayit {
                donatiAday = GptDonati.adaylar(k).first { GptDonati.yerlesen(k.objeler ?? [], $0) < $0.adet }?.id
            }
        } label: { aracEtiket(ad, simge, secili: mod == m) }
    }

    private func aracEtiket(_ ad: String, _ simge: String, secili: Bool) -> some View {
        VStack(spacing: 4) {
            Image(systemName: simge).font(.title2)
            Text(LocalizedStringKey(ad)).font(.footnote.weight(.semibold))
        }
        .frame(maxWidth: .infinity, minHeight: 62)
        .background(secili ? Color.green.opacity(0.35) : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
        .foregroundStyle(secili ? Color.green : Color.primary)
    }

    /// Seçili yolun ölçüsü: genişliğe dokun → yaz; − / + ile 10 cm adım. Uzunluk orta çizgiden.
    private func yolSatiri(_ b: OlcumKaydi.KayitliBolge, _ g: Double) -> some View {
        let uzunluk = eksen.map { e in Cizim.uzunluk((b.yolCizgisi ?? []).filter { $0.count == 2 }.map { e.plana($0[0], $0[1]) }) } ?? 0
        return HStack(spacing: 8) {
            Text("Genişlik").font(.subheadline)
            Button { olcuSor(b.id, g) } label: {
                Text("\(Int((g * 100).rounded())) cm").font(.headline).monospacedDigit()
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
            }
            Button { yolGenislikAyarla(b.id, g - 0.1) } label: { Image(systemName: "minus.circle.fill").font(.title2) }
            Button { yolGenislikAyarla(b.id, g + 0.1) } label: { Image(systemName: "plus.circle.fill").font(.title2) }
            Spacer()
            Text(String(format: String(localized: "Uzunluk %.2f m"), uzunluk)).font(.caption).foregroundStyle(.secondary)
        }
    }

    /// Plan altındaki tek satır: seçili bölge varsa onun işlemleri, yoksa özet + teklif.
    @ViewBuilder private var altSatir: some View {
        if koseDuzenle {
            Button("Tamam") { koseDuzenle = false }
                .buttonStyle(.borderedProminent).frame(maxWidth: .infinity).padding(8)
        } else if mod == .donati {
            donatiSatiri
        } else if let id = secili, let b = bolgeler.first(where: { $0.id == id }) {
            let m = Malzemeler.malzeme(b.malzeme)
            let i = bolgeler.firstIndex { $0.id == id } ?? 0
            VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button { yeniler = []; malzemeAcik = true } label: {
                    HStack(spacing: 8) {
                        Circle().fill(Color(DokuUretici.ortalamaRenk(m, renk: b.renk))).frame(width: 22, height: 22)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(m.tamAd(ebat: b.ebatCm, renk: b.renk)).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text(i < alanlar.count ? String(format: "%.2f m²", alanlar[i]) : "…").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                Button { ayrintiAcik = true } label: { Image(systemName: "slider.horizontal.3").font(.title3) }
                Button(role: .destructive) { sil(id) } label: { Image(systemName: "trash").font(.title3) }
                Button { secili = nil } label: { Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary) }
            }
            if let g = b.yolGenislik { yolSatiri(b, g) }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Color(.secondarySystemBackground))
        } else if mod == .yol {
            HStack {
                Text("Yol genişliği").font(.subheadline)
                Button { olcuSor(nil, yolGenislik) } label: {
                    Text("\(Int((yolGenislik * 100).rounded())) cm").font(.headline).monospacedDigit()
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
                }
                Spacer()
                Stepper("", value: $yolGenislik, in: 0.2...10, step: 0.1).labelsHidden()
            }
            .padding(.horizontal, 14).padding(.vertical, 6)
        } else if mod == .serbest || mod == .dikdortgen || mod == .daire {
            HStack {
                if mod == .daire {
                    Stepper(value: $daireYaricap, in: 0.2...10, step: 0.1) { Text("Yarıçap \(String(format: "%.1f", daireYaricap)) m").font(.subheadline) }
                }
                if mod == .serbest {
                    Button("Son noktayı sil") { if !cizim.isEmpty { cizim.removeLast() } }.disabled(cizim.isEmpty)
                    Spacer()
                    Button("Bitti") { bitir() }.bold().disabled(cizim.count < 3)
                }
                Spacer()
                Button("İptal", role: .cancel) { cizim = []; mod = .bos }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
        } else if bolgeler.isEmpty, planAlti != nil {
            Button { Task { await gorseldenOner() } } label: {
                Label("Görselden bölgeleri çıkar", systemImage: "wand.and.stars").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .disabled(oneriyor)
        } else if !bolgeler.isEmpty {
            HStack {
                let bos = alanlar.count == bolgeler.count + 1 ? alanlar.last! : 0
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(bolgeler.count) bölge").font(.subheadline.weight(.semibold))
                    if bos > 0.05 { Text(String(format: String(localized: "Boş kalan: %.2f m²"), bos)).font(.caption).foregroundStyle(.orange) }
                }
                Spacer()
                let toplam = alanlar.prefix(bolgeler.count).reduce(0, +)
                Text(String(format: String(localized: "Döşenen: %.2f m²"), toplam)).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(ipucu)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(10)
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
            .overlay(alignment: .topTrailing) {
                if hesapliyor || oneriyor { ProgressView().padding(10) }
            }
            altSatir
            aracCubugu
        }
        .navigationTitle("2 · Proje")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { geriAl() } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(gecmis.isEmpty)
                digerMenusu
            }
        }
        .onAppear { kayit = try? Depo.oku(klasor) }
        .task(id: kayit?.planGorseli?.koseler.description ?? "") { await altligiHazirla() }
        .task(id: suruklenen == nil ? alanAnahtari : "surukleniyor") { if suruklenen == nil { await alanlariHesapla() } }
        .sheet(isPresented: $malzemeAcik, onDismiss: { yeniler = []; bosDoldur = false }) {
            MalzemeSecici { m in malzemeSecildi(m); malzemeAcik = false }
        }
        .sheet(isPresented: $seritAcik) { seritSayfasi }
        .sheet(isPresented: $objeSeciciAcik) {
            ObjeSecici(hepsiBaslangic: true) { tur, boy in elleSecim = (tur, boy); donatiAday = "el"; seciliObje = nil }
        }
        .sheet(isPresented: $ucBoyut) { if let k = kayit { TasarimUcBoyut(kayit: k, klasor: klasor) } }
        .sheet(isPresented: $ayrintiAcik) {
            NavigationStack {
                List {
                    if let id = secili, let b = bolgeler.first(where: { $0.id == id }) { seciliPanel(b) }
                }
                .navigationTitle("Bölge ayrıntısı")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Bitti") { ayrintiAcik = false } } }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $gptAcik, onDismiss: {
            // GPT ekranında görsel oturtulmuş ya da liste alınmış olabilir: kaydı yeniden oku
            kayit = try? Depo.oku(klasor)
            // Görsel plana oturduysa ve henüz bölge yoksa: bölgeler kendiliğinden çıkarılır (adım tamamlanır)
            let otomatik = kayit?.planGorseli != nil && (kayit?.bolgeler ?? []).isEmpty
            if cikarBekliyor || otomatik { cikarBekliyor = false; Task { await gorseldenOner() } }
        }) {
            GptGorselEkrani(klasor: klasor) { cikarBekliyor = true }
        }
        .confirmationDialog("Tüm bölgeler silinsin mi?", isPresented: $tumunuSil, titleVisibility: .visible) {
            Button("Hepsini sil", role: .destructive) {
                guard var k = kayit else { return }
                kayitAl()
                k.bolgeler = []
                kayit = k
                secili = nil
                kaydet()
            }
        }
        .alert("Yol genişliği (cm)", isPresented: $olcuGiris) {
            TextField("ör. 120", text: $olcuMetni).keyboardType(.decimalPad)
            Button("Vazgeç", role: .cancel) {}
            Button("Uygula") { olcuUygula() }
        } message: { Text("Genişliği santimetre olarak yaz. Yol aynı çizgi üzerinde yeniden çizilir.") }
        .alert("Bilgi", isPresented: Binding(get: { bilgi != nil }, set: { if !$0 { bilgi = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(bilgi ?? "") }
    }

    /// Malzeme seçildi: Zemin düğmesi → ana zemin; yeni çizim → çizilen tüm parçalar; yoksa seçili bölge.
    private func malzemeSecildi(_ m: Malzeme) {
        sonMalzeme = m.id
        if bosDoldur {
            bosDoldur = false
            guard var k = kayit, let e = eksen else { return }
            kayitAl()
            var l = k.bolgeler ?? []
            let tumAlan = Bolge.alan(sinirPlan)
            if let ilk = l.first, abs(Bolge.alan(plan(ilk)) - tumAlan) < 0.02 * max(tumAlan, 1) {
                l[0].malzeme = m.id; l[0].ebatCm = nil; l[0].renk = nil      // ana zemin zaten var: malzemesi değişir
                secili = l[0].id
            } else {
                let b = OlcumKaydi.KayitliBolge(id: UUID().uuidString, malzeme: m.id,
                                                noktalar: sinirPlan.map { let w = e.dunyaya($0); return [w.x, w.z] })
                l.insert(b, at: 0)                                             // en alta: üstteki bölgeler örtmeye devam eder
                secili = b.id
            }
            k.bolgeler = l
            kayit = k
            kaydet()
            secili = nil
        } else if !yeniler.isEmpty {
            let ids = Set(yeniler)
            guard var k = kayit, var l = k.bolgeler else { return }
            for i in l.indices where ids.contains(l[i].id) { l[i].malzeme = m.id; l[i].ebatCm = nil; l[i].renk = nil }
            k.bolgeler = l
            kayit = k
            kaydet()
            secili = nil
        } else if let id = secili {
            degistir(id) { $0.malzeme = m.id; $0.ebatCm = nil; $0.renk = nil }
        }
        yeniler = []
    }

    // MARK: - Geri al

    private func kayitAl() {
        gecmis.append(bolgeler)
        if gecmis.count > 40 { gecmis.removeFirst() }
    }

    private func geriAl() {
        guard var k = kayit, let son = gecmis.popLast() else { return }
        k.bolgeler = son
        kayit = k
        secili = nil
        koseDuzenle = false
        kaydet()
    }

    // MARK: - Otomatik donatı

    private func donatiYerlestir() {
        guard var k = kayit else { return }
        let yeni = OtomatikDonati.yerlestir(k)
        k.objeler = (k.objeler ?? []).filter { !$0.id.hasPrefix(OtomatikDonati.onEk) } + yeni
        kayit = k
        kaydet()
        bilgi = yeni.isEmpty
            ? String(localized: "Yerleştirilecek uygun bölge bulunamadı (oturma alanı, bitki yatağı, yol ya da büyük çim).")
            : String(localized: "Yerleştirilen donatı:") + " \(yeni.count). " + String(localized: "Planda yuvarlak işaretler. Metraja adet olarak eklendi; 3B'de ve sahada görünür.")
    }

    private func donatiKaldir() {
        guard var k = kayit else { return }
        k.objeler = (k.objeler ?? []).filter { !$0.id.hasPrefix(OtomatikDonati.onEk) }
        kayit = k
        kaydet()
    }

    // MARK: - Kuşbakışı tasarım görseli

    private func altligiHazirla() async {
        guard let k = kayit, k.planGorseli != nil else { planAlti = nil; return }
        let kl = klasor
        planAlti = await Task.detached { PlanGorseliMotoru.duzelt(k, klasor: kl) }.value
    }

    private func gorseldenOner() async {
        guard let k = kayit, let g = k.planGorseli, let H = PlanGorseliMotoru.esleme(k),
              let ui = UIImage(contentsOfFile: klasor.appendingPathComponent(g.dosya).path),
              let img = PlanGorseliMotoru.dik(ui) else { return }
        oneriyor = true
        defer { oneriyor = false }
        var sonuc = await Task.detached {
            BolgeEditoru.oneriler(k: k, gorsel: img) { p in H.uygula(p).map { ($0.x, $0.y) } }
        }.value
        // Görselden çıkan her bölge, GPT listesinde aynı türden (sert döşeme / bitkili toprak / çakıl) yüzeyin adını alır:
        // yapay zekâ "döşeme" der, GPT "traverten" der. Tür tutmazsa görselin tahmini kalır.
        var yuzeyler = (k.gptMalzemeleri ?? []).filter { $0.birim == "m²" }.sorted { $0.miktar > $1.miktar }
        if sonuc.isEmpty, sinirPlan.count >= 3 {
            sonuc = [(sinirPlan, Self.malzemeTahmini(yuzeyler.first?.ad ?? ""), nil)]
        } else {
            for i in sonuc.indices {
                let tur = Self.yuzeyTuru(sonuc[i].1)
                if let j = yuzeyler.firstIndex(where: { Self.yuzeyTuru(Self.malzemeTahmini($0.ad)) == tur }) {
                    sonuc[i] = (sonuc[i].0, Self.malzemeTahmini(yuzeyler[j].ad), nil)
                    yuzeyler.remove(at: j)
                }
            }
        }
        guard var kk = kayit, let e = eksen, !sonuc.isEmpty else {
            bilgi = String(localized: "Görselde ayırt edilebilir zemin bölgesi bulunamadı. Alan çiz / Yol çiz ile görselin üstünden geç.")
            return
        }
        kayitAl()
        kk.bolgeler = sonuc.map { (p, m, r) in
            OlcumKaydi.KayitliBolge(id: UUID().uuidString, malzeme: m, noktalar: p.map { let w = e.dunyaya($0); return [w.x, w.z] }, renk: r)
        }
        kayit = kk
        kaydet()
        bilgi = String(localized: "Görselden çıkarılan bölge:") + " \(sonuc.count). " + String(localized: "Yanlış olanı seçip malzemesini değiştir ya da sil; Geri al ile hepsi geri döner.")
    }

    // MARK: - Yol genişliği (sonradan, elle yazılarak)

    /// Yolu aynı orta çizgiden yeni genişlikle yeniden üretir; malzeme, renk, bordür korunur.
    private func yolGenislikAyarla(_ id: String, _ g: Double) {
        guard var k = kayit, let e = eksen, var l = k.bolgeler,
              let b = l.first(where: { $0.id == id }), let cizgi = b.yolCizgisi, cizgi.count >= 1 else { return }
        let g = min(max(g, 0.2), 10)
        let merkez = cizgi.filter { $0.count == 2 }.map { e.plana($0[0], $0[1]) }
        let parcalar = Cizim.yol(iz: merkez, genislik: g, sinir: sinirPlan, yumusatilsin: false)
        guard !parcalar.isEmpty else { return }
        kayitAl()
        let grup = b.yolGrubu ?? b.id
        let yer = l.firstIndex { ($0.yolGrubu ?? $0.id) == grup } ?? l.count
        l.removeAll { ($0.yolGrubu ?? $0.id) == grup }
        var yeni: [OlcumKaydi.KayitliBolge] = []
        for p in parcalar {
            var y = b
            y.id = yeni.isEmpty ? b.id : UUID().uuidString     // seçim kaybolmasın
            y.noktalar = p.map { let w = e.dunyaya($0); return [w.x, w.z] }
            y.yolGenislik = g
            y.yolGrubu = grup
            yeni.append(y)
        }
        l.insert(contentsOf: yeni, at: min(yer, l.count))
        k.bolgeler = l
        kayit = k
        secili = b.id
        kaydet()
    }

    private func olcuSor(_ hedef: String?, _ g: Double) {
        olcuHedef = hedef
        olcuMetni = "\(Int((g * 100).rounded()))"
        olcuGiris = true
    }

    private func olcuUygula() {
        let t = olcuMetni.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let cm = Double(t), cm > 0 else { return }
        if let id = olcuHedef { yolGenislikAyarla(id, cm / 100) } else { yolGenislik = min(max(cm / 100, 0.2), 10) }
    }

    /// Çizimden çıkan parçaları ekler; hepsi seçili olur ve malzeme seçici açılır.
    private func yeniParcalar(_ parcalar: [[Bolge.N2]], varsayilan: String, yol: ([Bolge.N2], Double)? = nil) {
        guard var k = kayit, let e = eksen else { return }
        kayitAl()
        var ids: [String] = []
        let grup = UUID().uuidString
        for p in parcalar where p.count >= 3 && Bolge.alan(p) > 0.01 {
            var b = OlcumKaydi.KayitliBolge(id: UUID().uuidString, malzeme: varsayilan,
                                            noktalar: p.map { let w = e.dunyaya($0); return [w.x, w.z] })
            if let (merkez, g) = yol {
                b.yolCizgisi = merkez.map { let w = e.dunyaya($0); return [w.x, w.z] }
                b.yolGenislik = g
                b.yolGrubu = grup
            }
            k.bolgeler = (k.bolgeler ?? []) + [b]
            ids.append(b.id)
        }
        guard !ids.isEmpty else { return }
        kayit = k
        kaydet()
        secili = ids.last
        yeniler = ids
        mod = .bos
        malzemeAcik = true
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
        // Kuşbakışı tasarım görseli altlık: sınırla kırpılır, bölgeler yarı saydam üstüne çizilir
        var bctx = ctx
        if planAltiGoster, let a = planAlti {
            ctx.drawLayer { l in
                l.clip(to: s)
                let ust = d.ekran((a.minx, a.maxy)), alt = d.ekran((a.maxx, a.miny))
                l.draw(Image(decorative: a.gorsel, scale: 1), in: CGRect(x: ust.x, y: ust.y, width: alt.x - ust.x, height: alt.y - ust.y))
            }
            bctx.opacity = 0.45
        } else if bolgeler.isEmpty || (alanlar.last ?? 0) > 0.3 {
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
                bctx.fill(p, with: .tiledImage(Image(decorative: img, scale: 1), origin: d.ekran((0, 0)),
                                               sourceRect: CGRect(x: 0, y: 0, width: 1, height: 1), scale: CGFloat(olcek)))
            } else {
                bctx.fill(p, with: .color(Color(DokuUretici.ortalamaRenk(m, renk: b.renk))))
            }
            if (b.yukseklik ?? 0) > 0.015 { ctx.stroke(p, with: .color(.white), style: StrokeStyle(lineWidth: 4)) }
            if let bd = Malzemeler.bordur(b.bordur) {
                ctx.stroke(p, with: .color(Color(red: bd.renk.0, green: bd.renk.1, blue: bd.renk.2)), lineWidth: 3)
            }
            ctx.stroke(p, with: .color(b.id == secili ? .yellow : .black.opacity(0.35)), lineWidth: b.id == secili ? 2.5 : 1)
        }
        // Halihazırdaki mevcut ögeler (değişmez, referans): gri
        if let e = eksen {
            for m in kayit?.mevcut ?? [] {
                guard let t = MevcutTur(rawValue: m.tur) else { continue }
                let n = m.noktalar.filter { $0.count == 2 }.map { d.ekran(e.plana($0[0], $0[1])) }
                guard let ilk = n.first else { continue }
                if t.cizgi, n.count >= 2 {
                    var y = Path(); y.addLines(n)
                    ctx.stroke(y, with: .color(Color(white: 0.3)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                } else {
                    ctx.fill(Path(ellipseIn: CGRect(x: ilk.x - 11, y: ilk.y - 11, width: 22, height: 22)), with: .color(.white.opacity(0.85)))
                    var g = ctx.resolve(Image(systemName: t.simge))
                    g.shading = .color(Color(white: 0.25))
                    ctx.draw(g, in: CGRect(x: ilk.x - 7, y: ilk.y - 7, width: 14, height: 14))
                }
            }
        }
        // Donatı (obje) işaretleri: ağaç/bitki yeşil, aydınlatma sarı, diğerleri kahverengi
        if let e = eksen {
            for o in kayit?.objeler ?? [] {
                let q = d.ekran(e.plana(o.x, o.z))
                let og = Kutuphane.oge(o.tur)
                let grup = og?.grup ?? ""
                let renk: Color = grup == String(localized: "Aydınlatma") ? .yellow
                    : (grup == String(localized: "Ağaç") || grup == String(localized: "Bitki") ? Color(red: 0.2, green: 0.5, blue: 0.2) : .brown)
                let r: CGFloat = grup == String(localized: "Ağaç") ? 11 : (grup == String(localized: "Aydınlatma") ? 5 : 7)
                ctx.fill(Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: 2 * r, height: 2 * r)), with: .color(renk))
                ctx.stroke(Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: 2 * r, height: 2 * r)), with: .color(.white), lineWidth: 1.5)
                if o.id == seciliObje {
                    ctx.stroke(Path(ellipseIn: CGRect(x: q.x - r - 6, y: q.y - r - 6, width: 2 * r + 12, height: 2 * r + 12)), with: .color(.orange), lineWidth: 3)
                }
            }
        }
        // Bölge etiketleri: ad + m² (üst üste binmesin: çakışırsa aşağı kayar)
        var konan: [CGRect] = []
        for (i, b) in bolgeler.enumerated().reversed() {
            let c = plan(b)
            guard c.count >= 3, i < alanlar.count, alanlar[i] > 0.4 else { continue }
            let m = Malzemeler.malzeme(b.malzeme)
            let ad = m.karo != nil ? m.tamAd(ebat: b.ebatCm, renk: nil) : m.ad
            let t = Text("\(ad)\n\(String(format: "%.1f", alanlar[i])) m²").font(.caption2.weight(.bold)).foregroundColor(.white)
            var p = d.ekran(merkez(c))
            var kutu = CGRect(x: p.x - 70, y: p.y - 17, width: 140, height: 34)
            for _ in 0..<6 where konan.contains(where: { $0.intersects(kutu) }) {
                p.y += 38; kutu.origin.y += 38
            }
            konan.append(kutu)
            ctx.fill(Path(roundedRect: kutu, cornerRadius: 6), with: .color(.black.opacity(0.5)))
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
        if koseDuzenle, let id = secili, let b = bolgeler.first(where: { $0.id == id }) {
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
            if mod == .bos, koseDuzenle, let id = secili, let b = bolgeler.first(where: { $0.id == id }) {
                suruklenen = plan(b).indices.first { mesafe(d.ekran(plan(b)[$0]), g.startLocation) < 26 }
                if suruklenen != nil { kayitAl() }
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
            let merkez = Cizim.yumusat(cizilen)
            let parcalar = kement
                ? Cizim.alan(iz: cizilen, sinir: sinirPlan)
                : Cizim.yol(iz: merkez, genislik: genislik, sinir: sinirPlan, yumusatilsin: false)
            guard !parcalar.isEmpty else { bilgi = String(localized: "Çizdiğin yer ölçülen sınırın (yeşil çizgi) içine düşmedi."); return }
            // hepsi seçili, malzeme seçici açılır; yolun orta çizgisi saklanır (genişlik sonradan yazılabilsin)
            yeniParcalar(parcalar, varsayilan: kement ? sonMalzeme : "kilit_parke", yol: kement ? nil : (merkez, genislik))
            return
        }
        if suruklenen != nil { kaydet(); return }
        guard mesafe(g.startLocation, g.location) < 8 else { return }
        let q = yapistir(g.location, d)
        switch mod {
        case .bos:
            if koseDuzenle { return }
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
        case .donati:
            donatiDokun(d.plan(g.location), g.location, d)
        case .kement, .yol:
            break
        }
    }

    // MARK: - GPT donatıları (3B model yerleştirme)

    @ViewBuilder private var donatiSatiri: some View {
        if let k = kayit, let id = seciliObje, let o = (k.objeler ?? []).first(where: { $0.id == id }) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(Kutuphane.oge(o.tur)?.ad ?? o.tur).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(String(format: String(localized: "Boy %.2f m"), o.boy)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { objeBoyu(id, o.boy - 0.1) } label: { Image(systemName: "minus.circle.fill").font(.title2) }
                Button { objeBoyu(id, o.boy + 0.1) } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                Button(role: .destructive) { objeSil(id) } label: { Image(systemName: "trash").font(.title3) }
                Button { seciliObje = nil } label: { Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
        } else if let k = kayit {
            let l = GptDonati.adaylar(k)
            if l.isEmpty {
                VStack(spacing: 6) {
                    Text("GPT listesinde 3B karşılığı olan kalem yok. Kütüphaneden seçip yerine dokunabilirsin.")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    kutuphaneCipi
                }
                .padding(10)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(l) { a in
                            let n = GptDonati.yerlesen(k.objeler ?? [], a)
                            Button { donatiAday = a.id; seciliObje = nil } label: {
                                VStack(spacing: 2) {
                                    Text(a.ad).font(.footnote.weight(.semibold)).lineLimit(1).frame(maxWidth: 160)
                                    Text("→ \(Kutuphane.oge(a.tur)?.ad ?? a.tur) · \(String(format: "%.2f m", a.boy))")
                                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: 160)
                                    Text("\(n)/\(a.adet)").font(.caption2.weight(.bold)).monospacedDigit()
                                        .foregroundStyle(n >= a.adet ? Color.green : Color.secondary)
                                }
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(donatiAday == a.id ? Color.green.opacity(0.35) : Color(.tertiarySystemFill),
                                            in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                        kutuphaneCipi
                    }
                    .padding(.horizontal, 14)
                }
                .padding(.vertical, 8)
            }
        }
    }

    /// GPT listesinde olmayan ya da yanlış eşlenen kalem için: kütüphaneden model ve boy seç, sonra yerine dokun.
    private var kutuphaneCipi: some View {
        Button { objeSeciciAcik = true } label: {
            VStack(spacing: 2) {
                Label("Kütüphaneden", systemImage: "plus.square.on.square").font(.footnote.weight(.semibold))
                Text(donatiAday == "el" ? (elleSecim.map { Kutuphane.oge($0.tur)?.ad ?? $0.tur } ?? "") : String(localized: "koltuk, sehpa…"))
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: 140)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(donatiAday == "el" ? Color.green.opacity(0.35) : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    /// Donatı modunda dokunuş: işaretin üstü → seç; seçiliyken boş yer → taşı; kalem seçiliyken → yeni model koy.
    private func donatiDokun(_ p: Bolge.N2, _ ekranda: CGPoint, _ d: Donusum) {
        guard var k = kayit, let e = eksen else { return }
        var l = k.objeler ?? []
        let uzak = { (o: OlcumKaydi.KayitliObje) in self.mesafe(d.ekran(e.plana(o.x, o.z)), ekranda) }
        if let en = l.min(by: { uzak($0) < uzak($1) }), uzak(en) < 22, en.id != seciliObje {
            seciliObje = en.id
            return
        }
        guard Bolge.icinde(p, sinirPlan) else { bilgi = String(localized: "Dokunduğun yer ölçülen sınırın (yeşil çizgi) dışında."); return }
        if let id = seciliObje, let i = l.firstIndex(where: { $0.id == id }) {
            l[i] = GptDonati.tasi(k, l[i], plan: p)
            seciliObje = nil
        } else if donatiAday == "el", let e = elleSecim {
            l.append(GptDonati.elle(k, tur: e.tur, boy: e.boy, plan: p))
        } else if let aid = donatiAday, let a = GptDonati.adaylar(k).first(where: { $0.id == aid }) {
            l.append(GptDonati.obje(k, a, plan: p))
            if GptDonati.yerlesen(l, a) >= a.adet {
                donatiAday = GptDonati.adaylar(k).first { GptDonati.yerlesen(l, $0) < $0.adet }?.id
            }
        } else {
            return
        }
        k.objeler = l
        kayit = k
        kaydet()
    }

    private func objeBoyu(_ id: String, _ b: Double) {
        guard var k = kayit, var l = k.objeler, let i = l.firstIndex(where: { $0.id == id }) else { return }
        let ust = Kutuphane.oge(l[i].tur)?.enCok ?? 10
        l[i].boy = (min(max(b, 0.1), ust) * 100).rounded() / 100
        k.objeler = l
        kayit = k
        kaydet()
    }

    private func objeSil(_ id: String) {
        guard var k = kayit else { return }
        k.objeler = (k.objeler ?? []).filter { $0.id != id }
        kayit = k
        seciliObje = nil
        kaydet()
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
        kayitAl()
        let b = OlcumKaydi.KayitliBolge(id: UUID().uuidString, malzeme: malzeme ?? sonMalzeme,
                                        noktalar: c.map { let w = e.dunyaya($0); return [w.x, w.z] }, renk: renk)
        k.bolgeler = (k.bolgeler ?? []) + [b]
        kayit = k
        kaydet()
        if sec { secili = b.id }
    }

    private func degistir(_ id: String, _ f: (inout OlcumKaydi.KayitliBolge) -> Void) {
        guard var k = kayit, var l = k.bolgeler, let i = l.firstIndex(where: { $0.id == id }) else { return }
        kayitAl()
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
        kayitAl()
        k.bolgeler = (k.bolgeler ?? []).filter { $0.id != id }
        kayit = k
        secili = nil
        kaydet()
    }

    private func tasi(_ id: String, yukari: Bool) {
        guard var k = kayit, var l = k.bolgeler, let i = l.firstIndex(where: { $0.id == id }) else { return }
        let j = yukari ? min(l.count - 1, i + 1) : max(0, i - 1)
        kayitAl()
        l.swapAt(i, j)
        k.bolgeler = l
        kayit = k
        kaydet()
    }

    private func kopyala(_ id: String) {
        guard let b = bolgeler.first(where: { $0.id == id }), var k = kayit else { return }
        kayitAl()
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
        // Görünen alanı 0,05 m²'nin altında kalan kırıntılar (tamamen örtülmüş ya da sınır dışı) kendiliğinden silinir
        // (yalnız kendisi de küçük olanlar: öne/arkaya alınıp örtülen gerçek bir bölge silinmez)
        let liste = bolgeler
        func kirinti(_ i: Int) -> Bool { a[i] < 0.05 && Bolge.alan(plan(liste[i])) * o * o < 0.3 }
        if a.count >= liste.count, var k = kayit, liste.indices.contains(where: kirinti) {
            let kalan = liste.indices.filter { !kirinti($0) }.map { liste[$0] }
            k.bolgeler = kalan
            kayit = k
            kaydet()
            return                                  // alan anahtarı değişti: hesap yeniden çalışır
        }
        alanlar = a
    }

    // MARK: - Menü ve paneller

    private var digerMenusu: some View {
        Menu {
            Section("Hazır şekil") {
                Button { ekle(sinirPlan) } label: { Label("Tüm alan (yeni katman)", systemImage: "square.fill") }
                Button { seritKenar = 0; seritAcik = true } label: { Label("Kenar boyunca şerit (yatak, yol…)", systemImage: "rectangle.split.1x2") }
                Button { secili = nil; cizim = []; mod = .dikdortgen } label: { Label("Dikdörtgen (2 köşeye dokun)", systemImage: "rectangle") }
                Button { secili = nil; cizim = []; mod = .daire } label: { Label("Daire (merkeze dokun)", systemImage: "circle") }
                Button { secili = nil; cizim = []; mod = .serbest } label: { Label("Köşe köşe çiz", systemImage: "scribble") }
            }
            Section("Donatı (ağaç, bitki, aydınlatma, masa)") {
                if (kayit?.gptMalzemeleri ?? []).isEmpty {
                    Button { donatiYerlestir() } label: { Label("Donatıları otomatik yerleştir", systemImage: "tree") }
                        .disabled(bolgeler.isEmpty)
                }
                if (kayit?.objeler ?? []).contains(where: { $0.id.hasPrefix(OtomatikDonati.onEk) }) {
                    Button(role: .destructive) { donatiKaldir() } label: { Label("Otomatik donatıları kaldır", systemImage: "minus.circle") }
                }
            }
            if planAlti != nil {
                Button { planAltiGoster.toggle() } label: {
                    Label(planAltiGoster ? "GPT görselini gizle" : "GPT görselini göster", systemImage: planAltiGoster ? "eye.slash" : "eye")
                }
            }
            Button(role: .destructive) { tumunuSil = true } label: { Label("Tüm bölgeleri sil", systemImage: "trash") }
                .disabled(bolgeler.isEmpty)
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    @ViewBuilder private func seciliPanel(_ b: OlcumKaydi.KayitliBolge) -> some View {
        let m = Malzemeler.malzeme(b.malzeme)
        let i = bolgeler.firstIndex { $0.id == b.id } ?? 0
        Section {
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
            Text("Görünen alan: \(String(format: "%.2f", a)) m² · çevre \(String(format: "%.2f", Bolge.cevre(plan(b)))) m.")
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
            Button(role: .destructive) { ayrintiAcik = false; sil(b.id) } label: { Label("Bölgeyi sil", systemImage: "trash") }
            Button { ayrintiAcik = false; koseDuzenle = true } label: { Label("Köşeleri elle düzenle", systemImage: "hand.point.up.left") }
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

    /// Kayıttaki bölgelerden teklif kalemleri (Katman 0 `Metraj`). `alanlar` yoksa görünen alanlar burada hesaplanır.
    nonisolated static func kalemler(_ k: OlcumKaydi, alanlar hazir: [Double]? = nil) -> [Teklif.Kalem] {
        let bolgeler = k.bolgeler ?? []
        let e = Bolge.Eksen(sinir: k.sinir)
        let sinir = k.sinir.map { e.plana($0.x, $0.z) }
        let planlar = bolgeler.map { b in b.noktalar.filter { $0.count == 2 }.map { e.plana($0[0], $0[1]) } }
        let o = k.olcekKatsayisi ?? 1
        let alanlar = hazir.flatMap { $0.count >= bolgeler.count ? $0 : nil } ?? Bolge.gorunurAlanlar(sinir: sinir, bolgeler: planlar).map { $0 * o * o }
        let girdi = bolgeler.indices.map { i in
            Metraj.Girdi(ad: Malzemeler.malzeme(bolgeler[i].malzeme).tamAd(ebat: bolgeler[i].ebatCm, renk: bolgeler[i].renk),
                         alan: alanlar[i], cevre: Bolge.cevre(planlar[i]) * o,
                         bordur: Malzemeler.bordur(bolgeler[i].bordur)?.ad, yukseklik: bolgeler[i].yukseklik ?? 0)
        }
        return Metraj.kalemler(girdi, objeler: (k.objeler ?? []).filter { !$0.id.hasPrefix(GptDonati.onEk) }.map { Kutuphane.oge($0.tur)?.ad ?? $0.tur },
                               yanYuzAdi: String(localized: "Yükseltilmiş yatak / basamak yan yüzü"), adet: String(localized: "adet"))
    }

}

extension BolgeEditoru {
    /// Konsept görselinden bölge önerileri (plan koordinatında): en yaygın malzeme tüm alanı kaplar (ana zemin),
    /// diğerleri sadeleştirilmiş adacıklar olarak üstüne gelir. Izgara plana hizalı, 25 cm.
    static func oneriler(k: OlcumKaydi, ham: CGImage, foto: OlcumKaydi.KayitliFoto) -> [([Bolge.N2], String, String?)] {
        let eksen = Bolge.Eksen(sinir: k.sinir)
        let zemin = BolgeKatmani.zemin(k)
        let gorsel = KonseptTemizleme.temiz(ham, kamera: foto.kamera, objeler: k.objeler ?? [])
        return oneriler(k: k, gorsel: gorsel) { c in
            let d = eksen.dunyaya(c)
            return foto.kamera.portreUV(Nokta(d.x, zemin.deger(d.x, d.z), d.z))
        }
    }

    /// Görselden bölge önerisi: `uv` plan noktasının görseldeki yerini verir (fotoğraf kamerası ya da kuşbakışı eşleme).
    static func oneriler(k: OlcumKaydi, gorsel: CGImage, uv: (Bolge.N2) -> (Double, Double)?) -> [([Bolge.N2], String, String?)] {
        let eksen = Bolge.Eksen(sinir: k.sinir)
        let sinir = k.sinir.map { eksen.plana($0.x, $0.z) }
        guard sinir.count >= 3 else { return [] }
        guard let ornek = PikselOrnekleyici(gorsel, enBoy: 640) else { return [] }
        let harita = Segmentasyon.calistir(gorsel)
        // Hücre boyu alana göre: küçük alanda (ör. 4 m²) 25 cm hücre bitki yatağını, çakıl şeridini yutar
        let alan = Bolge.alan(sinir)
        let h = min(max(alan.squareRoot() / 40, 0.04), 0.25)
        let enKucuk = min(0.75, max(0.08, alan * 0.03))      // ayrı bölge sayılacak en küçük yüzey (m²)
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
            guard let (u, v) = uv(c), (0...1).contains(u), (0...1).contains(v) else { continue }
            let renk = ornek.renk(u: u, v: v)
            if let harita {
                // Zemin olmayan sınıf (masa, saksı, kase…): altındaki zemin bilinmiyor → komşudan doldurulur
                guard let ad = harita.ad(u: u, v: v), let sec = Segmentasyon.malzeme(ad) else { etiket[j * w + i] = -2; continue }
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
                let t = BolgeEditoru.tahminSirasi(merkezler[e])
                etiket[renkHucre[n]] = dizin(esle[t] ?? "porselen|" + porselenRengi(merkezler[e]))
            }
        }
        // Bilinmeyen hücreler en yakın etiketli komşunun zeminini alır (mobilya/saksı altı çevresindeki döşemedir)
        var dalga = etiket.indices.filter { etiket[$0] >= 0 }
        while !dalga.isEmpty {
            var yeni: [Int] = []
            for idx in dalga {
                let x = idx % w, y = idx / w
                for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let nx = x + dx, ny = y + dy
                    guard nx >= 0, ny >= 0, nx < w, ny < hh else { continue }
                    let n = ny * w + nx
                    if etiket[n] == -2 { etiket[n] = etiket[idx]; yeni.append(n) }
                }
            }
            dalga = yeni
        }
        for i in etiket.indices where etiket[i] == -2 { etiket[i] = -1 }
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
        for (e, n) in sayim.sorted(by: { $0.value > $1.value }) where e != ana && Double(n) * h * h >= enKucuk {
            var hucre = Set<[Int]>()
            for idx in etiket.indices where etiket[idx] == e { hucre.insert([idx % w, idx / w]) }
            let (m, r) = ayir(anahtarlar[e])
            for c in Bolge.hucrelerdenCokgen(hucre, h: h) where Bolge.alan(c) >= enKucuk {
                let p = Bolge.sadelestir(c.map { (x0 + $0.x, y0 + $0.y) }, tolerans: h * 0.9)
                l.append((p, m, r))
            }
        }
        return l
    }

    /// Yüzey türü: 0 sert döşeme, 1 bitkili toprak / çim, 2 çakıl-kum.
    static func yuzeyTuru(_ id: String) -> Int {
        switch id {
        case "cim_rulo", "malc", "toprak": return 1
        case "beyaz_cakil", "micir", "kum": return 2
        default: return 0
        }
    }

    /// Malzeme adından katalog kimliği (GPT listesindeki yüzey adı için).
    static func malzemeTahmini(_ ad: String) -> String {
        let a = ad.lowercased()
        let esle: [(String, String)] = [("traverten", "traverten"), ("mermer", "traverten"), ("doğal taş", "dogal_tas"), ("granit", "granit"),
                                        ("ahşap görünümlü", "ahsap_porselen"), ("deck", "deck_mese"), ("ahşap", "deck_mese"),
                                        ("kilit", "kilit_parke"), ("parke taş", "kilit_parke"), ("arnavut", "desenli_tas"),
                                        ("çim", "cim_rulo"), ("malç", "malc"), ("toprak", "toprak"), ("çakıl", "beyaz_cakil"),
                                        ("mıcır", "micir"), ("kum", "kum"), ("beton", "beton"), ("porselen", "porselen"), ("seramik", "porselen")]
        return esle.first { a.contains($0.0) }?.1 ?? "porselen"
    }

    /// Yapay zekâ modeli yoksa renge göre ilk tahmin: 0 çim, 1 gri, 2 diğer, 3 ahşap, 4 su, 7 açık gri.
    static func tahminSirasi(_ r: Kumeleme.Renk) -> Int {
        let (R, G, B) = (r.x, r.y, r.z)
        if G > R * 1.12 && G > B * 1.12 { return 0 }
        if B > R * 1.15 && B > G * 1.0 { return 4 }
        if R > G * 1.15 && G > B * 1.1 { return 3 }
        let parlak = (R + G + B) / 3
        if abs(R - G) < 0.06 && abs(G - B) < 0.08 { return parlak > 0.55 ? 7 : 1 }
        return 2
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
