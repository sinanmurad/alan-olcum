"""Fotogerçekçi kütüphane: Poly Haven (CC0) modelleri glTF → USDZ.

Kaynak: Poly Haven modellerinin (CC0, https://polyhaven.com/license) GitHub'daki birebir kopyaları;
dosyalar sabit commit'lerden indirilir. Dönüşüm: üçgen ağları, UV, normaller ve renk (diffuse) dokusu
(512 px'e küçültülür; uygulama boyutu için). Birim metre, Y yukarı (glTF ile aynı).

Kullanım: python -m alanolcum.gercekci <cikti_klasoru> [onbellek]
"""
from __future__ import annotations

import io
import json
import struct
import sys
import tempfile
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image
from pxr import Gf, Sdf, Usd, UsdGeom, UsdShade, UsdUtils, Vt

# (kimlik, depo, commit, klasör, gltf dosyası)
KAYNAKLAR = [
    ("ph_saksi_bitki_1", "storystage/backstage-assets", "3fb6aceca39da733c38d5c5e2ec7ef142f059de1", "originals/polyhaven/potted_plant_01", "potted_plant_01_1k.gltf"),
    ("ph_saksi_bitki_2", "storystage/backstage-assets", "3fb6aceca39da733c38d5c5e2ec7ef142f059de1", "originals/polyhaven/potted_plant_02", "potted_plant_02_1k.gltf"),
    ("ph_saksi_bitki_4", "storystage/backstage-assets", "3fb6aceca39da733c38d5c5e2ec7ef142f059de1", "originals/polyhaven/potted_plant_04", "potted_plant_04_1k.gltf"),
    ("ph_pachira", "storystage/backstage-assets", "3fb6aceca39da733c38d5c5e2ec7ef142f059de1", "originals/polyhaven/pachira_aquatica_01", "pachira_aquatica_01_1k.gltf"),
    ("ph_calathea", "storystage/backstage-assets", "3fb6aceca39da733c38d5c5e2ec7ef142f059de1", "originals/polyhaven/calathea_orbifolia_01", "calathea_orbifolia_01_1k.gltf"),
    ("ph_anthurium", "storystage/backstage-assets", "3fb6aceca39da733c38d5c5e2ec7ef142f059de1", "originals/polyhaven/anthurium_botany_01", "anthurium_botany_01_1k.gltf"),
    ("ph_egrelti", "storystage/backstage-assets", "3fb6aceca39da733c38d5c5e2ec7ef142f059de1", "originals/polyhaven/fern_02", "fern_02_1k.gltf"),
    ("ph_saksi_kutu_1", "storystage/backstage-assets", "3fb6aceca39da733c38d5c5e2ec7ef142f059de1", "originals/polyhaven/planter_box_01", "planter_box_01_1k.gltf"),
    ("ph_saksi_kutu_3", "storystage/backstage-assets", "3fb6aceca39da733c38d5c5e2ec7ef142f059de1", "originals/polyhaven/planter_box_03", "planter_box_03_1k.gltf"),
    ("ph_kaya", "storystage/backstage-assets", "3fb6aceca39da733c38d5c5e2ec7ef142f059de1", "originals/polyhaven/boulder_01", "boulder_01_1k.gltf"),
    ("ph_kutuk", "storystage/backstage-assets", "3fb6aceca39da733c38d5c5e2ec7ef142f059de1", "originals/polyhaven/tree_stump_01", "tree_stump_01_1k.gltf"),
    ("ph_bank", "rawprogress/fable-cities", "aea8b1035030952555395de0c1de14ba693a1427", "public/assets/shared/models/painted_wooden_bench", "painted_wooden_bench_1k.gltf"),
    ("ph_lamba_1", "rawprogress/fable-cities", "aea8b1035030952555395de0c1de14ba693a1427", "public/assets/shared/models/street_lamp_01", "street_lamp_01_1k.gltf"),
    ("ph_lamba_2", "rawprogress/fable-cities", "aea8b1035030952555395de0c1de14ba693a1427", "public/assets/shared/models/street_lamp_02", "street_lamp_02_1k.gltf"),
    ("ph_masa_takimi", "Druv-4182122/Sunny-Day", "ae45bf13c55aa7b002ca38f4bfa9b097bca71d6f", "static/models", "outdoor_table_chair_set_01_1k.gltf"),
    ("ph_masa_takimi", "obamaeverywhere/Plotline2.O", "3c00eeeb7c8088ef0d3dc4f4769f830ef9d83cf7", "public/assets/models/outdoor_table_chair_set_01", "outdoor_table_chair_set_01_1k.gltf"),
    ("ph_kucuk_agac", "tuantinghuang/threejs-examples", "c12d884f173b54aac538cd2b8c10e03fea154f90", "in-class/tree_model", "tree_small_02_1k.gltf"),
    ("ph_kucuk_agac", "bhushan0705/r3f-physics-world", "4943aa8ea81c82a863c877c641c4767c89774675", "public", "tree_small_02_1k.gltf"),
    ("ph_goknar", "Joshkaki00/godotmark", "cb9d9f5a944cfe24741c528014317b960efc62a5", "art/nature-benchmark-archive-20260311_173846/fir_sapling_1k.gltf", "fir_sapling_1k.gltf"),
    ("ph_agac", "helaproject0-del/hela-engine", "d551170041af9d922c143cda21703a7feeaa43ec", "assets/models/polyhaven/island_tree_01", "island_tree_01_1k.gltf"),
    ("ph_agac", "ElerosVecchio/OptimizationWorkshop", "95d77973bed46af3fb18b8c372155dcdbde592cc", "resources/tree", "island_tree_01_1k.gltf"),
]
# Aynalardaki yaprak dokuları JPEG (saydamlık kaybolmuş). Poly Haven'ın kendi saydamlık haritası
# (aynı UV; CC0) ayrı depolardan alınır: doku adı → (depo, commit, yol). RGBA ise alfa kanalı, gri ise kendisi.
ALFA = {
    "island_tree_01_leaves_diff_1k": ("liminmsn/godot_lssgp", "06b0b17d70e892b9811bef8b1d266efd032b00d0", "assets/mode/texture/1K/shu/textures/island_tree_01_leaves_diff_1k.png"),
    "fern_02_diff_1k": ("jackhumphries/neon-paws", "447f8e1a93ce84765d915a5bf421e001c25d6038", "assets/props/fern_02/textures/fern_02_alpha_1k.png"),
    "potted_plant_01_leaves_diff_1k": ("0horane/balls", "3214137762aeeb3c89b5b80271888e063c077c14", "figuras/escenario/planta/potted_plant_01_leaves_alpha_1k.png"),
    "tree_small_02_leaves_diff_1k": ("WilliamHeikkila/RTS-II", "2f14ffdb2d649f82bafb37c8a6639a9688067841", "Imports/Tree_tree_small_02_leaves_diff_1k-tree_small_02_leaves_alpha_1k.png"),
}
EN_FAZLA_BIN = 120 * 1024 * 1024
EN_FAZLA_UCGEN = 40_000   # parça başına; fazlası sadeleştirilir (telefonda akıcı AR)
DOKU = 512


