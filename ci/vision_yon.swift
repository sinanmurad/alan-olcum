// Konsept hizalamasının yönünü macOS'ta sınar: Vision'ın homografisini KonseptHizalama ile aynı şekilde
// uygulayıp kaydırılmış görüntünün referansa geri oturduğunu doğrular. Ters ise çıkış kodu 1.
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import Vision
setvbuf(stdout, nil, _IONBF, 0)

let w = 640, h = 480
// Doku zengin büyük görüntü; referans ve hedef aynı görüntünün kaydırılmış kırpıntıları.
let BW = 720, BH = 560
let buyuk: CGImage = {
    let ctx = CGContext(data: nil, width: BW, height: BH, bitsPerComponent: 8, bytesPerRow: BW * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    var r = UInt64(7)
    func rnd() -> Double { r = r &* 6364136223846793005 &+ 1442695040888963407; return Double(r >> 11) / Double(1 << 53) }
    for y in stride(from: 0, to: BH, by: 4) { for x in stride(from: 0, to: BW, by: 4) {
        let v = 0.5 + 0.25 * sin(Double(x) / 23) * cos(Double(y) / 17)
        ctx.setFillColor(CGColor(red: v, green: 0.5 * v + 0.2, blue: 1 - v, alpha: 1))
        ctx.fill(CGRect(x: x, y: y, width: 4, height: 4))
    } }
    for _ in 0..<900 {
        ctx.setFillColor(CGColor(red: rnd(), green: rnd(), blue: rnd(), alpha: 1))
        let s = 4 + rnd() * 26
        if rnd() < 0.5 { ctx.fill(CGRect(x: rnd() * Double(BW), y: rnd() * Double(BH), width: s, height: s * (0.5 + rnd()))) }
        else { ctx.fillEllipse(in: CGRect(x: rnd() * Double(BW), y: rnd() * Double(BH), width: s, height: s)) }
    }
    return ctx.makeImage()!
}()
// CGImage.cropping: başlangıç üst-sol köşeden (piksel satırları yukarıdan).
let ref = buyuk.cropping(to: CGRect(x: 20, y: 20, width: w, height: h))!
let hedef = buyuk.cropping(to: CGRect(x: 50, y: 38, width: w, height: h))!
let ceviri = VNTranslationalImageRegistrationRequest(targetedCGImage: hedef, options: [:])
try VNImageRequestHandler(cgImage: ref, options: [:]).perform([ceviri])
if let t = ceviri.results?.first as? VNImageTranslationAlignmentObservation { print("translational:", t.alignmentTransform) }
guard let g = ceviri.results?.first as? VNImageTranslationAlignmentObservation else { print("Vision sonuç vermedi"); exit(2) }
let t = g.alignmentTransform
// Uygulamadaki gibi: hedefi alignmentTransform ile kaydır, referansla karşılaştır.
func fark(_ goruntu: CIImage) -> Double {
    let ci = CIContext()
    guard let c = ci.createCGImage(goruntu.composited(over: CIImage(cgImage: hedef)).cropped(to: CGRect(x: 0, y: 0, width: w, height: h)),
                                   from: CGRect(x: 0, y: 0, width: w, height: h)) else { return .infinity }
    func piksel(_ g: CGImage) -> [UInt8] {
        var b = [UInt8](repeating: 0, count: w * h * 4)
        let k = CGContext(data: &b, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        k.draw(g, in: CGRect(x: 0, y: 0, width: w, height: h)); return b
    }
    let a = piksel(c), b = piksel(ref)
    var s = 0.0
    for y in 60..<(h - 60) { for x in 60..<(w - 60) { let i = (y * w + x) * 4; for k in 0..<3 { s += abs(Double(a[i + k]) - Double(b[i + k])) } } }
    return s / Double((w - 120) * (h - 120) * 3)
}
let once = fark(CIImage(cgImage: hedef))
let sonra = fark(CIImage(cgImage: hedef).transformed(by: t))
let ters = fark(CIImage(cgImage: hedef).transformed(by: t.inverted()))
print(String(format: "ortalama fark: hizalamasız %.1f, uygulamadaki yön %.1f, ters yön %.1f", once, sonra, ters))
if sonra < 2 && sonra < ters { print("YON: dogru") } else { print("YON: YANLIS"); exit(1) }
