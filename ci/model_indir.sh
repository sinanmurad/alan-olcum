#!/bin/bash
# Apple'ın CoreML DETR anlamsal bölütleme modeli (Apache-2.0, huggingface.co/apple/coreml-detr-semantic-segmentation).
# 86 MB olduğu için depoya konmaz; derlemeden önce indirilir ve uygulamaya gömülür.
set -euo pipefail
AD=DETRResnet50SemanticSegmentationF16
HEDEF="ios/AlanOlcum/Kaynaklar/Model/$AD.mlpackage"
TABAN="https://huggingface.co/apple/coreml-detr-semantic-segmentation/resolve/main/$AD.mlpackage"
mkdir -p "$HEDEF/Data/com.apple.CoreML/weights"
for f in Manifest.json Data/com.apple.CoreML/model.mlmodel Data/com.apple.CoreML/weights/weight.bin; do
  test -s "$HEDEF/$f" || curl -fsSL --retry 3 -o "$HEDEF/$f" "$TABAN/$f"
done
ls -la "$HEDEF/Data/com.apple.CoreML/weights"
test "$(stat -f%z "$HEDEF/Data/com.apple.CoreML/weights/weight.bin" 2>/dev/null || stat -c%s "$HEDEF/Data/com.apple.CoreML/weights/weight.bin")" -gt 80000000
