// CI: USDZ dışa aktarma (müşteriye uygulamasız gönderim) gerçekten dokulu zemin ve objeyle dosya üretiyor mu?
// Kullanım: cp ci/usdz_kontrol.swift /tmp/uk/main.swift && swiftc /tmp/uk/main.swift ios/AlanOlcum/Konsept/USDZDisa.swift -o /tmp/uk/k && /tmp/uk/k <kütüphane.usdz>
import CoreGraphics
import Foundation
import SceneKit

func dur(_ m: String) -> Never { print("HATA: " + m); exit(1) }

let objeDosyasi = URL(fileURLWithPath: CommandLine.arguments[1])
// 64×64 doku: üst yarı kırmızı, alt yarı mavi
let w = 64, h = 64
var px = [UInt8](repeating: 255, count: w * h * 4)
for y in 0..<h { for x in 0..<w { let i = (y * w + x) * 4; px[i] = y < h / 2 ? 220 : 20; px[i + 1] = 30; px[i + 2] = y < h / 2 ? 20 : 220 } }
let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let doku = ctx.makeImage()!

let zemin = USDZDisa.Zemin(konum: [[0, 0, 0], [3, 0, 0], [3, 0, 2], [0, 0, 2]], uv: [[0, 0], [1, 0], [1, 1], [0, 1]],
                           dizin: [0, 2, 1, 0, 3, 2], doku: doku)
let obje = USDZDisa.Obje(dosya: objeDosyasi, konum: [1.5, 0, 1], aciDerece: 30, boy: 0.9)
let hedef = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tasarim_test.usdz")
do { try USDZDisa.yaz(zeminler: [zemin], objeler: [obje], hedef: hedef) } catch { dur("yazılamadı: \(error)") }

let veri = try! Data(contentsOf: hedef)
print("usdz boyutu:", veri.count / 1024, "KB")
// USDZ = sıkıştırılmamış zip; içindeki dosya adlarında doku olmalı.
let metin = String(decoding: veri.prefix(4_000_000), as: UTF8.self)
let dokuVar = [".png", ".jpg", ".jpeg"].contains { metin.contains($0) }
if !dokuVar { dur("USDZ içinde doku dosyası yok") }

guard let geri = try? SCNScene(url: hedef, options: nil) else { dur("USDZ geri okunamadı") }
var zeminBulundu = false, objeAgi = 0
geri.rootNode.enumerateHierarchy { n, _ in
    if n.name?.contains("Zemin") == true, n.geometry != nil || !n.childNodes.isEmpty { zeminBulundu = true }
    if n.geometry != nil { objeAgi += 1 }
}
let (a, b) = geri.rootNode.boundingBox
print("ağ sayısı:", objeAgi, "sınır:", a, b)
if !zeminBulundu { dur("zemin düğümü yok") }
if objeAgi < 2 { dur("obje ağı yok") }
if Float(b.y) - Float(a.y) < 0.5 { dur("obje boyu uygulanmamış") }
print("USDZ TAMAM")