def indir(depo, commit, yol, onbellek: Path) -> bytes:
    hedef = onbellek / depo.replace("/", "_") / yol
    if hedef.exists():
        return hedef.read_bytes()
    url = f"https://raw.githubusercontent.com/{depo}/{commit}/{yol}"
    with urllib.request.urlopen(url, timeout=120) as r:
        veri = r.read()
    if veri.startswith(b"version https://git-lfs"):
        raise RuntimeError(f"LFS işaretçisi, gerçek dosya değil: {url}")
    hedef.parent.mkdir(parents=True, exist_ok=True)
    hedef.write_bytes(veri)
    return veri


TIP = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8, 5122: np.int16}
BOY = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def erisim(g, tampon, i):
    a = g["accessors"][i]
    bv = g["bufferViews"][a["bufferView"]]
    tip = np.dtype(TIP[a["componentType"]])
    n, k = a["count"], BOY[a["type"]]
    bas = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    adim = bv.get("byteStride", 0) or tip.itemsize * k
    ham = np.frombuffer(tampon, dtype=np.uint8, count=adim * (n - 1) + tip.itemsize * k, offset=bas)
    if adim == tip.itemsize * k:
        d = np.frombuffer(ham.tobytes(), dtype=tip).reshape(n, k)
    else:
        d = np.stack([np.frombuffer(ham[j * adim:j * adim + tip.itemsize * k].tobytes(), dtype=tip) for j in range(n)])
    if a.get("normalized") and tip != np.float32:
        d = d.astype(np.float32) / np.iinfo(tip).max
    return d


