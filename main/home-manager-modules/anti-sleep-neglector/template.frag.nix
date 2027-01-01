# CRT look for Hyprland. Colour temperature and dimming are sunsetr's job.
{
  glowStrength,
  glowRadius,
  scanlineFrequency,
  scanlineIntensity,
  curvatureStrength,
  brightness,
  contrast,
  ...
}: let
  frag = ''
    #version 300 es
    // Must match Hyprland's vertex shader version and be the first line, or it won't link
    precision highp float;
    in vec2 v_texcoord;
    out vec4 fragColor;

    uniform sampler2D tex;
    uniform float time;

    const float GLOW_STRENGTH = ${builtins.toString glowStrength};
    const float GLOW_RADIUS = ${builtins.toString glowRadius};

    const float SCANLINE_FREQUENCY =  ${builtins.toString scanlineFrequency};
    const float SCANLINE_INTENSITY = ${builtins.toString scanlineIntensity};

    const float CURVATURE_STRENGTH = ${builtins.toString curvatureStrength};

    const float BRIGHTNESS = ${builtins.toString brightness};
    const float CONTRAST = ${builtins.toString contrast};

    void main() {
        vec2 tc = vec2(v_texcoord.x, v_texcoord.y);

        // Distance from the center
        float dx = abs(0.5 - tc.x);
        float dy = abs(0.5 - tc.y);

        // Square it to smooth the edges
        dx *= dx;
        dy *= dy;

        tc.x -= 0.5;
        tc.x *= 1.0 + (dy * CURVATURE_STRENGTH);
        tc.x += 0.5;

        tc.y -= 0.5;
        tc.y *= 1.0 + (dx * CURVATURE_STRENGTH);
        tc.y += 0.5;

        // Add RGB offset for retro color separation effect
        vec2 r_tc = tc + vec2(0.001, 0.0);
        vec2 g_tc = tc;
        vec2 b_tc = tc - vec2(0.001, 0.0);

        vec4 color;
        color.r = texture(tex, r_tc).r;
        color.g = texture(tex, g_tc).g;
        color.b = texture(tex, b_tc).b;
        color.a = 1.0;

        // Add scanlines
        float scanline = sin(tc.y * SCANLINE_FREQUENCY) * SCANLINE_INTENSITY;
        color.rgb += scanline;

        // Add noise
        float noise = (fract(sin(dot(tc.xy + vec2(time), vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * 0.05;
        color.rgb += noise;

        color.rgb = clamp(color.rgb, 0.0, 1.0);
        // Add after noise/scanline additions

        // Apply vignette effect
        float vignette = smoothstep(0.6, 0.3, dx + dy);
        color.rgb *= vignette;

        // Vertical CRT lines
        float lines = sin((tc.y + time * 0.1) * 40.0) * 0.02;
        color.rgb *= 1.0 - lines;

        // Glow
        vec3 glow = vec3(0.0);
        float samples = 0.0;
        for (float x = -2.0; x <= 2.0; x += 1.0) {
            for (float y = -2.0; y <= 2.0; y += 1.0) {
                vec2 offset = vec2(x, y) * GLOW_RADIUS;
                glow += texture(tex, tc + offset).rgb;
                samples += 1.0;
            }
        }
        glow /= samples;

        // Fixed glow blending (operate on RGB components)
        vec3 blendedGlow = mix(color.rgb, max(color.rgb, glow * 1.5), GLOW_STRENGTH);
        color.rgb = mix(color.rgb, blendedGlow, 0.8);

        // Cutoff
        if (tc.y > 1.0 || tc.x < 0.0 || tc.x > 1.0 || tc.y < 0.0)
            color = vec4(0.0);

        // Apply brightness & contrast
        color.rgb = (color.rgb - 0.5) * CONTRAST + 0.5 + BRIGHTNESS;

        fragColor = color;
    }
  '';
in
  frag
