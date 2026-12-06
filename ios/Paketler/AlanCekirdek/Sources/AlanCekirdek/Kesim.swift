import Foundation

/// Sınır çokgenini kare ızgarayla tam keser: her hücre, çokgenin o hücreye düşen parçası olur
/// (kenardaki hücreler yarım/üçgen kalır). Böylece zemin kaplaması sınırda basamak yapmaz,
/// metraj ve hafriyat alanları ölçülen alana birebir eşit olur. Izgara (0, 0)'a hizalıdır:
/// aynı hücre her zaman aynı (i, j) indeksini alır.
public enum Kesim {
    public typealias N2 = (x: Double, y: Double)

    public struct Parca {
        public let i: Int
        public let j: Int
        public let alan: Double
        public let merkez: N2
        /// Üçgenler: her 3 köşe bir üçgen (yukarıdan bakınca saat yönünün tersi).
        public let ucgenler: [N2]
    }

    public static func parcalar(_ cokgen: [N2], hucre h: Double) -> [Parca] {
        guard cokgen.count >= 3, h > 0 else { return [] }
        let p = alanIsareti(cokgen) >= 0 ? cokgen : cokgen.reversed()
        let x0 = Int((p.map(\.x).min()! / h).rounded(.down)), x1 = Int((p.map(\.x).max()! / h).rounded(.up))
        let y0 = Int((p.map(\.y).min()! / h).rounded(.down)), y1 = Int((p.map(\.y).max()! / h).rounded(.up))
        var sonuc: [Parca] = []
        for i in x0..<max(x1, x0 + 1) {
            for j in y0..<max(y1, y0 + 1) {
                let kx0 = Double(i) * h, ky0 = Double(j) * h
                let parca = kirp(p, kx0, ky0, kx0 + h, ky0 + h)
                guard parca.count >= 3 else { continue }
                let a = alanIsareti(parca)
                guard a > 1e-9 else { continue }
                var cx = 0.0, cy = 0.0
                for k in 0..<parca.count {
                    let u = parca[k], v = parca[(k + 1) % parca.count]
                    let c = u.x * v.y - v.x * u.y
                    cx += (u.x + v.x) * c
                    cy += (u.y + v.y) * c
                }
                sonuc.append(Parca(i: i, j: j, alan: a, merkez: (cx / (6 * a), cy / (6 * a)), ucgenler: ucgenle(parca)))
            }
        }
        return sonuc
    }

    /// İşaretli alan (saat yönünün tersi pozitif).
    public static func alanIsareti(_ p: [N2]) -> Double {
        var t = 0.0
        for k in 0..<p.count { let u = p[k], v = p[(k + 1) % p.count]; t += u.x * v.y - v.x * u.y }
        return t / 2
    }

    /// Sutherland–Hodgman: çokgeni (içbükey olabilir) eksenlere hizalı dikdörtgene kırpar.
    static func kirp(_ p: [N2], _ ax: Double, _ ay: Double, _ bx: Double, _ by: Double) -> [N2] {
        var c = p
        let kenarlar: [((N2) -> Bool, (N2, N2) -> N2)] = [
            ({ $0.x >= ax }, { u, v in let t = (ax - u.x) / (v.x - u.x); return (ax, u.y + t * (v.y - u.y)) }),
            ({ $0.x <= bx }, { u, v in let t = (bx - u.x) / (v.x - u.x); return (bx, u.y + t * (v.y - u.y)) }),
            ({ $0.y >= ay }, { u, v in let t = (ay - u.y) / (v.y - u.y); return (u.x + t * (v.x - u.x), ay) }),
            ({ $0.y <= by }, { u, v in let t = (by - u.y) / (v.y - u.y); return (u.x + t * (v.x - u.x), by) }),
        ]
        for (icinde, kes) in kenarlar {
            guard !c.isEmpty else { break }
            var yeni: [N2] = []
            for k in 0..<c.count {
                let s = c[(k + c.count - 1) % c.count], e = c[k]
                if icinde(e) {
                    if !icinde(s) { yeni.append(kes(s, e)) }
                    yeni.append(e)
                } else if icinde(s) {
                    yeni.append(kes(s, e))
                }
            }
            c = yeni
        }
        // Tekrarlanan ve aynı doğrudaki köşeleri at.
        var t: [N2] = []
        for q in c where t.last.map({ abs($0.x - q.x) > 1e-9 || abs($0.y - q.y) > 1e-9 }) ?? true { t.append(q) }
        if t.count > 1, let f = t.first, let l = t.last, abs(f.x - l.x) < 1e-9, abs(f.y - l.y) < 1e-9 { t.removeLast() }
        return t
    }

    /// Kulak kırpma ile üçgenleme (içbükey parçalar için); takılırsa yelpazeye düşer.
    public static func ucgenle(_ p: [N2]) -> [N2] {
        var v = p
        var cikti: [N2] = []
        func capraz(_ a: N2, _ b: N2, _ c: N2) -> Double { (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) }
        func icinde(_ q: N2, _ a: N2, _ b: N2, _ c: N2) -> Bool {
            capraz(a, b, q) >= -1e-12 && capraz(b, c, q) >= -1e-12 && capraz(c, a, q) >= -1e-12
        }
        var koruma = 0
        while v.count > 3 && koruma < 10_000 {
            koruma += 1
            var bulundu = false
            for k in 0..<v.count {
                let a = v[(k + v.count - 1) % v.count], b = v[k], c = v[(k + 1) % v.count]
                let cr = capraz(a, b, c)
                if cr <= 1e-12 { if abs(cr) <= 1e-12 { v.remove(at: k); bulundu = true; break }; continue }
                if v.enumerated().contains(where: { $0.offset != k && $0.offset != (k + v.count - 1) % v.count && $0.offset != (k + 1) % v.count && icinde($0.element, a, b, c) }) { continue }
                cikti += [a, b, c]
                v.remove(at: k)
                bulundu = true
                break
            }
            if !bulundu { break }
        }
        if v.count == 3 {
            if capraz(v[0], v[1], v[2]) > 1e-12 { cikti += v }
        } else if v.count > 3 {
            for k in 1..<(v.count - 1) where capraz(v[0], v[k], v[k + 1]) > 1e-12 { cikti += [v[0], v[k], v[k + 1]] }
        }
        return cikti
    }
}
