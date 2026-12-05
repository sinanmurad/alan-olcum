"""Gerçek ölçekli AR dosyaları (USDZ): iPhone'un AR görüntüleyicisinde (AR Quick Look) 1:1 açılır.

Birim metre, yukarı ekseni Y. Tüm geometri üçgen ağı (mesh) olarak yazılır;
AR Quick Look hazır primitifleri her zaman doğru göstermediği için.

Kullanım: python -m alanolcum.hologram ../web/ar
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

from pxr import Gf, Sdf, Usd, UsdGeom, UsdShade, UsdUtils


class Sahne:
    def __init__(self, yol_usdc: Path, kok: str):
        self.stage = Usd.Stage.CreateNew(str(yol_usdc))
        UsdGeom.SetStageUpAxis(self.stage, UsdGeom.Tokens.y)
        UsdGeom.SetStageMetersPerUnit(self.stage, 1.0)
        self.kok = f"/{kok}"
        k = UsdGeom.Xform.Define(self.stage, self.kok)
        self.stage.SetDefaultPrim(k.GetPrim())
        self.malzemeler: dict[str, UsdShade.Material] = {}
        self.sayac = 0

    def malzeme(self, ad: str, renk, puruz=0.8, opaklik=1.0) -> UsdShade.Material:
        if ad in self.malzemeler:
            return self.malzemeler[ad]
        m = UsdShade.Material.Define(self.stage, f"{self.kok}/Malzeme/{ad}")
        s = UsdShade.Shader.Define(self.stage, f"{self.kok}/Malzeme/{ad}/PBR")
        s.CreateIdAttr("UsdPreviewSurface")
        s.CreateInput("diffuseColor", Sdf.ValueTypeNames.Color3f).Set(Gf.Vec3f(*renk))
        s.CreateInput("roughness", Sdf.ValueTypeNames.Float).Set(puruz)
        s.CreateInput("metallic", Sdf.ValueTypeNames.Float).Set(0.0)
        s.CreateInput("opacity", Sdf.ValueTypeNames.Float).Set(opaklik)
        m.CreateSurfaceOutput().ConnectToSource(s.ConnectableAPI(), "surface")
        self.malzemeler[ad] = m
        return m

    def _mesh(self, noktalar, yuzler, malzeme):
        self.sayac += 1
        mesh = UsdGeom.Mesh.Define(self.stage, f"{self.kok}/Parca_{self.sayac:03d}")
        mesh.CreatePointsAttr([Gf.Vec3f(*p) for p in noktalar])
        mesh.CreateFaceVertexCountsAttr([len(f) for f in yuzler])
        mesh.CreateFaceVertexIndicesAttr([i for f in yuzler for i in f])
        mesh.CreateSubdivisionSchemeAttr("none")
        mesh.CreateDoubleSidedAttr(True)  # yüz yönü hatası olsa da görünür
        UsdShade.MaterialBindingAPI.Apply(mesh.GetPrim()).Bind(malzeme)
        return mesh

    def kutu(self, x0, y0, z0, x1, y1, z1, malzeme):
        """Eksenlere hizalı kutu: köşelerden köşeye (metre)."""
        p = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
             (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
        f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (0, 4, 7, 3)]
        return self._mesh(p, f, malzeme)

    def silindir(self, cx, cz, y0, y1, r, malzeme, n=24):
        p = []
        for y in (y0, y1):
            for k in range(n):
                a = 2 * math.pi * k / n
                p.append((cx + r * math.cos(a), y, cz + r * math.sin(a)))
        p += [(cx, y0, cz), (cx, y1, cz)]
        f = [(k, (k + 1) % n, n + (k + 1) % n, n + k) for k in range(n)]
        f += [(2 * n, (k + 1) % n, k) for k in range(n)]
        f += [(2 * n + 1, n + k, n + (k + 1) % n) for k in range(n)]
        return self._mesh(p, f, malzeme)

    def kure(self, cx, cy, cz, r, malzeme, n=20, m=12):
        p = [(cx, cy + r, cz)]
        for i in range(1, m):
            t = math.pi * i / m
            for k in range(n):
                a = 2 * math.pi * k / n
                p.append((cx + r * math.sin(t) * math.cos(a), cy + r * math.cos(t), cz + r * math.sin(t) * math.sin(a)))
        p.append((cx, cy - r, cz))
        alt = len(p) - 1
        f = [(0, 1 + (k + 1) % n, 1 + k) for k in range(n)]
        for i in range(m - 2):
            b = 1 + i * n
            f += [(b + k, b + (k + 1) % n, b + n + (k + 1) % n, b + n + k) for k in range(n)]
        b = 1 + (m - 2) * n
        f += [(alt, b + k, b + (k + 1) % n) for k in range(n)]
        return self._mesh(p, f, malzeme)

    def paketle(self, yol_usdz: Path):
        self.stage.GetRootLayer().Save()
        ok = UsdUtils.CreateNewARKitUsdzPackage(self.stage.GetRootLayer().realPath, str(yol_usdz))
        if not ok:
            raise RuntimeError("USDZ paketlenemedi")


def cetvel(cikti: Path) -> Path:
    """2×2 m çerçeve, 50 cm'de bir kırmızı çentik, köşede 1 m direk. Şeritle karşılaştırmak için."""
    s = Sahne(cikti / "cetvel.usdc", "Cetvel")
    beyaz = s.malzeme("beyaz", (0.95, 0.95, 0.95))
    kirmizi = s.malzeme("kirmizi", (0.85, 0.1, 0.1))
    L, w, h = 2.0, 0.03, 0.01
    s.kutu(0, 0, 0, L, h, w, beyaz)
    s.kutu(0, 0, L - w, L, h, L, beyaz)
    s.kutu(0, 0, 0, w, h, L, beyaz)
    s.kutu(L - w, 0, 0, L, h, L, beyaz)
    for i in range(5):  # 0, 0.5, 1, 1.5, 2 m çentikleri (iki kenarda)
        d = min(i * 0.5, L - 0.01)
        s.kutu(d, 0, -0.06, d + 0.01, 0.015, w, kirmizi)
        s.kutu(-0.06, 0, d, w, 0.015, d + 0.01, kirmizi)
    s.kutu(0, 0, 0, 0.04, 1.0, 0.04, kirmizi)  # 1 m direk, orijin köşesinde
    s.kutu(-0.005, 0.495, -0.005, 0.045, 0.505, 0.045, beyaz)  # 50 cm bandı
    yol = cikti / "cetvel.usdz"
    s.paketle(yol)
    return yol


