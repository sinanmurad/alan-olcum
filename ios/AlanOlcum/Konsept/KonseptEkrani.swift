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
                Section("3 · Metraj") {
                    NavigationLink { MetrajEkrani(klasor: klasor, fotoAdi: fotoAdi) } label: {
                        Label("Malzemeler ve metraj", systemImage: "list.bullet.rectangle")
                    }
                }
            }
        }
        .navigationTitle(fotoAdi)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: yukle)
        .onChange(of: secilen) { _, yeni in if let yeni { konseptYukle(yeni) } }
        .sheet(item: $paylasilan) { PaylasimSayfasi(dosya: $0.url) }
        .sheet(isPresented: Binding(get: { yeniObjeKonumu != nil }, set: { if !$0 { yeniObjeKonumu = nil } })) {
            if let p = yeniObjeKonumu { ObjeSecici { tur, boy in objeEkle(tur: tur, boy: boy, konum: p) } }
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
        if let k = konsept { konseptGorsel = UIImage(contentsOfFile: klasor.appendingPathComponent(k.dosya).path) }
    }

    private func kaydet() {
        guard let kayit else { return }
        try? Depo.kaydet(kayit, klasor: klasor)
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
                let dosya = "konsept/\(fotoAdi).jpg"
                let hedef = klasor.appendingPathComponent(dosya)
                try? FileManager.default.createDirectory(at: hedef.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? sonuc.jpeg.write(to: hedef, options: .atomic)
                var liste = (k.konseptler ?? []).filter { $0.foto != fotoAdi }
                liste.append(.init(foto: fotoAdi, dosya: dosya, hizalandi: sonuc.hizalandi))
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
        l.append(.init(id: UUID().uuidString, tur: tur, x: konum.x, y: konum.y, z: konum.z, boy: boy))
        k.objeler = l
        kayit = k
        kaydet()
        yeniObjeKonumu = nil
    }

    private func objeSil(_ idx: IndexSet) {
        guard var k = kayit, var l = k.objeler else { return }
        l.remove(atOffsets: idx)
        k.objeler = l
        kayit = k
        kaydet()
    }
}

/// Kütüphaneden obje ve boy seçimi.
struct ObjeSecici: View {
    let sec: (String, Double) -> Void
    @Environment(\.dismiss) private var kapat
    @State private var secili: KutuphaneOgesi = Kutuphane.ogeler[0]
    @State private var boy: Double = Kutuphane.ogeler[0].varsayilanBoy

    var body: some View {
        NavigationStack {
            Form {
                Picker("Obje", selection: $secili) {
                    ForEach(Kutuphane.ogeler) { o in Text("\(o.grup) · \(o.ad)").tag(o) }
                }
                .pickerStyle(.inline)
                .onChange(of: secili) { _, o in boy = o.varsayilanBoy }
                Section("Boy: \(String(format: "%.1f", boy)) m") {
                    Slider(value: $boy, in: secili.enAz...secili.enCok, step: 0.1)
                }
            }
            .navigationTitle("Obje seç")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { kapat() } }
                ToolbarItem(placement: .confirmationAction) { Button("Ekle") { sec(secili.id, boy); kapat() } }
            }
        }
    }
}
