// CI teşhis: bölütleme modeli kuşbakışı bir GPT bahçe görselinde hangi sınıfları buluyor? (pay + kaba harita)
import CoreML
import CoreGraphics
import CoreVideo
import Foundation
import ImageIO

func dur(_ m: String) -> Never { print("HATA: " + m); exit(1) }
let derli = try! MLModel.compileModel(at: URL(fileURLWithPath: CommandLine.arguments[1]))
let m = try! MLModel(contentsOf: derli)
struct Liste: Codable { var labels: [String] }
let alanlar = m.modelDescription.metadata[MLModelMetadataKey.creatorDefinedKey] as! [String: String]
let etiket = try! JSONDecoder().decode(Liste.self, from: Data(alanlar["com.apple.coreml.model.preview.params"]!.utf8)).labels
guard let kay = CGImageSourceCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[2]) as CFURL, nil),
      let g = CGImageSourceCreateImageAtIndex(kay, 0, nil) else { dur("görsel") }
var pb: CVPixelBuffer?
CVPixelBufferCreate(nil, 448, 448, kCVPixelFormatType_32ARGB, nil, &pb)
let b = pb!
CVPixelBufferLockBaseAddress(b, [])
let ctx = CGContext(data: CVPixelBufferGetBaseAddress(b), width: 448, height: 448, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b),
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
ctx.interpolationQuality = .high
ctx.draw(g, in: CGRect(x: 0, y: 0, width: 448, height: 448))
CVPixelBufferUnlockBaseAddress(b, [])
let o = try! m.prediction(from: MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: b)]))
let a = o.featureValue(for: "semanticPredictions")!.multiArrayValue!
let s = a.shape.map(\.intValue), h = s[s.count - 2], w = s.last!
var say: [Int: Int] = [:]
for i in 0..<(w * h) { say[a[i].intValue, default: 0] += 1 }
for (k, n) in say.sorted(by: { $0.value > $1.value }) { print(String(format: "%5.1f%%  %d  %@", Double(n) * 100 / Double(w * h), k, k < etiket.count ? etiket[k] : "?")) }
var kod: [Int: Character] = [:]; let harf = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
for (i, (k, _)) in say.sorted(by: { $0.value > $1.value }).enumerated() { kod[k] = i < harf.count ? harf[i] : "?" }
print("harita (üst = görselin üstü):")
for y in stride(from: 0, to: h, by: max(1, h / 24)) {
    var satir = ""
    for x in stride(from: 0, to: w, by: max(1, w / 24)) { satir.append(kod[a[y * w + x].intValue] ?? ".") }
    print(satir)
}