def ornek_bahce(cikti: Path) -> Path:
    """4×3 m örnek peyzaj: çim, 1 m taş yol, iki ağaç, bank, bordür. Kırmızı direk = başlangıç köşesi."""
    s = Sahne(cikti / "ornek_bahce.usdc", "Bahce")
    cim = s.malzeme("cim", (0.25, 0.55, 0.2), 0.95)
    tas = s.malzeme("tas", (0.62, 0.6, 0.56), 0.9)
    bordur = s.malzeme("bordur", (0.8, 0.78, 0.72))
    govde = s.malzeme("govde", (0.35, 0.22, 0.12))
    yaprak = s.malzeme("yaprak", (0.15, 0.42, 0.15))
    ahsap = s.malzeme("ahsap", (0.55, 0.36, 0.2))
    kirmizi = s.malzeme("kirmizi", (0.85, 0.1, 0.1))
    G, D = 4.0, 3.0  # x yönünde 4 m, z yönünde 3 m
    s.kutu(0, 0, 0, G, 0.01, D, cim)
    s.kutu(0, 0.0, 1.0, G, 0.025, 2.0, tas)  # 1 m genişliğinde yol, x boyunca
    b, bh = 0.08, 0.10
    s.kutu(0, 0, 0, G, bh, b, bordur)
    s.kutu(0, 0, D - b, G, bh, D, bordur)
    s.kutu(0, 0, 0, b, bh, D, bordur)
    s.kutu(G - b, 0, 0, G, bh, D, bordur)
    for x, z in ((0.9, 0.5), (3.1, 2.5)):
        s.silindir(x, z, 0, 1.3, 0.07, govde)
        s.kure(x, 1.75, z, 0.55, yaprak)
    s.kutu(1.25, 0, 2.15, 2.75, 0.45, 2.6, ahsap)  # 1.5 m bank
    s.kutu(0, 0, 0, 0.05, 0.8, 0.05, kirmizi)  # başlangıç köşesi direği
    yol = cikti / "ornek_bahce.usdz"
    s.paketle(yol)
    return yol


