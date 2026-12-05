import AlanCekirdek
import ARKit
import CoreImage
import ImageIO

/// Konumu ve açısı bilinen fotoğraf: ölçüm sırasında ya da sonradan (saha tanındıktan sonra) çekilir.
/// Fotoğraf telefonun tutuluşuna göre dik çevrilir; kamera pozu ölçümle aynı koordinattadır.
enum FotoYakalama {
    static func yakala(_ frame: ARFrame, klasor: URL, ad: String) -> OlcumKaydi.KayitliFoto {
        let dosya = "fotograflar/\(ad).jpg"
        let t = frame.camera.transform, k = frame.camera.intrinsics, boyut = frame.camera.imageResolution
        let kd = [t.columns.0, t.columns.1, t.columns.2, t.columns.3].flatMap { [$0.x, $0.y, $0.z, $0.w] }.map(Double.init)
        let donus = FotoKamerasi.donusBul(dunya: kd)
        let foto = OlcumKaydi.KayitliFoto(
            ad: ad, dosya: dosya, kameraDunya: kd,
            ic: [k.columns.0, k.columns.1, k.columns.2].flatMap { [$0.x, $0.y, $0.z] }.map(Double.init),
            genislik: Double(boyut.width), yukseklik: Double(boyut.height), donus: donus)
        let yon: CGImagePropertyOrientation = donus == 0 ? .up : donus == 180 ? .down : donus == 270 ? .left : .right
        let goruntu = CIImage(cvPixelBuffer: frame.capturedImage).oriented(yon)
        let hedef = klasor.appendingPathComponent(dosya)
        DispatchQueue.global(qos: .userInitiated).async {
            try? FileManager.default.createDirectory(at: hedef.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let renk = CGColorSpace(name: CGColorSpace.sRGB),
               let veri = CIContext().jpegRepresentation(of: goruntu, colorSpace: renk,
                                                         options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.92]) {
                try? veri.write(to: hedef)
            }
        }
        return foto
    }

    /// Kayıttaki fotoğraflardan sonraki boş ad (F1, F2… silinenlerin numarası tekrar kullanılmaz).
    static func sonrakiAd(_ mevcut: [OlcumKaydi.KayitliFoto]) -> String {
        let n = mevcut.compactMap { Int($0.ad.dropFirst()) }.max() ?? 0
        return "F\(n + 1)"
    }
}