def alfa_ekle(renk: Image.Image, maske_veri: bytes) -> Image.Image:
    """JPEG renk dokusuna ayrı saydamlık haritasını ekler."""
    m = Image.open(io.BytesIO(maske_veri))
    if m.mode in ("RGBA", "LA"):
        a = np.asarray(m.convert("RGBA"))[..., 3].astype(np.float64)
    else:
        a = np.asarray(m).astype(np.float64)
        if a.ndim == 3:
            a = a[..., 0]
        a = a / max(a.max(), 1) * 255   # 16 bit gri haritalar dahil
    am = Image.fromarray(a.clip(0, 255).astype(np.uint8), "L").resize(renk.size, Image.BILINEAR)
    sonuc = renk.convert("RGB").convert("RGBA")
    sonuc.putalpha(am)
    return sonuc


def renk_tasir(im: Image.Image) -> Image.Image:
    """Saydam piksellerin RGB'sini en yakın opak pikselin rengiyle doldurur (alfa aynı kalır).
    Aksi halde saydam kısımlar siyah/koyu olduğu için küçültmede yaprak kenarları kararır."""
    from scipy.ndimage import distance_transform_edt
    a = np.asarray(im)
    opak = a[..., 3] >= 128
    if opak.all() or not opak.any():
        return im
    _, (iy, ix) = distance_transform_edt(~opak, return_indices=True)
    b = a.copy()
    b[..., :3] = a[iy, ix, :3]
    return Image.fromarray(b, "RGBA")


def matris(dugum):
    if "matrix" in dugum:
        return np.array(dugum["matrix"], dtype=np.float64).reshape(4, 4).T
    t = np.array(dugum.get("translation", [0, 0, 0]))
    x, y, z, w = dugum.get("rotation", [0, 0, 0, 1])
    s = np.array(dugum.get("scale", [1, 1, 1]))
    R = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    M = np.eye(4)
    M[:3, :3] = R * s
    M[:3, 3] = t
    return M


