#version 440
// What ThemeReveal shows: a picture of the desktop, and waves spreading over it
// from the top center, each leaving another picture behind. A wave's edge is
// made of characters that thin out. Qt loads the compiled reveal.frag.qsb, so
// rebuild it after a change:
//   nix shell nixpkgs#qt6.qtshadertools -c qsb --qt6 -o reveal.frag.qsb reveal.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float band;     // width of an edge, as a share of the whole distance
    float ramp;     // number of characters in glyphs
    float base;     // picture under the waves; 0 is the real desktop
    mat4 waves;     // eight waves, oldest first: progress (0 to 1), picture
    vec4 island;    // x, y, width, height
    vec4 barRect;
    vec2 size;
    vec2 cell;      // size of one character
};
layout(binding = 1) uniform sampler2D glyphs; // one row, sparse to dense
layout(binding = 2) uniform sampler2D bar;    // the real desktop's bar
layout(binding = 3) uniform sampler2D picture1;
layout(binding = 4) uniform sampler2D picture2;
layout(binding = 5) uniform sampler2D picture3;
layout(binding = 6) uniform sampler2D picture4;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

bool inside(vec2 p, vec4 r) {
    return p.x >= r.x && p.y >= r.y && p.x < r.x + r.z && p.y < r.y + r.w;
}

vec4 look(float picture, vec2 p) {
    vec2 uv = p / size;
    if (picture < 0.5) {
        // See-through, except that the live bar may be a theme ahead.
        return inside(p, barRect) ? texture(bar, (p - barRect.xy) / barRect.zw) : vec4(0.0);
    }
    if (picture < 1.5) return vec4(texture(picture1, uv).rgb, 1.0);
    if (picture < 2.5) return vec4(texture(picture2, uv).rgb, 1.0);
    if (picture < 3.5) return vec4(texture(picture3, uv).rgb, 1.0);
    return vec4(texture(picture4, uv).rgb, 1.0);
}

void main() {
    vec2 p = qt_TexCoord0 * size;
    vec2 id = floor(p / cell);
    vec2 center = min((id + 0.5) * cell, size - 0.5);

    // Distance from the top center, uneven so an edge doesn't read as a curve.
    float jitter = band * 0.4;
    float d = length(center - vec2(size.x * 0.5, 0.0)) / length(vec2(size.x * 0.5, size.y))
        + hash(id) * jitter;

    float shown = base;
    vec4 c = look(base, p);
    for (int i = 0; i < 8; i++) {
        vec2 wave = i % 2 == 0 ? waves[i / 2].xy : waves[i / 2].zw;
        // 0 is untouched, 1 is fully the wave's picture.
        float t = (wave.x * (1.0 + band + jitter) - d) / band;
        if (wave.x <= 0.0 || t <= 0.0) continue;
        vec4 next = look(wave.y, p);
        if (t < 1.0) {
            float n = min(floor((1.0 - t) * ramp), ramp - 1.0);
            vec2 f = fract(p / cell);
            float ink = texture(glyphs, vec2((n + f.x) / ramp, f.y)).a;
            // One color per character, unless it's the real desktop's.
            next = mix(next, shown < 0.5 ? c : look(shown, center), ink);
        }
        c = next;
        shown = wave.y;
    }

    // The island is never covered, so it stays live while browsing.
    if (inside(p, island)) c = vec4(0.0);
    fragColor = c * qt_Opacity;
}
