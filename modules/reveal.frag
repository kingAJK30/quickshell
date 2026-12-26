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
    vec4 islandWas; // where the island was before the last wave; empty if gone
    vec4 barRect;
    vec2 size;
    vec2 cell;      // size of one character
    // Pictures taken with the picker open have it in them: within unclean, use
    // cleanPicture instead, which shows the theme of picture number cleanOf.
    vec4 unclean;
    float cleanOf;
    float rebuiltOf;  // the picture that rebuilt belongs to
    float folding;  // whether the picker is closing just now
    float last;     // progress of the last wave
};
layout(binding = 1) uniform sampler2D glyphs; // one row, sparse to dense
layout(binding = 2) uniform sampler2D bar;    // the real desktop's bar
layout(binding = 3) uniform sampler2D picture1;
layout(binding = 4) uniform sampler2D picture2;
layout(binding = 5) uniform sampler2D picture3;
layout(binding = 6) uniform sampler2D picture4;
layout(binding = 7) uniform sampler2D cleanPicture;
layout(binding = 8) uniform sampler2D islandPicture;
layout(binding = 9) uniform sampler2D live;    // where the desktop moves by itself
layout(binding = 10) uniform sampler2D rebuilt;  // unclean, put back together

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

bool inside(vec2 p, vec4 r) {
    return p.x >= r.x && p.y >= r.y && p.x < r.x + r.z && p.y < r.y + r.w;
}

vec4 desktop(vec2 p) {
    // See-through, except that the live bar may be a theme ahead.
    return inside(p, barRect) ? texture(bar, (p - barRect.xy) / barRect.zw) : vec4(0.0);
}

vec3 raw(float picture, vec2 uv) {
    if (picture < 1.5) return texture(picture1, uv).rgb;
    if (picture < 2.5) return texture(picture2, uv).rgb;
    if (picture < 3.5) return texture(picture3, uv).rgb;
    return texture(picture4, uv).rgb;
}

// The clean picture is from when the window behind still had focus, and many
// change shade without it. Where it is as plain as it is just beside the
// picker, shift it by the difference there.
vec3 behindPicker(float picture, vec2 p) {
    vec3 c = texture(cleanPicture, p / size).rgb;
    vec2 beside = vec2(unclean.x - 3.0, p.y) / size;
    vec3 was = texture(cleanPicture, beside).rgb;
    vec3 now = raw(picture, beside);
    return distance(c, was) < 0.06 && distance(was, now) < 0.3 ? c + now - was : c;
}

vec4 look(float picture, vec2 p) {
    vec2 uv = p / size;
    // A picture of a video would freeze it.
    // But the bar's window can be a frame behind, so not where the picker is
    // folding up: its old edge would show.
    bool behind = inside(p, unclean);
    if (picture < 0.5 || texture(live, uv).r > 0.5 && !(behind && folding > 0.5)) return desktop(p);
    if (behind)
        return picture == cleanOf ? vec4(behindPicker(picture, p), 1.0)
            : picture == rebuiltOf ? vec4(texture(rebuilt, (p - unclean.xy) / unclean.zw).rgb, 1.0)
            // Plain things, like a toolbar, just continue.
            : vec4(raw(picture, vec2(unclean.x - 3.0, p.y) / size), 1.0);
    return vec4(raw(picture, uv), 1.0);
}

// How much of the old look a character still shows at p.
float ink(vec2 p, float t) {
    float n = min(floor((1.0 - t) * ramp), ramp - 1.0);
    vec2 f = fract(p / cell);
    return texture(glyphs, vec2((n + f.x) / ramp, f.y)).a;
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
            // Characters in the colors of what is there, but lighter where that is
            // dark and darker where it is light. They show whether or not the
            // content changes with the theme, without looking pasted on.
            // From whichever side has a picture; the desktop itself can't be read.
            float known = shown > 0.5 ? shown : wave.y;
            vec3 color = known > 0.5 ? raw(known, center / size) : vec3(0.5);
            float shift = luma(color) < 0.5 ? 0.3 : -0.3;
            next = mix(next, vec4(clamp(color + shift, 0.0, 1.0), 1.0), ink(p, t));
        }
        c = next;
        shown = wave.y;
    }

    // The island stays live while browsing, so only its own old look is ever
    // on top of it, until the last wave has passed.
    if (inside(p, island)) {
        c = vec4(0.0);
        float t = (last * (1.0 + band + jitter) - d) / band;
        if (t < 1.0 && inside(p, islandWas)) {
            c = texture(islandPicture, (p - islandWas.xy) / islandWas.zw);
            if (t > 0.0) c *= ink(p, t);
        }
    }
    fragColor = c * qt_Opacity;
}
