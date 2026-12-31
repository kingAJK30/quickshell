#version 440
// Tints a tray icon for the current theme. Icons without color are redrawn from
// the text color down to the background, whichever way round they were made;
// colored ones only change when they'd be hard to see. A missing icon becomes the
// fallback. Qt loads the compiled trayicon.frag.qsb, so rebuild it after a change:
//   nix shell nixpkgs#qt6.qtshadertools -c qsb --qt6 -o trayicon.frag.qsb trayicon.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 fg;
    vec4 bg;
};
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D fallback;

float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

bool near(vec2 at, vec3 c) {
    vec4 s = texture(source, at);
    return s.a > 0.99 && distance(s.rgb, c) < 0.02;
}

// The checkerboard Quickshell gives for an icon it can't find (missingPixmap).
bool missing() {
    vec3 pink = vec3(217.0, 0.0, 216.0) / 255.0;
    return near(vec2(0.25, 0.25), vec3(0.0)) && near(vec2(0.75, 0.75), vec3(0.0))
        && near(vec2(0.75, 0.25), pink) && near(vec2(0.25, 0.75), pink);
}

void main() {
    if (missing()) {
        fragColor = texture(fallback, qt_TexCoord0) * qt_Opacity;
        return;
    }

    // What the icon as a whole looks like.
    vec3 sum = vec3(0.0);
    float color = 0.0;
    float weight = 0.0;
    for (int x = 0; x < 12; x++) {
        for (int y = 0; y < 12; y++) {
            vec4 s = texture(source, (vec2(x, y) + 0.5) / 12.0); // premultiplied
            sum += s.rgb;
            color += max(s.r, max(s.g, s.b)) - min(s.r, min(s.g, s.b));
            weight += s.a;
        }
    }
    vec3 average = sum / max(weight, 0.001);
    color /= max(weight, 0.001);

    vec4 s = texture(source, qt_TexCoord0);
    vec3 rgb = s.rgb / max(s.a, 0.001);
    if (color < 0.12) {
        float light = luma(rgb);
        rgb = mix(bg.rgb, fg.rgb, luma(average) > 0.5 ? light : 1.0 - light);
    } else {
        float contrast = abs(luma(average) - luma(bg.rgb));
        rgb = mix(rgb, fg.rgb, 0.6 * (1.0 - smoothstep(0.15, 0.35, contrast)));
    }
    fragColor = vec4(rgb * s.a, s.a) * qt_Opacity;
}