def donustur(kimlik, depo, commit, klasor, gltf_adi, cikti: Path, onbellek: Path) -> dict:
    g = json.loads(indir(depo, commit, f"{klasor}/{gltf_adi}", onbellek))
    tamponlar = []
    for b in g["buffers"]:
        veri = indir(depo, commit, f"{klasor}/{b['uri']}", onbellek)
        if len(veri) > EN_FAZLA_BIN:
            raise RuntimeError(f"çok büyük ağ ({len(veri) >> 20} MB)")
        tamponlar.append(veri)
    tampon = tamponlar[0]

    with tempfile.TemporaryDirectory() as gecici:
        gecici = Path(gecici)
        stage = Usd.Stage.CreateNew(str(gecici / f"{kimlik}.usdc"))
        UsdGeom.SetStageUpAxis(stage, UsdGeom.Tokens.y)
        UsdGeom.SetStageMetersPerUnit(stage, 1.0)
        kok = UsdGeom.Xform.Define(stage, f"/{kimlik}")
        stage.SetDefaultPrim(kok.GetPrim())

        # Malzemeler: yalnız renk dokusu (+ sabit pürüzlülük)
        malzemeler = {}
        doku_dosyalari = []
        for mi, m in enumerate(g.get("materials", [])):
            yol = f"/{kimlik}/Malzeme/M{mi}"
            mat = UsdShade.Material.Define(stage, yol)
            sh = UsdShade.Shader.Define(stage, yol + "/PBR")
            sh.CreateIdAttr("UsdPreviewSurface")
            pbr = m.get("pbrMetallicRoughness", {})
            sh.CreateInput("roughness", Sdf.ValueTypeNames.Float).Set(float(pbr.get("roughnessFactor", 0.85)) if "metallicRoughnessTexture" not in pbr else 0.8)
            sh.CreateInput("metallic", Sdf.ValueTypeNames.Float).Set(0.0)
            renk = pbr.get("baseColorFactor", [1, 1, 1, 1])
            if "baseColorTexture" in pbr:
                img = g["images"][g["textures"][pbr["baseColorTexture"]["index"]]["source"]]
                ham = indir(depo, commit, f"{klasor}/{img['uri']}", onbellek)
                im = Image.open(io.BytesIO(ham))
                kok_ad = Path(img["uri"]).stem
                if m.get("alphaMode") in ("MASK", "BLEND") and im.mode not in ("RGBA", "LA") and kok_ad in ALFA:
                    im = alfa_ekle(im, indir(*ALFA[kok_ad][:2], ALFA[kok_ad][2], onbellek))
                alfa = im.mode in ("RGBA", "LA") and m.get("alphaMode") in ("MASK", "BLEND")
                im = im.convert("RGBA" if alfa else "RGB")
                if alfa:
                    im = renk_tasir(im)  # saydam piksellere komşu yaprak rengi: küçültünce kenar kararmaz
                im.thumbnail((DOKU, DOKU))
                ad = f"{kimlik}_m{mi}.{'png' if alfa else 'jpg'}"
                im.save(gecici / ad, quality=88) if not alfa else im.save(gecici / ad)
                doku_dosyalari.append(ad)
                st = UsdShade.Shader.Define(stage, yol + "/st")
                st.CreateIdAttr("UsdPrimvarReader_float2")
                st.CreateInput("varname", Sdf.ValueTypeNames.Token).Set("st")
                tx = UsdShade.Shader.Define(stage, yol + "/doku")
                tx.CreateIdAttr("UsdUVTexture")
                tx.CreateInput("file", Sdf.ValueTypeNames.Asset).Set(ad)
                tx.CreateInput("st", Sdf.ValueTypeNames.Float2).ConnectToSource(st.ConnectableAPI(), "result")
                tx.CreateInput("wrapS", Sdf.ValueTypeNames.Token).Set("repeat")
                tx.CreateInput("wrapT", Sdf.ValueTypeNames.Token).Set("repeat")
                tx.CreateOutput("rgb", Sdf.ValueTypeNames.Float3)
                sh.CreateInput("diffuseColor", Sdf.ValueTypeNames.Color3f).ConnectToSource(tx.ConnectableAPI(), "rgb")
                if alfa:
                    tx.CreateOutput("a", Sdf.ValueTypeNames.Float)
                    sh.CreateInput("opacity", Sdf.ValueTypeNames.Float).ConnectToSource(tx.ConnectableAPI(), "a")
                    sh.CreateInput("opacityThreshold", Sdf.ValueTypeNames.Float).Set(float(m.get("alphaCutoff", 0.5)))
            else:
                sh.CreateInput("diffuseColor", Sdf.ValueTypeNames.Color3f).Set(Gf.Vec3f(*renk[:3]))
            mat.CreateSurfaceOutput().ConnectToSource(sh.ConnectableAPI(), "surface")
            malzemeler[mi] = mat

        sayac = [0]
        tum = []

        def dugum_isle(ni, ust):
            d = g["nodes"][ni]
            M = ust @ matris(d)
            if "mesh" in d:
                for p in g["meshes"][d["mesh"]]["primitives"]:
                    if p.get("mode", 4) != 4:
                        continue
                    P = erisim(g, tampon, p["attributes"]["POSITION"]).astype(np.float64)
                    P = (M @ np.c_[P, np.ones(len(P))].T).T[:, :3]
                    I = erisim(g, tampon, p["indices"]).reshape(-1) if "indices" in p else np.arange(len(P))
                    N0 = erisim(g, tampon, p["attributes"]["NORMAL"]).astype(np.float64) if "NORMAL" in p["attributes"] else None
                    T0 = erisim(g, tampon, p["attributes"]["TEXCOORD_0"]).astype(np.float32) if "TEXCOORD_0" in p["attributes"] else None
                    if len(I) // 3 > EN_FAZLA_UCGEN:
                        # Sadeleştir; yeni köşelerin UV/normali en yakın eski köşeden alınır.
                        import fast_simplification
                        from scipy.spatial import cKDTree
                        oran = 1 - EN_FAZLA_UCGEN / (len(I) // 3)
                        P2, F2 = fast_simplification.simplify(P.astype(np.float32), I.reshape(-1, 3).astype(np.int32), target_reduction=oran)
                        _, yakin = cKDTree(P).query(P2)
                        P, I = P2.astype(np.float64), F2.reshape(-1)
                        N0 = N0[yakin] if N0 is not None else None
                        T0 = T0[yakin] if T0 is not None else None
                    sayac[0] += 1
                    mesh = UsdGeom.Mesh.Define(stage, f"/{kimlik}/Parca_{sayac[0]:03d}")
                    mesh.CreatePointsAttr(Vt.Vec3fArray.FromNumpy(P.astype(np.float32)))
                    mesh.CreateFaceVertexCountsAttr(Vt.IntArray.FromNumpy(np.full(len(I) // 3, 3, dtype=np.int32)))
                    mesh.CreateFaceVertexIndicesAttr(Vt.IntArray.FromNumpy(I.astype(np.int32)))
                    mesh.CreateSubdivisionSchemeAttr("none")
                    mesh.CreateDoubleSidedAttr(bool(g.get("materials", [{}])[p.get("material", 0)].get("doubleSided", False)) if g.get("materials") else False)
                    if N0 is not None:
                        N = (M[:3, :3] @ N0.T).T
                        N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-12
                        mesh.CreateNormalsAttr(Vt.Vec3fArray.FromNumpy(N.astype(np.float32)))
                        mesh.SetNormalsInterpolation(UsdGeom.Tokens.vertex)
                    if T0 is not None:
                        T = T0.copy()
                        T[:, 1] = 1 - T[:, 1]
                        pv = UsdGeom.PrimvarsAPI(mesh).CreatePrimvar("st", Sdf.ValueTypeNames.TexCoord2fArray, UsdGeom.Tokens.vertex)
                        pv.Set(Vt.Vec2fArray.FromNumpy(T))
                    if "material" in p and p["material"] in malzemeler:
                        UsdShade.MaterialBindingAPI.Apply(mesh.GetPrim()).Bind(malzemeler[p["material"]])
                    tum.append(P)
            for c in d.get("children", []):
                dugum_isle(c, M)

        sahne = g["scenes"][g.get("scene", 0)]
        kokler = list(sahne["nodes"])
        # Poly Haven bitki paketlerinde birkaç varyant yan yana durur (ad_a, ad_b…): yalnız ilki alınır.
        import re
        adlar = [g["nodes"][n].get("name", "") for n in kokler]
        if len(kokler) > 1 and all(re.search(r"_[a-z]$|_0?\d$", a) for a in adlar):
            ek = re.search(r"(_[a-z]|_0?\d)$", adlar[0]).group(1)   # ilk varyantın eki (_a)
            kokler = [n for n, a in zip(kokler, adlar) if a.endswith(ek)]  # gövde + yaprak gibi parçalar birlikte
        for ni in kokler:
            dugum_isle(ni, np.eye(4))
        hepsi = np.vstack(tum)
        alt, ust = hepsi.min(0), hepsi.max(0)
        kaydir = Gf.Vec3d(-(alt[0] + ust[0]) / 2, -alt[1], -(alt[2] + ust[2]) / 2)
        UsdGeom.XformCommonAPI(kok).SetTranslate(kaydir)
        stage.GetRootLayer().Save()
        hedef = cikti / f"{kimlik}.usdz"
        import os
        eski = os.getcwd()
        os.chdir(gecici)
        try:
            if not UsdUtils.CreateNewARKitUsdzPackage(f"{kimlik}.usdc", str(hedef.resolve())):
                raise RuntimeError("USDZ paketlenemedi")
        finally:
            os.chdir(eski)
    boyut = hepsi.max(0) - hepsi.min(0)
    return {"kimlik": kimlik, "boy": round(float(boyut[1]), 2), "en": round(float(boyut[0]), 2),
            "derinlik": round(float(boyut[2]), 2), "kb": hedef.stat().st_size // 1024, "ucgen": 0}


if __name__ == "__main__":
    cikti = Path(sys.argv[1]); cikti.mkdir(parents=True, exist_ok=True)
    onbellek = Path(sys.argv[2] if len(sys.argv) > 2 else "/tmp/ph_onbellek")
    ozet = []
    bitti = set()
    for k in KAYNAKLAR:
        if k[0] in bitti:
            continue
        try:
            o = donustur(*k, cikti, onbellek)
            ozet.append(o)
            bitti.add(k[0])
            print(o, flush=True)
        except Exception as e:  # bir kaynak inmezse sıradaki alternatif / model denenir
            print("ATLANDI", k[0], k[1], e, flush=True)
    (cikti / "gercekci_ozet.json").write_text(json.dumps(ozet, ensure_ascii=False, indent=1))
