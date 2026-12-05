// Kütüphanedeki her modelin dosyası var mı ve Apple'ın kendi yükleyicileriyle (RealityKit, ModelIO) açılıyor mu?
// Kullanım: swift ci/kutuphane_kontrol.swift <Kutuphane klasörü> <Kutuphane.swift>
import Foundation
import ModelIO
import RealityKit
setvbuf(stdout, nil, _IONBF, 0)

let klasor = URL(fileURLWithPath: CommandLine.arguments[1])
let kaynak = try String(contentsOfFile: CommandLine.arguments[2], encoding: .utf8)
let rx = try NSRegularExpression(pattern: #"\.init\(id: "([a-z_0-9]+)""#)
let idler = rx.matches(in: kaynak, range: NSRange(kaynak.startIndex..., in: kaynak)).map { String(kaynak[Range($0.range(at: 1), in: kaynak)!]) }
print("katalogda \(idler.count) model")
var hata = 0
for id in idler {
    let url = klasor.appendingPathComponent("\(id).usdz")
    guard FileManager.default.fileExists(atPath: url.path) else { print("EKSİK DOSYA: \(id)"); hata += 1; continue }
    let asset = MDLAsset(url: url)
    var mesh = 0, doku = 0
    for i in 0..<asset.count {
        func gez(_ o: MDLObject) {
            if let m = o as? MDLMesh {
                mesh += 1
            }
            for c in o.children.objects { gez(c) }
        }
        gez(asset.object(at: i))
    }
    var rk = "?"
    do {
        let e = try Entity.load(contentsOf: url)
        let b = e.visualBounds(relativeTo: nil)
        rk = String(format: "RealityKit tamam, boy %.2f m", b.extents.y)
        // Doku RealityKit'te gerçekten bağlı mı?
        func dokuSay(_ x: Entity) -> Int {
            var n = 0
            if let m = x.components[ModelComponent.self] {
                for mat in m.materials {
                    if let p = mat as? PhysicallyBasedMaterial, p.baseColor.texture != nil { n += 1 }
                    if let u = mat as? UnlitMaterial, u.color.texture != nil { n += 1 }
                }
            }
            return n + x.children.reduce(0) { $0 + dokuSay($1) }
        }
        doku = dokuSay(e)
        if b.extents.y <= 0.01 { rk += " (BOŞ)"; hata += 1 }
    } catch {
        rk = "RealityKit HATA: \(error)"
        hata += 1
    }
    let gerekliDoku = id.hasPrefix("ph_")
    if mesh == 0 { hata += 1 }
    if gerekliDoku && doku == 0 { hata += 1 }
    print("\(id): ağ \(mesh) (ModelIO), dokulu malzeme (RealityKit) \(doku)\(gerekliDoku && doku == 0 ? " (DOKU YOK!)" : "") · \(rk)")
}
if hata > 0 { print("SORUN: \(hata)"); exit(1) }
print("TÜM MODELLER AÇILIYOR")
