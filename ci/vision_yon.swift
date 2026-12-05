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
let istek = VNHomographicImageRegistrationRequest(targetedCGImage: hedef, options: [:])
try VNImageRequestHandler(cgImage: ref, options: [:]).perform([istek])
guard let g = istek.results?.first as? VNImageHomographicAlignmentObservation else { print("Vision sonuç vermedi"); exit(2) }
let H = g.warpTransform
print("warpTransform:", H)

func cevir(_ ters: Bool) -> Double {
    let M = ters ? H.inverse : H
    func uygula(_ p: CGPoint) -> CGPoint {
        let v = M * SIMD3<Float>(Float(p.x), Float(p.y), 1)
        return CGPoint(x: CGFloat(v.x / v.z), y: CGFloat(v.y / v.z))
    }
    let f = CIFilter.perspectiveTransform()
    f.inputImage = CIImage(cgImage: hedef)
    f.topLeft = uygula(CGPoint(x: 0, y: h)); f.topRight = uygula(CGPoint(x: w, y: h))
    f.bottomLeft = uygula(CGPoint(x: 0, y: 0)); f.bottomRight = uygula(CGPoint(x: w, y: 0))
    let ci = CIContext()
    print("köşeler (\(ters ? "ters" : "düz")):", f.topLeft, f.topRight, f.bottomLeft, f.bottomRight)
    guard let o = f.outputImage, let cikti = ci.createCGImage(o.cropped(to: CGRect(x: 0, y: 0, width: w, height: h)), from: CGRect(x: 0, y: 0, width: w, height: h))
    else { return .infinity }
    func piksel(_ g: CGImage) -> [UInt8] {
        var b = [UInt8](repeating: 0, count: w * h * 4)
        let c = CGContext(data: &b, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(g, in: CGRect(x: 0, y: 0, width: w, height: h)); return b
    }
    let a = piksel(cikti), b = piksel(ref)
    var t = 0.0
    for y in 60..<(h - 60) { for x in 60..<(w - 60) { let i = (y * w + x) * 4; for c in 0..<3 { t += abs(Double(a[i + c]) - Double(b[i + c])) } } }
    return t / Double((w - 120) * (h - 120))
}
let dogru = cevir(false), ters = cevir(true)
print(String(format: "ortalama fark: uygulamadaki yön %.1f, ters yön %.1f", dogru, ters))
if dogru < ters { print("YON: dogru") } else { print("YON: TERS — KonseptHizalama warpTransform.inverse kullanmalı"); exit(1) }