def onizleme(cikti: Path) -> None:
    """Bağlantılar için üstten görünüş resimleri (AR bağlantısı bir <img> ister)."""
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.patches import Circle, Rectangle

    fig, ax = plt.subplots(figsize=(4, 3), dpi=150)
    ax.add_patch(Rectangle((0, 0), 4, 3, color="#3f8c33"))
    ax.add_patch(Rectangle((0, 1), 4, 1, color="#9e9a8f"))
    ax.add_patch(Rectangle((1.25, 2.15), 1.5, 0.45, color="#8c5c33"))
    for x, z in ((0.9, 0.5), (3.1, 2.5)):
        ax.add_patch(Circle((x, z), 0.55, color="#266b26"))
    ax.add_patch(Rectangle((-0.05, -0.05), 0.1, 0.1, color="#d91a1a"))
    ax.set_xlim(-0.2, 4.2), ax.set_ylim(-0.2, 3.2), ax.set_aspect("equal"), ax.axis("off")
    ax.set_title("Örnek bahçe · 4 × 3 m", fontsize=10, color="white")
    fig.tight_layout()
    fig.savefig(cikti / "ornek_bahce.png", facecolor="#17251d")
    plt.close(fig)

    fig, ax = plt.subplots(figsize=(4, 3), dpi=150)
    ax.add_patch(Rectangle((0, 0), 2, 2, fill=False, ec="white", lw=3))
    for i in range(5):
        ax.plot([i * 0.5, i * 0.5], [-0.08, 0.04], color="#d91a1a", lw=2)
        ax.plot([-0.08, 0.04], [i * 0.5, i * 0.5], color="#d91a1a", lw=2)
    ax.add_patch(Rectangle((-0.03, -0.03), 0.06, 0.06, color="#d91a1a"))
    ax.set_xlim(-0.4, 2.4), ax.set_ylim(-0.3, 2.3), ax.set_aspect("equal"), ax.axis("off")
    ax.set_title("Ölçek testi · 2 × 2 m çerçeve", fontsize=10, color="white")
    fig.tight_layout()
    fig.savefig(cikti / "cetvel.png", facecolor="#17251d")
    plt.close(fig)


def uyum_kontrolu(yol: Path) -> list[str]:
    """ARKit için temel kurallar: varsayılan prim, metre birimi, Y yukarı, yalnızca UsdPreviewSurface."""
    st = Usd.Stage.Open(str(yol))
    hatalar = []
    if not st.GetDefaultPrim():
        hatalar.append("varsayılan prim yok")
    if UsdGeom.GetStageMetersPerUnit(st) != 1.0:
        hatalar.append("birim metre değil")
    if UsdGeom.GetStageUpAxis(st) != UsdGeom.Tokens.y:
        hatalar.append("yukarı ekseni Y değil")
    for prim in st.Traverse():
        if prim.GetTypeName() == "Shader" and UsdShade.Shader(prim).GetIdAttr().Get() != "UsdPreviewSurface":
            hatalar.append(f"desteklenmeyen shader: {prim.GetPath()}")
    return hatalar


if __name__ == "__main__":
    hedef = Path(sys.argv[1] if len(sys.argv) > 1 else "ar")
    hedef.mkdir(parents=True, exist_ok=True)
    for y in (cetvel(hedef), ornek_bahce(hedef)):
        print(y, y.stat().st_size, "bayt, hatalar:", uyum_kontrolu(y))
    onizleme(hedef)
    for p in hedef.glob("*.usdc"):
        p.unlink()
