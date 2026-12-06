// CI: indirilen bölütleme modeli derlenip çalışıyor mu, etiketlerde zemin sınıfları var mı?
import CoreML
import CoreGraphics
import CoreVideo
import Foundation

func dur(_ m: String) -> Never { print("HATA: " + m); exit(1) }
let paket = URL(fileURLWithPath: CommandLine.arguments[1])
let derli: URL
do { derli = try MLModel.compileModel(at: paket) } catch { dur("derlenemedi: \(error)") }
guard let m = try? MLModel(contentsOf: derli) else { dur("yüklenemedi") }
print("girdiler:", m.modelDescription.inputDescriptionsByName.keys.sorted(), "çıktılar:", m.modelDescription.outputDescriptionsByName.keys.sorted())
struct Liste: Codable { var labels: [String] }
guard let alanlar = m.modelDescription.metadata[MLModelMetadataKey.creatorDefinedKey] as? [String: String],
      let p = alanlar["com.apple.coreml.model.preview.params"], let l = try? JSONDecoder().decode(Liste.self, from: Data(p.utf8)) else { dur("etiket yok") }
let zemin = l.labels.filter { $0.contains("grass") || $0.contains("pavement") || $0.contains("dirt") || $0.contains("gravel") || $0.contains("sand") || $0.contains("floor") }
print("sınıf sayısı:", l.labels.count, "zemin sınıfları:", zemin)
if zemin.count < 4 { dur("zemin sınıfları eksik") }
var pb: CVPixelBuffer?
CVPixelBufferCreate(nil, 448, 448, kCVPixelFormatType_32ARGB, nil, &pb)
guard let b = pb else { dur("tampon") }
CVPixelBufferLockBaseAddress(b, [])
let ctx = CGContext(data: CVPixelBufferGetBaseAddress(b), width: 448, height: 448, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b),
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
ctx.setFillColor(CGColor(red: 0.3, green: 0.6, blue: 0.2, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 448, height: 224))
ctx.setFillColor(CGColor(red: 0.6, green: 0.8, blue: 1.0, alpha: 1)); ctx.fill(CGRect(x: 0, y: 224, width: 448, height: 224))
CVPixelBufferUnlockBaseAddress(b, [])
guard let o = try? m.prediction(from: MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: b)])),
      let a = o.featureValue(for: "semanticPredictions")?.multiArrayValue else { dur("tahmin yok") }
print("çıktı şekli:", a.shape, "tür:", a.dataType.rawValue)
print("MODEL TAMAM")
