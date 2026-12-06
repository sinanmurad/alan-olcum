# Üçüncü taraf içerik

## 3B modeller — Poly Haven (CC0)
`ios/AlanOlcum/Kaynaklar/Kutuphane/ph_*.usdz` dosyaları Poly Haven (https://polyhaven.com) modellerinden
`pipeline/alanolcum/gercekci.py` ile üretilmiştir (dokular 512 px'e küçültüldü, ağaçlar sadeleştirildi).
Lisans: CC0 1.0 — https://polyhaven.com/license . Ticari kullanım dahil serbesttir, atıf gerekmez.
İndirildikleri GitHub kopyaları ve sabit commit'ler betikte listelidir. Yaprak saydamlık haritaları
(aynı Poly Haven varlıklarının CC0 alfa dokuları) ayrı GitHub kopyalarından alınmıştır; `ALFA` tablosunda listelidir.

## Şematik modeller
Kalan `.usdz` dosyaları `pipeline/alanolcum/kutuphane.py` ile bu projede üretilmiştir.


## Zemin malzemesi dokuları (Kaynaklar/Dokular)

Tümü CC0 (kamu malı): Poly Haven (polyhaven.com) ve ambientCG (ambientcg.com) dokuları. Sabit commit'li
GitHub kopyalarından `pipeline/alanolcum/dokular.py` ile indirilir; listesi betikteki `KAYNAKLAR` tablosundadır
(Grass004, Grass001, Gravel040, PavingStones092, WoodFloor041 — ambientCG; forest_leaves_02, brown_mud_leaves_01,
forrest_ground_01, ganges_river_pebbles, concrete_floor_worn_001, wood_planks, patterned_paving_02, marble_01,
beige_wall_001, granite_tile, aerial_beach_01 — Poly Haven). "beyaz_cakil" dere taşı dokusundan türetilmiştir.
Karo/plak dokuları telefonda bu dokulardan seçilen ebatta üretilir. Çeşme sesleri projede sentezlenmiştir.

## Bölütleme modeli

`DETRResnet50SemanticSegmentationF16` — Apple, Hugging Face `apple/coreml-detr-semantic-segmentation`, Apache-2.0
(özgün model: Facebook Research DETR, Apache-2.0). 86 MB; depoya konmaz, derlemede `ci/model_indir.sh` ile indirilir.
