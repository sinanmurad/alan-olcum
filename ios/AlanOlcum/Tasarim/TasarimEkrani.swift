import AlanCekirdek
import Combine
import RealityKit
import SwiftUI

/// Tasarım yerleşimi: iki noktayla (başlangıç köşesi + kenar yönü) tasarım gerçek ölçüsünde sahaya kilitlenir.
final class TasarimModeli: ObservableObject {
    enum Adim { case kose, yon, yerlesti }

    @Published private(set) var adim: Adim = .kose
    @Published private(set) var nisanVar = false
    @Published private(set) var hata: String?
    @Published private(set) var ceyrek = 0

    let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
    private let kok = AnchorEntity(world: .zero)
    private let nisanKure = ARAraclari.kure(.white, yaricap: 0.006)
    private let koseKure = ARAraclari.kure(.red, yaricap: 0.02)
    private var tasarimCapa: AnchorEntity?
    private var tasarim: Entity?
    private var a: SIMD3<Float>?
    private var b: SIMD3<Float>?
    private var nisan: SIMD3<Float>?
    private var guncelleme: Cancellable?

    func baslat() {
        ARAraclari.oturumuBaslat(arView)
        arView.scene.addAnchor(kok)
        kok.addChild(nisanKure)
        kok.addChild(koseKure)
        koseKure.isEnabled = false
        do {
            tasarim = try Entity.load(named: "ornek_bahce")
        } catch {
            hata = String(localized: "Tasarım dosyası yüklenemedi")
        }
        guncelleme = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] _ in
            guard let self else { return }
            self.nisan = ARAraclari.ortadanIsin(self.arView)
            if let n = self.nisan { self.nisanKure.position = n }
            self.nisanKure.isEnabled = self.nisan != nil && self.adim != .yerlesti
            if self.nisanVar != (self.nisan != nil) { self.nisanVar = self.nisan != nil }
        }
    }

    func durdur() {
        guncelleme?.cancel()
        arView.session.pause()
    }

    func isaretle() {
        guard let n = nisan else { return }
        switch adim {
        case .kose:
            a = n
            koseKure.position = n
            koseKure.isEnabled = true
            adim = .yon
        case .yon:
            b = n
            yerlestir()
        case .yerlesti:
            break
        }
    }

    func dondur() {
        ceyrek = (ceyrek + 1) % 4
        yerlestir()
    }

    func sifirla() {
        tasarimCapa?.removeFromParent()
        tasarimCapa = nil
        a = nil
        b = nil
        ceyrek = 0
        koseKure.isEnabled = false
        adim = .kose
    }

    private func yerlestir() {
        guard let a, let b, let tasarim else { return }
        guard let y = Yerlesim(a: nokta(a), b: nokta(b), ceyrek: ceyrek) else {
            hata = String(localized: "İkinci nokta köşeye çok yakın; kenar boyunca biraz daha uzağı işaretle")
            adim = .yon
            return
        }
        hata = nil
        let s = y.sutunlar.map { SIMD4<Float>(Float($0[0]), Float($0[1]), Float($0[2]), Float($0[3])) }
        let matris = simd_float4x4(s[0], s[1], s[2], s[3])
        tasarimCapa?.removeFromParent()
        let capa = AnchorEntity(world: matris)
        capa.addChild(tasarim)
        arView.scene.addAnchor(capa)
        tasarimCapa = capa
        adim = .yerlesti
    }
}

struct TasarimEkrani: View {
    @StateObject private var m = TasarimModeli()
    @Environment(\.dismiss) private var kapatEkran

    private var yonerge: LocalizedStringKey {
        switch m.adim {
        case .kose: return "Nişangâhı tasarımın başlangıç köşesine getir (kırmızı direk buraya oturur)."
        case .yon: return "Şimdi aynı kenar boyunca birkaç metre ileriye nişan al: tasarımın uzun kenarı bu yöne uzanır."
        case .yerlesti: return "Tasarım gerçek ölçüsünde yerleşti. Yanlış tarafa düştüyse döndür."
        }
    }

    var body: some View {
        ZStack {
            ARKap(arView: m.arView).ignoresSafeArea()
            if m.adim != .yerlesti { Nisangah(bulundu: m.nisanVar) }
            VStack(spacing: 10) {
                HStack {
                    Button {
                        kapatEkran()
                    } label: {
                        Image(systemName: "xmark").font(.headline).padding(10).background(.ultraThinMaterial, in: Circle())
                    }
                    Spacer()
                }
                Text(yonerge)
                    .font(.callout)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                if let h = m.hata {
                    Text(h).font(.footnote.weight(.semibold)).padding(8)
                        .background(.yellow.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
                        .foregroundStyle(.black)
                }
                Spacer()
                HStack(spacing: 10) {
                    if m.adim == .yerlesti {
                        Button { m.dondur() } label: { Label("Döndür 90°", systemImage: "rotate.right") }
                            .buttonStyle(YuvarlakDugme())
                        Button { m.sifirla() } label: { Label("Yeniden yerleştir", systemImage: "arrow.counterclockwise") }
                            .buttonStyle(YuvarlakDugme())
                    } else {
                        Button { m.isaretle() } label: {
                            Text(m.adim == .kose ? "Köşe burası" : "Yön burası").font(.headline).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(!m.nisanVar)
                        if m.adim == .yon {
                            Button { m.sifirla() } label: { Image(systemName: "arrow.counterclockwise") }
                                .buttonStyle(YuvarlakDugme())
                        }
                    }
                }
            }
            .padding()
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { m.baslat() }
        .onDisappear { m.durdur() }
    }
}
