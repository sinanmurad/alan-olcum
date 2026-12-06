import CoreImage
import ImageIO
import UIKit
import Vision

/// Konsept görselini çekildiği fotoğrafa hizalar.
/// ChatGPT aynı açıyı korusa da kırpma, ölçek ve küçük perspektif kaymaları yapabilir. Kural:
///   1. Konsept, fotoğrafın piksel boyutuna getirilir (en-boy farkı ortadan kırpılarak).
///   2. Vision ile iki görüntü arasındaki kayma bulunur (CI testinde yönü doğrulanır: ci/vision_yon.swift).
///   3. Kayma makul ise (en fazla %15) konsept kaydırılır;
///      değilse sadece 1. adım uygulanır ve "hizalanamadı" bilgisi saklanır.
enum KonseptHizalama {
    static let enFazlaKayma = 0.15

    struct Sonuc {
        let jpeg: Data      // hizalanmış (hizalanamadıysa ham ile aynı)
        let hamJpeg: Data   // sadece boyutu eşitlenmiş
        let hizalandi: Bool
    }

    static func hizala(konsept: UIImage, foto: UIImage) -> Sonuc? {
        guard let kCG = konsept.cgImage, let fCG = foto.cgImage else { return nil }
        let ci = CIContext()
        let fBoyut = CGSize(width: fCG.width, height: fCG.height)

        // 1. Boyut eşitleme: en-boy oranı tutarak doldur, taşanı ortadan kırp.
        var k = CIImage(cgImage: kCG).oriented(CGImagePropertyOrientation(konsept.imageOrientation))
        let olcek = max(fBoyut.width / k.extent.width, fBoyut.height / k.extent.height)
        k = k.transformed(by: CGAffineTransform(scaleX: olcek, y: olcek))
        k = k.transformed(by: CGAffineTransform(translationX: -k.extent.minX - (k.extent.width - fBoyut.width) / 2,
                                                y: -k.extent.minY - (k.extent.height - fBoyut.height) / 2))
        k = k.cropped(to: CGRect(origin: .zero, size: fBoyut))
        guard let kEsit = ci.createCGImage(k, from: CGRect(origin: .zero, size: fBoyut)) else { return nil }

        // 2. Kayma (konsept → fotoğraf). Vision'ın perspektif (homografi) eşlemesi denemelerde güvenilmez çıktı;
        //    kaydırma eşlemesi kararlı. Boyut 1. adımda eşitlendiği için kalan fark çoğunlukla kaymadır.
        var sonucGoruntu = CIImage(cgImage: kEsit)
        var hizalandi = false
        let istek = VNTranslationalImageRegistrationRequest(targetedCGImage: kEsit, options: [:])
        if (try? VNImageRequestHandler(cgImage: fCG, options: [:]).perform([istek])) != nil,
           let g = istek.results?.first as? VNImageTranslationAlignmentObservation {
            let t = g.alignmentTransform
            let kayma = max(abs(t.tx) / fBoyut.width, abs(t.ty) / fBoyut.height)
            if kayma <= enFazlaKayma {
                // Kayan kenarda boş kalan şerit, kaydırılmamış görselle doldurulur.
                sonucGoruntu = CIImage(cgImage: kEsit).transformed(by: t)
                    .composited(over: CIImage(cgImage: kEsit))
                    .cropped(to: CGRect(origin: .zero, size: fBoyut))
                hizalandi = true
            }
        }

        let secenek = [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.9]
        guard let renk = CGColorSpace(name: CGColorSpace.sRGB),
              let jpeg = ci.jpegRepresentation(of: sonucGoruntu, colorSpace: renk, options: secenek),
              let ham = ci.jpegRepresentation(of: CIImage(cgImage: kEsit), colorSpace: renk, options: secenek)
        else { return nil }
        return Sonuc(jpeg: jpeg, hamJpeg: ham, hizalandi: hizalandi)
    }
}

extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
