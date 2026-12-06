"""Zemin malzemesi dokuları (CC0: Poly Haven ve ambientCG; GitHub kopyalarından, sabit commit).

Her doku 1024 px, kesintisiz döşenir. "beyaz_cakil" dere taşından türetilir.
Kullanım: python -m alanolcum.dokular ../ios/AlanOlcum/Kaynaklar/Dokular
"""
from __future__ import annotations

import io
import sys
import urllib.parse
import urllib.request
from pathlib import Path

from PIL import Image, ImageEnhance, ImageOps

KAYNAKLAR = {
    "cim_rulo": ("spimort/TerraBrush", "66a4966f872843975e23633d66ed324072e0c066", "demo/Assets/cc0_textures/Grass/Grass004_1K-JPG_Color.jpg"),
    "cim_koyu": ("32kda/vehicle_sample", "7ce6dcb953bb006dd94fa98723398d94745779bb", "data/Grass001_1K_Color.png"),
    "malc": ("Vitexus/ishtaria-client", "1cc1017b21c3045867bcf44928789205445bfe1f", "assets/terrain/forest_leaves_02/forest_leaves_02_diff_1k.jpg"),
    "toprak": ("perfoon/Abandoned-Spaceship-Godot-Demo", "5ddf086848abdcb67414406d148dc81a8b06b15b", "Materials/Outside/brown_mud_leaves_01_diff_1k.jpg"),
    "dogal_zemin": ("chobitsX/Twinverse", "8eea85f965115ab41f256b68cd62720650857d3b", "assets/textures/woodland89/forrest_ground_01_diff_1k.jpg"),
    "micir": ("JustKoshi/UKSW_Tower_Defense_gr4", "204df2663f4a34dc6c84d33ed9f99f7367aca45a", "Resources/Towers/Stone/Gravel040_1K-JPG_Color.jpg"),
    "dere_tasi": ("sphynx-owner/parallax-mapping", "9804bb40d0f60f5b17ed951ba410a829f4fcadf8", "ganges_river_pebbles_diff_1k.jpg"),
    "beton": ("darkyboys/Drunk-Driving-Simulator", "f342aca7a3d0c381929efdc6cad6d09c42437cef", "assets/materials/raw/polyhaven/concrete floor/concrete_floor_worn_001_diff_1k.png"),
    "deck_mese": ("darkyboys/redtain", "642f96dee0b26b019f276733477a475aa0faec0f", "assets/textures/Oak Wood Planks/1k/textures/oak_wood_planks_diff_1k.png"),
    "deck_koyu": ("DrAlta/Alfredo_Metatopia_Client", "7a602e27e84778e9bb85131c62e2877b68c243a7", "src/WoodFloor041_1K_Color.jpg"),
    "kilit_parke": ("boku-ilen/landscapelab", "369de06f2acfb4fcbf1df7bd4d14cdb2d4c9954a", "Layers/Renderers/Path/Roads/RoadLanes/Textures/PavingStones092_1K_Color.jpg"),
    "desenli_tas": ("iRadEntertainment/ridiculous_shopping", "afc1f0852d7810ae35684f89734836893a9c240f", "assets/textures/patterned_paving_02_diff_1k.jpg"),
    "traverten": ("lin-shuang/wonky-walker", "b8a3c831dc368b951241aa9bf7ea6562982c54e7", "textures/marble tiles/marble_01_diff_1k.jpg"),
    "bej_taban": ("alexbieber/GTA-mini", "cfb1f29586886704f44293ff196567bb53e6164d", "assets/pbr/beige_wall_001/beige_wall_001_diff_1k.jpg"),
    "granit": ("iRadEntertainment/ridiculous_shopping", "afc1f0852d7810ae35684f89734836893a9c240f", "assets/textures/granite_tile_diff_1k.jpg"),
    "kum": ("antzGames/Godot-Foam-Water", "22e003688c2e44f64c976b4852738d516c1fed96", "scene/WaterShader/textures/aerial_beach_01_diff_1k.jpg"),
}


def indir(depo: str, commit: str, yol: str) -> Image.Image:
    url = "https://raw.githubusercontent.com/" + urllib.parse.quote(f"{depo}/{commit}/{yol}")
    veri = urllib.request.urlopen(url, timeout=120).read()
    return Image.open(io.BytesIO(veri)).convert("RGB")


def kaydet(im: Image.Image, yol: Path):
    im.resize((1024, 1024), Image.LANCZOS).save(yol, quality=82, optimize=True)


if __name__ == "__main__":
    hedef = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    hedef.mkdir(parents=True, exist_ok=True)
    for ad, (depo, commit, yol) in KAYNAKLAR.items():
        im = indir(depo, commit, yol)
        kaydet(im, hedef / f"{ad}.jpg")
        if ad == "dere_tasi":
            gri = ImageOps.grayscale(im).convert("RGB")
            beyaz = ImageEnhance.Brightness(ImageEnhance.Contrast(gri).enhance(0.8)).enhance(1.55)
            kaydet(beyaz, hedef / "beyaz_cakil.jpg")
        print(ad)
