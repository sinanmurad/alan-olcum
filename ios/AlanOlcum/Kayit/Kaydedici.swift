import ARKit
import CoreImage
import Foundation
import ImageIO

/// Arka plan kaydı: ölçüm sırasında saniyede ~2 kare, her karenin ARKit kamera pozu ve iç parametreleriyle.
/// ARFrame tutulmaz; yalnızca görüntü tamponu kısa süre kodlanır, meşgulse kare atlanır (takip takılmasın).
final class Kaydedici {
    let klasor: URL
    private let kuyruk = DispatchQueue(label: "kaydedici", qos: .utility)
    private let ci = CIContext(options: [.useSoftwareRenderer: false])
    private var mesgul = false
    private var sonZaman: TimeInterval = 0
    private let aralik: TimeInterval = 0.5
    private(set) var sayi = 0
    private let kilit = NSLock()

    init(klasor: URL) {
        self.klasor = klasor
    }

    /// Her ARFrame'de ana iş parçacığından çağrılır.
    func degerlendir(_ frame: ARFrame) {
        guard case .normal = frame.camera.trackingState else { return }
        guard frame.timestamp - sonZaman >= aralik else { return }
        kilit.lock()
        let bos = !mesgul
        if bos { mesgul = true }
        kilit.unlock()
        guard bos else { return }
        sonZaman = frame.timestamp

        let tampon = frame.capturedImage // CVPixelBuffer; ARFrame'in kendisi tutulmaz
        let t = frame.camera.transform
        let k = frame.camera.intrinsics
        let boyut = frame.camera.imageResolution
        let zaman = frame.timestamp
        let sira = sayi
        sayi += 1

        kuyruk.async { [weak self] in
            guard let self else { return }
            defer {
                self.kilit.lock()
                self.mesgul = false
                self.kilit.unlock()
            }
            let ad = String(format: "kare_%05d.jpg", sira)
            let goruntu = CIImage(cvPixelBuffer: tampon)
            guard let renk = CGColorSpace(name: CGColorSpace.sRGB),
                  let veri = self.ci.jpegRepresentation(of: goruntu, colorSpace: renk,
                                                         options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.9])
            else { return }
            try? veri.write(to: self.klasor.appendingPathComponent("kareler").appendingPathComponent(ad))
            let satir: [String: Any] = [
                "ad": ad,
                "zaman": zaman,
                // kamera → dünya dönüşümü, sütun düzeninde 16 sayı (ARKit kamera ekseni: x sağ, y yukarı, z geri)
                "kamera_dunya": [t.columns.0, t.columns.1, t.columns.2, t.columns.3].flatMap { [$0.x, $0.y, $0.z, $0.w] }.map(Double.init),
                // iç parametreler sütun düzeninde 9 sayı: fx=[0], fy=[4], cx=[6], cy=[7] (piksel, ham sensör yönü)
                "ic_parametreler": [k.columns.0, k.columns.1, k.columns.2].flatMap { [$0.x, $0.y, $0.z] }.map(Double.init),
                "genislik": Int(boyut.width),
                "yukseklik": Int(boyut.height),
            ]
            if let json = try? JSONSerialization.data(withJSONObject: satir),
               let h = try? FileHandle(forWritingTo: self.satirDosyasi) {
                h.seekToEndOfFile()
                h.write(json)
                h.write("\n".data(using: .utf8)!)
                try? h.close()
            }
        }
    }

    private var satirDosyasi: URL {
        let u = klasor.appendingPathComponent("kareler.jsonl")
        if !FileManager.default.fileExists(atPath: u.path) {
            FileManager.default.createFile(atPath: u.path, contents: nil)
        }
        return u
    }

    /// Kuyruktaki son kare yazılana kadar bekler.
    func bitir() {
        kuyruk.sync {}
    }
}
