#version 440
// Where to show the desktop live: combines the last few results of motion.frag,
// and fills the still parts of
// something moving: a block surrounded by motion on all four sides counts too.
// Compiled like reveal.frag.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float results;  // how many there are so far
    vec2 blocks;
};
layout(binding = 1) uniform sampler2D result1;
layout(binding = 2) uniform sampler2D result2;
layout(binding = 3) uniform sampler2D result3;
layout(binding = 4) uniform sampler2D result4;
layout(binding = 5) uniform sampler2D result5;
layout(binding = 6) uniform sampler2D result6;

vec3 combine(vec3 a, vec3 b) { return vec3(max(a.rg, b.rg), a.b > 0.05 && b.b > 0.05 ? b.b : 0.0); }

// Moving, in the theme's colors, the shade if plain.
vec3 at(vec2 uv) {
    vec3 r = vec3(0.0, 0.0, 1.0); // white until told otherwise
    if (results > 0.5) r = combine(r, texture(result1, uv).rgb);
    if (results > 1.5) r = combine(r, texture(result2, uv).rgb);
    if (results > 2.5) r = combine(r, texture(result3, uv).rgb);
    if (results > 3.5) r = combine(r, texture(result4, uv).rgb);
    if (results > 4.5) r = combine(r, texture(result5, uv).rgb);
    if (results > 5.5) r = combine(r, texture(result6, uv).rgb);
    return r;
}

float along(vec2 step) {
    for (int i = 1; i < 120; i++) {
        vec2 uv = qt_TexCoord0 + step * float(i) / blocks;
        if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) return 0.0;
        if (at(uv).r > 0.5) return 1.0;
    }
    return 0.0;
}

void main() {
    vec3 here = at(qt_TexCoord0);
    float live = here.r > 0.5 ? 1.0
        : along(vec2(1, 0)) * along(vec2(-1, 0)) * along(vec2(0, 1)) * along(vec2(0, -1));
    // Green and blue are for MotionAreas: what moves, and the shade of plain ones.
    fragColor = vec4(here.g > 0.5 ? vec2(0.0) : vec2(live, here.r), here.b, 1.0);
}
