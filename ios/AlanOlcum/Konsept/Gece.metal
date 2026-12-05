#include <metal_stdlib>
using namespace metal;

// Gece görünümü: kameradan gelen gerçek dünya (sanal içerik olmayan pikseller) karartılıp maviye çekilir;
// sanal bahçe (zemin, bitkiler, lambalar) hafif kararır, lambaların ışığı öne çıkar.
// Derinlik 0 ya da 1: o pikselde sanal içerik yok (RealityKit ters-Z; iki kural da kapsanır).
kernel void geceFiltresi(texture2d<float, access::read> renk [[texture(0)]],
                         texture2d<float, access::read> derinlik [[texture(1)]],
                         texture2d<float, access::write> hedef [[texture(2)]],
                         constant float &guc [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= hedef.get_width() || gid.y >= hedef.get_height()) return;
    float4 c = renk.read(gid);
    uint2 dg = uint2(min(gid.x * derinlik.get_width() / hedef.get_width(), derinlik.get_width() - 1),
                     min(gid.y * derinlik.get_height() / hedef.get_height(), derinlik.get_height() - 1));
    float d = derinlik.read(dg).r;
    bool sanal = d > 0.000001 && d < 0.999999;
    float parlak = dot(c.rgb, float3(0.299, 0.587, 0.114));
    float3 gece = mix(float3(parlak), c.rgb, 0.35) * float3(0.16, 0.19, 0.30);
    float3 sonuc = sanal ? c.rgb * 0.75 : gece;
    hedef.write(float4(mix(c.rgb, sonuc, guc), 1.0), gid);
}
