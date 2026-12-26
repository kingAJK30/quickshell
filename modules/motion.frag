#version 440
// Finds what moves by itself, such as a video: one pixel per block of screen.
// Red marks blocks that changed between two frames, green blocks
// in the theme's own colors; those have to go with the wave even if they move,
// like a busy terminal. Blue is the shade of plain ones, see MotionAreas. Compiled like
// reveal.frag.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 blocks;    // number of them
    vec4 bg;
    vec4 surface;
    vec4 ignore;    // the picker, in blocks: x, y, width, height
};
layout(binding = 1) uniform sampler2D now;
layout(binding = 2) uniform sampler2D before;

void main() {
    vec2 block = floor(qt_TexCoord0 * blocks);
    float changed = 0.0;
    float themed = 0.0;
    float plain = 0.0;
    vec3 middle = texture(now, (block + 0.5) / blocks).rgb;
    for (int x = 0; x < 5; x++) {
        for (int y = 0; y < 5; y++) {
            vec2 uv = (block + (vec2(x, y) + 0.5) / 5.0) / blocks;
            vec3 a = texture(now, uv).rgb;
            vec3 d = abs(a - texture(before, uv).rgb);
            if (distance(a, middle) < 0.03) plain += 1.0;
            // Captures have no noise, so any difference counts.
            if (max(d.r, max(d.g, d.b)) > 0.003) changed += 1.0;
            if (distance(a, bg.rgb) < 0.02 || distance(a, surface.rgb) < 0.02) themed += 1.0;
        }
    }
    vec2 q = block + 1.0 - ignore.xy;
    bool picker = q.x > 0.0 && q.y > 0.0 && q.x < ignore.z + 2.0 && q.y < ignore.w + 2.0;
    float moving = changed >= 1.0 && !picker ? 1.0 : 0.0;
    fragColor = vec4(moving, themed >= 7.0 ? 1.0 : 0.0, plain > 24.0 ? 0.1 + 0.9 * dot(middle, vec3(0.3, 0.5, 0.2)) : 0.0, 1.0);
}
