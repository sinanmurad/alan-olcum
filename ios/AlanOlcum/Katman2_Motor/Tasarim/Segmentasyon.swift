import CoreGraphics
import CoreML
import CoreVideo
import Foundation

/// Görseldeki her pikselin ne olduğunu bulur (çim, döşeme, toprak, çakıl, ağaç, duvar…): Apple'ın CoreML
/// DETR modeli (Apache-2.0, 133 sınıf, telefonun yapay zekâ çipinde). Model yoksa nil döner; o zaman renk analizi kullanılır.
enum Segmentasyon {
    static let modelAdi = "DETRResnet50SemanticSegmentationF16"
    private static let boy = 448

    private static let model: MLModel? = {
        guard let u = Bundle.main.url(forResource: modelAdi, withExtension: "mlmodelc") else { return nil }
        let c = MLModelConfiguration()
        c.computeUnits = .all
        return try? MLModel(contentsOf: u, configuration: c)
    }()

    private static let etiketler: [String] = {
        struct Liste: Codable { var labels: [String] }
        guard let m = model, let a = m.modelDescription.metadata[MLModelMetadataKey.creatorDefinedKey] as? [String: String],
              let p = a["com.apple.coreml.model.preview.params"], let l = try? JSONDecoder().decode(Liste.self, from: Data(p.utf8))
        else { return [] }
        return l.labels
    }()

    static var hazir: Bool { model != nil && !etiketler.isEmpty }

    struct Harita {
        let w: Int, h: Int
        let sinif: [Int32]
        /// Görüntü koordinatında (0…1, v aşağı) sınıf adı.
        func ad(u: Double, v: Double) -> String? {
            let x = min(w - 1, max(0, Int(u * Double(w)))), y = min(h - 1, max(0, Int(v * Double(h))))
            let s = Int(sinif[y * w + x])
            return s >= 0 && s < Segmentasyon.etiketler.count ? Segmentasyon.etiketler[s] : nil
        }
    }

    /// Görüntüyü 448×448'e (en-boy oranı bozularak, geri eşleme kolay olsun diye) indirip çalıştırır.
    static func calistir(_ g: CGImage) -> Harita? {
        guard let m = model, !etiketler.isEmpty else { return nil }
        var pb: CVPixelBuffer?
        CVPixelBufferCreate(nil, boy, boy, kCVPixelFormatType_32ARGB, nil, &pb)
        guard let b = pb else { return nil }
        CVPixelBufferLockBaseAddress(b, [])
        let ctx = CGContext(data: CVPixelBufferGetBaseAddress(b), width: boy, height: boy, bitsPerComponent: 8,
                            bytesPerRow: CVPixelBufferGetBytesPerRow(b), space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        ctx?.interpolationQuality = .high
        ctx?.draw(g, in: CGRect(x: 0, y: 0, width: boy, height: boy))
        CVPixelBufferUnlockBaseAddress(b, [])
        guard let o = try? m.prediction(from: MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: b)])),
              let a = o.featureValue(for: "semanticPredictions")?.multiArrayValue, a.count >= 4 else { return nil }
        let sekil = a.shape.map(\.intValue)
        let h = sekil.count >= 2 ? sekil[sekil.count - 2] : boy, w = sekil.last ?? boy
        var s = [Int32](repeating: -1, count: w * h)
        for i in 0..<min(s.count, a.count) { s[i] = a[i].int32Value }
        return Harita(w: w, h: h, sinif: s)
    }

    /// Sınıf adından zemin malzemesi (malzeme, renk). Zemin olmayan (ağaç, duvar, gökyüzü, insan…) → nil.
    static func malzeme(_ ad: String) -> (String, String?)? {
        switch ad.lowercased() {
        case "grass", "playingfield": return ("cim_rulo", nil)
        case "dirt": return ("toprak", nil)
        case "gravel": return ("micir", nil)
        case "sand": return ("kum", nil)
        case "floor (wood)": return ("deck_mese", nil)
        // Bitkili yatak: üstten bakışta toprağı bitki örter (ağaç, çalı, yaprak) → bitki yatağı
        case "flower", "plant", "plant-other", "bush", "tree", "leaves", "moss", "straw": return ("malc", nil)
        case "stone", "rock": return ("beyaz_cakil", nil)
        case "pavement", "road", "platform", "rug", "floor (other)", "floor (stone)", "floor (tile)", "floor (marble)": return ("porselen", nil)
        default:
            // Etiket adları modele göre "-merged" / "-other" ekli gelebilir: köke bak
            let a = ad.lowercased()
            if a.contains("wall") || a.contains("building") || a.contains("house") { return nil }
            if a.contains("potted") { return nil }   // saksı bir obje: altı komşu zeminden doldurulur
            if ["tree", "bush", "plant", "flower", "leaves", "moss"].contains(where: { a.contains($0) }) { return ("malc", nil) }
            if a.contains("grass") { return ("cim_rulo", nil) }
            if a.contains("dirt") { return ("toprak", nil) }
            if a.contains("gravel") || a.contains("rock") || a.contains("stone") { return ("beyaz_cakil", nil) }
            if a.contains("pavement") || a.contains("floor") { return ("porselen", nil) }
            return nil
        }
    }
}
