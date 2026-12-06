import AlanCekirdek
import PhotosUI
import SwiftUI

/// Bir fotoğrafın konsept işleri: ChatGPT'ye gönder, konsepti yükle (hizalanır), yüksek objeleri yerleştir, metraja geç.
struct KonseptEkrani: View {
    let klasor: URL
    let fotoAdi: String
    @State private var kayit: OlcumKaydi?
    @State private var fotoGorsel: UIImage?
    @State private var konseptGorsel: UIImage?
    @State private var konseptGoster = true
    @State private var secilen: PhotosPickerItem?
    @State private var isleniyor = false
    @State private var objeModu = false
    @State private var yeniObjeKonumu: Nokta?
    @State private var yeniObjeBoyu: Double?
    @State private var oneriler: [(konum: Nokta, boy: Double)] = []
    @State private var oneriAraniyor = false
    @State private var paylasilan: PaylasimDosyasi?
    @State private var bilgi: String?

    private var foto: OlcumKaydi.KayitliFoto? { kayit?.fotograflar?.first { $0.ad == fotoAdi } }
    private var konsept: OlcumKaydi.KayitliKonsept? { kayit?.konseptler?.first { $0.foto == fotoAdi } }

    var body: some View {
        List {
            Section {
                gorselAlani
                    .listRowInsets(EdgeInsets())
                if konseptGorsel != nil {
                    Picker("", selection: $konseptGoster) {
                        Text("Fotoğraf").tag(false)
                        Text("Konsept").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                if let k = konsept, k.hizalandi, k.hamDosya != nil {
                    Toggle("Otomatik hizalamayı kullan", isOn: Binding(
                        get: { k.hizalamaKullan ?? true },
                        set: { yeni in hizalamaSec(yeni) }))
                        .font(.footnote)
                }
            } footer: {
                if let k = konsept, !k.hizalandi {
                    Text("Konsept fotoğrafa otomatik hizalanamadı; boyutu eşitlendi. ChatGPT'den aynı açıyı koruyan bir görsel istersen daha iyi oturur.")
                }
            }
            Section("1 · ChatGPT") {
                Button { fotoPaylas() } label: { Label("Fotoğrafı paylaş (ChatGPT'ye gönder)", systemImage: "square.and.arrow.up") }
                PhotosPicker(selection: $secilen, matching: .images) {
                    Label(konsept == nil ? "Konsepti yükle" : "Konsepti değiştir", systemImage: "photo.badge.plus")
                }
                if isleniyor { ProgressView("Hizalanıyor…") }
            }
            if konsept != nil {
                Section {
                    Toggle(isOn: $objeModu) { Label("Obje yerleştir", systemImage: "tree") }
                    Button { adaylariBul() } label: {
                        Label(oneriAraniyor ? "Aranıyor…" : "Obje yerlerini öner", systemImage: "sparkle.magnifyingglass")
                    }
                    .disabled(oneriAraniyor)
                    if !oneriler.isEmpty {
                        Text("\(oneriler.count) öneri: görseldeki sarı işaretlere dokunup türünü seç. Öneriler yanlış olabilir; yanlış olanı boş ver.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(kayit?.objeler ?? []) { o in
                        HStack {
                            Text(Kutuphane.oge(o.tur)?.ad ?? o.tur)
                            Spacer()
                            Text(String(format: "%.1f m", o.boy)).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete(perform: objeSil)
                } header: {
                    Text("2 · Yüksek objeler")
                } footer: {
                    Text("Obje yerleştir açıkken konsept görselde ağacın, pergolanın… dibine (zemine değdiği yere) dokun. Yeri ölçülen araziden hesaplanır.")
                }
                Section {
                    NavigationLink { BolgeEditoru(klasor: klasor) } label: {
                        Label("2 · Çiz'e git", systemImage: "pencil.tip")
                    }
                } header: {
                    Text("3 · Metraj")
                } footer: {
                    Text("Metraj ve teklif artık bölgelerden çıkar. Bu konsepti Çiz'de ⋯ → \"Görseli plana oturt\" ile köşelerinden eşle, sonra \"Görselden bölgeleri çıkar\" de.")
                }
            }
        }
        .navigationTitle(fotoAdi)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: yukle)
        .onChange(of: secilen) { _, yeni in if let yeni { konseptYukle(yeni) } }
        .sheet(item: $paylasilan) { PaylasimSayfasi(dosya: $0.url) }
        .sheet(isPresented: Binding(get: { yeniObjeKonumu != nil }, set: { if !$0 { yeniObjeKonumu = nil } })) {
            if let p = yeniObjeKonumu { ObjeSecici(proje: kayit?.projeTuru ?? .bahce, baslangicBoy: yeniObjeBoyu) { tur, boy in objeEkle(tur: tur, boy: boy, konum: p) } }
        }
        .alert("Bilgi", isPresented: Binding(get: { bilgi != nil }, set: { if !$0 { bilgi = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(bilgi ?? "") }
    }

    @ViewBuilder private var gorselAlani: some View {
        let g = (konseptGoster ? konseptGorsel : nil) ?? fotoGorsel
        if let g {
            GeometryReader { geo in
                let olcek = min(geo.size.width / g.size.width, geo.size.height / g.size.height)
                let w = g.size.width * olcek, h = g.size.height * olcek
                let ox = (geo.size.width - w) / 2, oy = (geo.size.height - h) / 2
                ZStack(alignment: .topLeading) {
                    Image(uiImage: g).resizable().scaledToFit().frame(width: geo.size.width, height: geo.size.height)
                    if let foto {
                        ForEach(oneriler.indices, id: \.self) { i in
                            if let (u, v) = foto.kamera.portreUV(oneriler[i].konum) {
                                Button {
                                    yeniObjeBoyu = oneriler[i].boy
                                    yeniObjeKonumu = oneriler[i].konum
                                } label: {
                                    Image(systemName: "questionmark.circle.fill").font(.title2).foregroundStyle(.black, .yellow)
                                }
                                .position(x: ox + u * w, y: oy + v * h - 12)
                            }
                        }
                        ForEach(kayit?.objeler ?? []) { o in
                            if let (u, v) = foto.kamera.portreUV(Nokta(o.x, o.y, o.z)), (0...1).contains(u), (0...1).contains(v) {
                                Image(systemName: "mappin.circle.fill")
                                    .font(.title2).foregroundStyle(.orange, .white)
                                    .position(x: ox + u * w, y: oy + v * h - 12)
                            }
                        }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { yer in
                    guard objeModu else { return }
                    let u = (yer.x - ox) / w, v = (yer.y - oy) / h
                    guard (0...1).contains(u), (0...1).contains(v) else { return }
                    zemineDokun(u: u, v: v)
                }
            }
            .aspectRatio(g.size, contentMode: .fit)
        } else {
            Text("Fotoğraf yükleniyor…").foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 200)
        }
    }

    private func yukle() {
        kayit = try? Depo.oku(klasor)
        if let f = foto { fotoGorsel = UIImage(contentsOfFile: klasor.appendingPathComponent(f.dosya).path) }
        if let k = konsept { konseptGorsel = UIImage(contentsOfFile: klasor.appendingPathComponent(k.etkinDosya).path) }
    }

    private func kaydet() {
        guard let kayit else { return }
        try? Depo.kaydet(kayit, klasor: klasor)
    }

    /// Hizalanmış ile ham görsel arasında seçim (sahada hangisi daha iyi oturuyorsa).
    private func hizalamaSec(_ kullan: Bool) {
        guard var k = kayit, var l = k.konseptler, let i = l.firstIndex(where: { $0.foto == fotoAdi }) else { return }
        l[i].hizalamaKullan = kullan
        l[i].kumeRenkleri = nil   // metraj yeniden hesaplansın
        l[i].kumeAdlari = nil
        k.konseptler = l
        kayit = k
        kaydet()
        konseptGorsel = UIImage(contentsOfFile: klasor.appendingPathComponent(l[i].etkinDosya).path)
    }

    private func fotoPaylas() {
        guard let f = foto else { return }
        paylasilan = PaylasimDosyasi(url: klasor.appendingPathComponent(f.dosya))
    }

    private func konseptYukle(_ oge: PhotosPickerItem) {
        isleniyor = true
        Task {
            defer { Task { @MainActor in isleniyor = false; secilen = nil } }
            guard let veri = try? await oge.loadTransferable(type: Data.self), let kGorsel = UIImage(data: veri),
                  let fGorsel = fotoGorsel else { await MainActor.run { bilgi = String(localized: "Görsel okunamadı.") }; return }
            let sonuc = await Task.detached { KonseptHizalama.hizala(konsept: kGorsel, foto: fGorsel) }.value
            await MainActor.run {
                guard let sonuc, var k = kayit else { bilgi = String(localized: "Konsept işlenemedi."); return }
                let dosya = "konsept/\(fotoAdi).jpg", hamDosya = "konsept/\(fotoAdi)_ham.jpg"
                let hedef = klasor.appendingPathComponent(dosya)
                try? FileManager.default.createDirectory(at: hedef.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? sonuc.jpeg.write(to: hedef, options: .atomic)
                try? sonuc.hamJpeg.write(to: klasor.appendingPathComponent(hamDosya), options: .atomic)
                var liste = (k.konseptler ?? []).filter { $0.foto != fotoAdi }
                liste.append(.init(foto: fotoAdi, dosya: dosya, hizalandi: sonuc.hizalandi, hamDosya: hamDosya))
                k.konseptler = liste
                kayit = k
                kaydet()
                konseptGorsel = UIImage(data: sonuc.jpeg)
                konseptGoster = true
            }
        }
    }

    private func zemineDokun(u: Double, v: Double) {
        guard let k = kayit, let f = foto, let ag = ZeminKatmani.ag(k, hucre: 0.5) else {
            bilgi = String(localized: "Önce alanın sınırını kapatarak ölçmelisin.")
            return
        }
        let (o, d) = f.kamera.isin(portreU: u, v: v)
        if let p = ag.kesisim(baslangic: o, yon: d) {
            yeniObjeKonumu = p
        } else {
            bilgi = String(localized: "Dokunduğun yer ölçülen alanın içinde değil. Objenin zemine değdiği noktaya dokun.")
        }
    }

    private func objeEkle(tur: String, boy: Double, konum: Nokta) {
        guard var k = kayit else { return }
        var l = k.objeler ?? []
        l.append(.init(id: UUID().uuidString, tur: tur, x: konum.x, y: konum.y, z: konum.z, boy: boy, konseptKonumu: [konum.x, konum.y, konum.z]))
        k.objeler = l
        kayit = k
        kaydet()
        oneriler.removeAll { Olcum.yatayMesafe($0.konum, konum) < 0.3 }
        yeniObjeKonumu = nil
        yeniObjeBoyu = nil
    }

    /// Fotoğraf ile konsept arasındaki farktan dikey obje adaylarını bulur; tabanını zemine, boyunu fotoğraf geometrisinden hesaplar.
    private func adaylariBul() {
        guard let k = kayit, let f = foto, let ag = ZeminKatmani.ag(k, hucre: 0.5),
              let fg = fotoGorsel?.cgImage, let kg = konseptGorsel?.cgImage else { return }
        oneriAraniyor = true
        Task.detached {
            var sonuc: [(konum: Nokta, boy: Double)] = []
            if let a = PikselOrnekleyici(fg, enBoy: 128), let b = PikselOrnekleyici(kg, enBoy: 128), a.w == b.w, a.h == b.h {
                var fark = [Double](repeating: 0, count: a.w * a.h)
                for y in 0..<a.h { for x in 0..<a.w {
                    let u = (Double(x) + 0.5) / Double(a.w), v = (Double(y) + 0.5) / Double(a.h)
                    let d = a.renk(u: u, v: v) - b.renk(u: u, v: v)
                    fark[y * a.w + x] = ((d * d).sum() / 3).squareRoot()
                } }
                for aday in ObjeAdayi.bul(fark: fark, w: a.w, h: a.h).prefix(8) {
                    let (o, yon) = f.kamera.isin(portreU: aday.u, v: aday.v)
                    guard let taban = ag.kesisim(baslangic: o, yon: yon) else { continue }
                    // Boy: tabanın üstündeki dikey çizgi görüntüde aday bölgesinin tepesine ulaşana kadar.
                    let hedefV = aday.v - aday.boyOrani
                    var alt = 0.1, ust = 15.0
                    for _ in 0..<40 {
                        let orta = (alt + ust) / 2
                        guard let (_, v) = f.kamera.portreUV(taban + Nokta(0, orta, 0)) else { ust = orta; continue }
                        if v > hedefV { alt = orta } else { ust = orta }
                    }
                    sonuc.append((taban, ((alt + ust) / 2 * 10).rounded() / 10))
                }
            }
            await MainActor.run {
                oneriler = sonuc
                oneriAraniyor = false
                if sonuc.isEmpty { bilgi = String(localized: "Konseptte belirgin yeni bir dikey obje bulunamadı. Objeleri dokunarak yerleştirebilirsin.") }
            }
        }
    }

    private func objeSil(_ idx: IndexSet) {
        guard var k = kayit, var l = k.objeler else { return }
        l.remove(atOffsets: idx)
        k.objeler = l
        kayit = k
        kaydet()
    }
}

/// Kütüphaneden obje ve boy seçimi (projeye uygun olanlar; istenirse hepsi).
struct ObjeSecici: View {
    var proje: ProjeTuru = .bahce
    var baslangicBoy: Double? = nil
    let sec: (String, Double) -> Void
    @Environment(\.dismiss) private var kapat
    @State private var hepsi = false
    @State private var secili: KutuphaneOgesi?
    @State private var boy: Double = 1

    private var liste: [KutuphaneOgesi] { hepsi ? Kutuphane.ogeler : Kutuphane.ogeler(proje) }

    var body: some View {
        NavigationStack {
            Form {
                Toggle("Tüm kütüphaneyi göster", isOn: $hepsi)
                ForEach(Array(Dictionary(grouping: liste, by: \.grup).keys).sorted(), id: \.self) { g in
                    Section(g) {
                        ForEach(liste.filter { $0.grup == g }) { o in
                            Button {
                                secili = o
                                boy = min(max(baslangicBoy ?? o.varsayilanBoy, o.enAz), o.enCok)
                            } label: {
                                HStack {
                                    Text(o.ad).foregroundStyle(.primary)
                                    if o.gercekci { Image(systemName: "camera.macro").foregroundStyle(.green).font(.caption) }
                                    Spacer()
                                    if secili?.id == o.id { Image(systemName: "checkmark").foregroundStyle(.green) }
                                }
                            }
                        }
                    }
                }
                if let s = secili {
                    Section("Boy: \(String(format: "%.2f", boy)) m") {
                        Slider(value: $boy, in: s.enAz...s.enCok, step: 0.05)
                    }
                }
            }
            .navigationTitle("Obje seç")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { kapat() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ekle") { if let s = secili { sec(s.id, boy); kapat() } }.disabled(secili == nil)
                }
            }
        }
    }
}
