// ASCII-art wallpaper for mpv/mpvpaper. ascii-shader.py fills in the @...@
// values and the glyph sheet at build time.
//
// Pass 1 averages each @CELL_W@x@CELL_H@ px cell of the scaled picture into
// one pixel of ASCII_CELLS. Pass 2 draws, in every cell, the glyph whose ink
// makes the cell about as bright as that average, over the background.
// Glyphs, blank to densest: [@RAMP@]

//!HOOK OUTPUT
//!BIND HOOKED
//!SAVE ASCII_CELLS
//!WIDTH HOOKED.w @CELL_W@ /
//!HEIGHT HOOKED.h @CELL_H@ /
//!DESC ascii: average each cell

#define CELL vec2(@CELL_W@.0, @CELL_H@.0)
#define TAPS 4

vec4 hook() {
    // Cells across and down, as mpv rounded this pass's size: one pixel of
    // this pass moves HOOKED_pos by 1/cells. (target_size is the screen's.)
    vec2 cells = 1.0 / abs(vec2(dFdx(HOOKED_pos.x), dFdy(HOOKED_pos.y)));
    vec2 origin = floor(HOOKED_pos * cells) * CELL;
    vec3 sum = vec3(0.0);
    for (int y = 0; y < TAPS; y++) {
        for (int x = 0; x < TAPS; x++) {
            vec2 px = origin + (vec2(x, y) + 0.5) * CELL / float(TAPS);
            sum += HOOKED_tex(px * HOOKED_pt).rgb;
        }
    }
    return vec4(sum / float(TAPS * TAPS), 1.0);
}

//!HOOK OUTPUT
//!BIND HOOKED
//!BIND ASCII_CELLS
//!BIND ASCII_GLYPHS
//!DESC ascii: draw glyphs

#define CELL vec2(@CELL_W@.0, @CELL_H@.0)
#define LEVELS @LEVELS@.0
#define ATLAS_W @ATLAS_W@.0
#define COLORED @COLORED@
#define FOREGROUND @FOREGROUND@
#define BACKGROUND @BACKGROUND@
#define LUMA vec3(0.2126, 0.7152, 0.0722)

vec4 hook() {
    vec2 px = HOOKED_pos * HOOKED_size;
    vec2 cell = floor(px / CELL);
    vec2 inCell = px - cell * CELL;
    vec3 colour = ASCII_CELLS_tex((cell + 0.5) * ASCII_CELLS_pt).rgb;

    float bgLuma = dot(BACKGROUND, LUMA);
#if COLORED
    // The cell's hue at full strength, darkened on a light background so the
    // ink still stands out from it
    vec3 fg = colour / max(max(colour.r, colour.g), max(colour.b, 0.001));
    if (bgLuma > 0.5)
        fg *= 0.4;
#else
    vec3 fg = FOREGROUND;
#endif

    // Share of the cell to ink so that ink over background averages to the
    // cell's brightness
    float fgLuma = dot(fg, LUMA);
    float span = fgLuma - bgLuma;
    float share = abs(span) < 0.001 ? 0.0
        : clamp((dot(colour, LUMA) - bgLuma) / span, 0.0, 1.0);

    float level = floor(share * (LEVELS - 1.0) + 0.5);
    vec2 glyphPos = vec2((level * CELL.x + inCell.x) / ATLAS_W, inCell.y / CELL.y);
    float glyphInk = texture(ASCII_GLYPHS, glyphPos).r;

    return vec4(mix(BACKGROUND, fg, glyphInk), 1.0);
}

//!TEXTURE ASCII_GLYPHS
//!SIZE @ATLAS_W@ @CELL_H@
//!FORMAT r8
//!FILTER NEAREST
//!BORDER CLAMP
@GLYPHS_HEX@
