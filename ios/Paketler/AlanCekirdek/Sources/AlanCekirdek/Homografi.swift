import Foundation

/// Düzlemden düzleme izdüşüm (3×3). Kuşbakışı tasarım görselini (GPT vb.) ölçülen plana oturtmak için:
/// görselde sınır köşelerine dokunulur (P1…Pn), plan ↔ görsel eşlemesi bu köşelerden en küçük kareler ile kurulur.
public struct Homografi {
    /// h[0…7], h33 = 1. (x, y) → ((h0 x + h1 y + h2) / w, (h3 x + h4 y + h5) / w), w = h6 x + h7 y + 1
    public let h: [Double]

    /// En az 4 eşleşen nokta (kaynak → hedef). Çözülemezse nil.
    public init?(_ kaynak: [Kesim.N2], _ hedef: [Kesim.N2]) {
        let n = min(kaynak.count, hedef.count)
        guard n >= 4 else { return nil }
        // Ölçek dengesi için iki tarafı da ortala/ölçekle
        func normal(_ p: [Kesim.N2]) -> (cx: Double, cy: Double, s: Double) {
            let cx = p.map(\.x).reduce(0, +) / Double(p.count), cy = p.map(\.y).reduce(0, +) / Double(p.count)
            var d = 0.0
            for q in p { d += ((q.x - cx) * (q.x - cx) + (q.y - cy) * (q.y - cy)).squareRoot() }
            d /= Double(p.count)
            return (cx, cy, d > 1e-12 ? 1.4142135623730951 / d : 1)
        }
        let a = Array(kaynak.prefix(n)), b = Array(hedef.prefix(n))
        let na = normal(a), nb = normal(b)
        var M = [[Double]](repeating: [Double](repeating: 0, count: 8), count: 8)
        var r = [Double](repeating: 0, count: 8)
        for i in 0..<n {
            let x = (a[i].x - na.cx) * na.s, y = (a[i].y - na.cy) * na.s
            let u = (b[i].x - nb.cx) * nb.s, v = (b[i].y - nb.cy) * nb.s
            let s1: [Double] = [x, y, 1, 0, 0, 0, -u * x, -u * y]
            let s2: [Double] = [0, 0, 0, x, y, 1, -v * x, -v * y]
            for (s, t) in [(s1, u), (s2, v)] {
                for j in 0..<8 {
                    r[j] += s[j] * t
                    for k in 0..<8 { M[j][k] += s[j] * s[k] }
                }
            }
        }
        guard let c = Homografi.coz(M, r) else { return nil }
        // Normalizasyonu geri al: H = Tb⁻¹ · Hn · Ta
        let Hn: [[Double]] = [[c[0], c[1], c[2]], [c[3], c[4], c[5]], [c[6], c[7], 1]]
        let Ta: [[Double]] = [[na.s, 0, -na.s * na.cx], [0, na.s, -na.s * na.cy], [0, 0, 1]]
        let Tbi: [[Double]] = [[1 / nb.s, 0, nb.cx], [0, 1 / nb.s, nb.cy], [0, 0, 1]]
        let H = Homografi.carp(Tbi, Homografi.carp(Hn, Ta))
        guard abs(H[2][2]) > 1e-12 else { return nil }
        let z = H[2][2]
        h = [H[0][0] / z, H[0][1] / z, H[0][2] / z, H[1][0] / z, H[1][1] / z, H[1][2] / z, H[2][0] / z, H[2][1] / z]
    }

    public func uygula(_ p: Kesim.N2) -> Kesim.N2? {
        let w = h[6] * p.x + h[7] * p.y + 1
        guard abs(w) > 1e-9 else { return nil }
        return ((h[0] * p.x + h[1] * p.y + h[2]) / w, (h[3] * p.x + h[4] * p.y + h[5]) / w)
    }

    /// Eşlemenin köşelerdeki ortalama hatası (hedef biriminde).
    public func hata(_ kaynak: [Kesim.N2], _ hedef: [Kesim.N2]) -> Double {
        var t = 0.0
        for (a, b) in zip(kaynak, hedef) {
            guard let q = uygula(a) else { return .infinity }
            t += ((q.x - b.x) * (q.x - b.x) + (q.y - b.y) * (q.y - b.y)).squareRoot()
        }
        return t / Double(max(1, min(kaynak.count, hedef.count)))
    }

    static func carp(_ a: [[Double]], _ b: [[Double]]) -> [[Double]] {
        var c = [[Double]](repeating: [0, 0, 0], count: 3)
        for i in 0..<3 { for j in 0..<3 { for k in 0..<3 { c[i][j] += a[i][k] * b[k][j] } } }
        return c
    }

    /// Gauss eleme (kısmi pivotlu).
    static func coz(_ A: [[Double]], _ b: [Double]) -> [Double]? {
        let n = b.count
        var m = A, r = b
        for c in 0..<n {
            var p = c
            for i in (c + 1)..<n where abs(m[i][c]) > abs(m[p][c]) { p = i }
            guard abs(m[p][c]) > 1e-12 else { return nil }
            m.swapAt(c, p); r.swapAt(c, p)
            for i in (c + 1)..<n {
                let f = m[i][c] / m[c][c]
                if f == 0 { continue }
                for j in c..<n { m[i][j] -= f * m[c][j] }
                r[i] -= f * r[c]
            }
        }
        var x = [Double](repeating: 0, count: n)
        for i in stride(from: n - 1, through: 0, by: -1) {
            var s = r[i]
            for j in (i + 1)..<n { s -= m[i][j] * x[j] }
            x[i] = s / m[i][i]
        }
        return x
    }
}
