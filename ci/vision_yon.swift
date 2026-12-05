// Konsept hizalamasının yönünü macOS'ta sınar: Vision'ın homografisini KonseptHizalama ile aynı şekilde
// uygulayıp kaydırılmış görüntünün referansa geri oturduğunu doğrular. Ters ise çıkış kodu 1.
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import Vision

let w = 640, h = 480
func desen(dx: Int, dy: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    var r = UInt64(42)
    for _ in 0..<300 {
        r = r &* 6364136223846793005 &+ 1442695040888963407
        let x = Int(r >> 33) % w, y = Int(r >> 13) % h, s = 8 + Int(r >> 50) % 30
        ctx.setFillColor(CGColor(red: CGFloat(r % 7) / 7, green: CGFloat(r % 11) / 11, blue: CGFloat(r % 13) / 13, alpha: 1))
        ctx.fill(CGRect(x: x + dx, y: y + dy, width: s, height: s))
    }
    return ctx.makeImage()!
}
let ref = desen(dx: 0, dy: 0)
let hedef = desen(dx: 30, dy: 18)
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
    let cikti = ci.createCGImage(f.outputImage!.cropped(to: CGRect(x: 0, y: 0, width: w, height: h)), from: CGRect(x: 0, y: 0, width: w, height: h))!
    func piksel(_ g: CGImage) -> [UInt8] {
        var b = [UInt8](repeating: 0, count: w * h * 4)
        let c = CGContext(data: &b, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(g, in: CGRect(x: 0, y: 0, width: w, height: h)); return b
    }
    let a = piksel(cikti), b = piksel(ref)
    var t = 0.0
    for y in 60..<(h - 60) { for x in 60..<(w - 60) { let i = (y * w + x) * 4; t += abs(Double(a[i]) - Double(b[i])) } }
    return t / Double((w - 120) * (h - 120))
}
let dogru = cevir(false), ters = cevir(true)
print(String(format: "ortalama fark: uygulamadaki yön %.1f, ters yön %.1f", dogru, ters))
if dogru < ters { print("YON: dogru") } else { print("YON: TERS — KonseptHizalama warpTransform.inverse kullanmalı"); exit(1) }
