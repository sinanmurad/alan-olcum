import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import UIKit
import Vision

/// Konsept görselini çekildiği fotoğrafa hizalar.
/// ChatGPT aynı açıyı korusa da kırpma, ölçek ve küçük perspektif kaymaları yapabilir. Kural:
///   1. Konsept, fotoğrafın piksel boyutuna getirilir (en-boy farkı ortadan kırpılarak).
///   2. Vision ile iki görüntü arasındaki perspektif dönüşüm (homografi) bulunur.
///   3. Dönüşüm makul ise (köşeler en fazla %15 kayıyorsa) konsept fotoğrafın üzerine bükülür;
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

        // 2. Homografi (konsept → fotoğraf).
        var sonucGoruntu = CIImage(cgImage: kEsit)
        var hizalandi = false
        let istek = VNHomographicImageRegistrationRequest(targetedCGImage: kEsit, options: [:])
        if (try? VNImageRequestHandler(cgImage: fCG, options: [:]).perform([istek])) != nil,
           let g = istek.results?.first as? VNImageHomographicAlignmentObservation {
            let h = g.warpTransform
            func uygula(_ p: CGPoint) -> CGPoint {
                let v = h * SIMD3<Float>(Float(p.x), Float(p.y), 1)
                return CGPoint(x: CGFloat(v.x / v.z), y: CGFloat(v.y / v.z))
            }
            let w = fBoyut.width, hh = fBoyut.height
            let koseler = [CGPoint(x: 0, y: hh), CGPoint(x: w, y: hh), CGPoint(x: 0, y: 0), CGPoint(x: w, y: 0)]
            let yeni = koseler.map(uygula)
            let kayma = zip(koseler, yeni).map { hypot($0.x - $1.x, $0.y - $1.y) / max(w, hh) }.max() ?? 1
            if kayma <= enFazlaKayma, kayma > 0.002 {
                let f = CIFilter.perspectiveTransform()
                f.inputImage = sonucGoruntu
                f.topLeft = yeni[0]; f.topRight = yeni[1]; f.bottomLeft = yeni[2]; f.bottomRight = yeni[3]
                if let cikti = f.outputImage {
                    sonucGoruntu = cikti.cropped(to: CGRect(origin: .zero, size: fBoyut))
                    hizalandi = true
                }
            } else if kayma <= 0.002 {
                hizalandi = true // zaten hizalı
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
