// Ported from gpui-pre-wgpu 0.3.10: src/cosmic_text_system.rs
// Original code Copyright 2022-2025 Zed Industries, Inc., licensed under Apache-2.0.
// Modified: translated from Rust to Haxe for Ceramic, on top of the ttf library
// instead of cosmic-text and swash. See NOTICE.md.
package glaze.platform;

import glaze.*;
import glaze.util.Utf8;
import haxe.io.Bytes;
import ttf.GlyphRasterizer;
import ttf.shape.Features;
import ttf.shape.Shaper;

/**
 * GPUI's `PlatformTextSystem` for Ceramic, in pure Haxe over the `ttf`
 * library (font parsing, OpenType shaping, glyph rasterization).
 *
 * It follows GPUI's font file based text system (`CosmicTextSystem` of
 * gpui-pre-wgpu, used on Linux and the web), and is validated against it
 * (`tests/unit/data/gpui-text-reference.json`):
 *
 * - fonts are only the ones added with `addFonts()` (no system fonts);
 *   `.SystemUIFont` maps to `systemFontFallback` (Inter by default), and a
 *   well known family that is not loaded maps to a loaded one of the same
 *   kind (`Menlo`, `Consolas`, `monospace`... to the first monospace face,
 *   `Helvetica`, `Segoe UI`, `sans-serif`... to the system font), the role
 *   fontconfig substitutions play on GPUI's Linux platform; a family that
 *   is neither loaded nor known still fails, like GPUI;
 * - one font id per face and descriptor (family, features, fallbacks),
 *   faces without an `m` glyph cannot be primary fonts, the face closest
 *   to the requested weight and style is picked;
 * - metrics, advances and typographic bounds use the same definitions as
 *   swash (typographic bounds and advance heights span ascent to descent,
 *   the bounding box is `advanceWidthMax` by ascent + descent);
 * - lines are split into words at whitespace and each word is shaped on
 *   its own (like cosmic-text), user fallbacks (`Font.fallbacks`) are
 *   applied per grapheme, then every other loaded face can supply missing
 *   characters, then the fonts of the operating system when
 *   `systemFallback` is set (see `SystemFontFallback`, the role of
 *   CoreText's cascade on macOS and of fontdb's system fonts on Linux);
 *   tabs advance to the next multiple of 4 spaces;
 * - glyphs are rasterized without hinting, with the horizontal subpixel
 *   offset `variant / 4 / scaleFactor` used by GPUI's swash rasterizer.
 *   GPUI's swash path hints glyphs (`.hint(true)`), but GPUI's primary
 *   platform (macOS, CoreText through font-kit) does not, so the port
 *   renders unhinted glyphs: `ttf.GlyphRasterizer` scales TrueType outlines
 *   in 26.6 fixed point like skrifa and scans them with a port of zeno (the
 *   rasterizer of swash), so its masks and raster bounds are bit exact with
 *   swash's unhinted rendering (the reference harness renders text that way,
 *   see `reference/src/unhinted_text.rs`).
 *
 * On the web, graphemes missing from every loaded face (or emoji without a
 * color glyph) are drawn by the browser, like gpui-pre-web's `WebTextSystem`:
 * see `canvasFontFallback` and `canvasText` (`CanvasFallbackText`).
 *
 * Emoji fonts (`isKnownEmojiFont`: Apple Color Emoji, Segoe UI Emoji, Noto
 * Color Emoji) give polychrome glyphs: straight alpha BGRA tiles from their
 * `sbix`, `CBDT` or `COLR` color glyphs (`ttf.color.ColorGlyphs`, which
 * renders them like swash's `ColorOutline(0)` then `ColorBitmap(BestFit)`
 * sources of GPUI's `render_glyph_image`). Emoji sequences (emoji
 * presentation, variation selector 16, skin tones, regional indicators,
 * keycaps) prefer the fonts with color glyphs, unless the primary font
 * maps the whole cluster (cosmic-text keeps it there: `❤️` after Inter text
 * is Inter's heart), and the system fallback loads the emoji font of the
 * platform for them. With the define
 * `glaze_bundled_emoji`, the glaze plugin ships Noto Color Emoji and adds it
 * to the default text system (`BundledEmojiFont`, `addBundledEmojiFace()`):
 * it is a face of the font database, so it comes first for emoji, before
 * the system emoji font and the browser canvas, which keep the graphemes it
 * lacks.
 *
 * Glyphs are dilated with `FontSmoothing.Dense` (`fontSmoothing`), and the
 * italic of a family without italic face can be synthesized
 * (`Font.synthesizeStyle`), see `GlyphEffects`.
 *
 * Variable fonts (`variableFonts`, an addition to GPUI's text system,
 * whose font database only has static faces): a face with a `wght` axis
 * gives every `FontWeight` through an instance (`ttf.Font.instanceForWeight`,
 * one font id per weight), italic through the italic file of the family or
 * its `ital` or `slnt` axis, and a face with an `opsz` axis is drawn and
 * measured with the instance of the font size (in points, quantized to
 * half a point), like CoreText does for the system font of macOS. The
 * tracking table of such a font (`trak`) is added to its advances
 * (`variableFontTracking`). Font ids, and so the keys of the glyph atlas
 * and of the layout caches, differ by weight; the font size is part of
 * those keys already. Static fonts are not concerned, and neither are the
 * faces of the system fallback (`SystemFontFallback`), which keep their
 * default instance: only the faces of the font database (added fonts and
 * families loaded by name) are sized and tracked.
 *
 * Not supported: subpixel (LCD) masks, complex scripts and
 * bidirectional text (see the `ttf` library).
 */
class CeramicTextSystem implements PlatformTextSystem {

    /** Font family used for `.SystemUIFont` */
    public var systemFontFallback(default, null):String;

    /** Faces of every added font file (the font database) */
    final faces:Array<ttf.Font> = [];

    /** Loaded fonts, indexed by `FontId` */
    final loadedFonts:Array<LoadedFont> = [];

    final loadedFontIdsByKey:Map<String, Int> = new Map();

    final fontIdsByFamilyCache:Map<String, Array<Int>> = new Map();

    final featuresCache:Map<String, Features> = new Map();

    final shaper:Shaper = {
        final shaper = new Shaper();
        // Advances and metrics in f32, like cosmic-text
        shaper.singlePrecision = true;
        // Emoji prefer the color fonts, except where the primary font
        // already shapes the whole cluster: cosmic-text keeps a cluster on
        // the first font that has no notdef glyph for it (variation
        // selector 16 is default ignorable), so GPUI draws `❤️` with Inter's
        // `❤` (golden scene kit-emoji-bundled)
        shaper.isEmojiPresentation = isEmojiPresentation;
        shaper.primaryKeepsCoveredEmoji = true;
        shaper;
    };

    final colorBitmap:ttf.color.ColorBitmap = new ttf.color.ColorBitmap();

    final rasterizer:GlyphRasterizer = new GlyphRasterizer();

    final bitmap:GlyphBitmap = new GlyphBitmap();

    /** Synthetic oblique and dilation (`FontSmoothing.Dense`) */
    final effects:GlyphEffects = new GlyphEffects();

    /** The synthetic oblique font id of a loaded font id */
    final syntheticObliqueIds:Map<Int, Int> = new Map();

    /**
     * Whether variable fonts give their weights, italic and optical sizes
     * through instances (true by default). When false a variable font is
     * its default instance only, like a static font. Set it before
     * resolving fonts.
     */
    public var variableFonts:Bool = true;

    /**
     * Whether the tracking table (`trak`) of a variable font is added to
     * the advance of its glyphs, like CoreText does for the system font of
     * macOS (at 13 px the system font is tightened by 12/2048 em per
     * glyph, at 17 px by 52/2048 em). True by default; static fonts are
     * never tracked. Set it before laying out text.
     *
     * Between two sizes of the table the value is interpolated, then
     * rounded to a whole font unit (half up), as HarfBuzz and Chromium do:
     * at 16.8 px the system font is tightened by 50/2048 em, not 49.6.
     */
    public var variableFontTracking:Bool = true;

    /** The font id of a weight and style of a variable loaded font id */
    final variationIds:Map<String, Int> = new Map();

    /**
     * How glyphs are rasterized (see `FontSmoothing`): `Dense` by default
     * (or the `glaze_font_smoothing` define). The glyphs already in the
     * atlas stay valid: the dilation is part of their key.
     */
    public var fontSmoothing:FontSmoothing = FontSmoothing.compileTimeDefault();

    final decoded:Utf8Text = new Utf8Text();

    /**
     * Fonts of the operating system tried, after every added face, for the
     * characters no added face covers (null: only the added fonts, like
     * GPUI's `new_without_system_fonts`). `App.defaultTextSystem()` sets it
     * on native targets unless `glaze_no_system_fonts` is defined.
     */
    public var systemFallback(default, set):Null<SystemFontFallback> = null;

    /**
     * Which graphemes missing from the loaded fonts the browser draws:
     * `EmojiAndCjk` (the default: emoji and approximate horizontal CJK, so
     * CJK text shows without a bundled CJK font), `Emoji` or `Disabled`.
     * Only used when `canvasText` is set; set it before laying out text.
     */
    public var canvasFontFallback(get, set):CanvasFontFallback;

    /**
     * The browser canvas used for the Canvas fallback (null: no fallback,
     * like a native GPUI platform). `App.defaultTextSystem()` sets a
     * `BrowserCanvasText` on the web, unless `glaze_no_canvas_fallback` is
     * defined.
     */
    public var canvasText(get, set):Null<CanvasText.CanvasTextBackend>;

    /** The Canvas fallback state (descriptors, canvas fonts and glyphs) */
    public final canvas:CanvasFallbackText;

    public function new(systemFontFallback:String = 'Inter') {
        this.systemFontFallback = systemFontFallback;
        canvas = new CanvasFallbackText(this, null, EmojiAndCjk);
    }

    inline function get_canvasFontFallback():CanvasFontFallback {
        return canvas.policy;
    }

    function set_canvasFontFallback(policy:CanvasFontFallback):CanvasFontFallback {
        return canvas.policy = policy;
    }

    inline function get_canvasText():Null<CanvasText.CanvasTextBackend> {
        return canvas.backend;
    }

    function set_canvasText(backend:Null<CanvasText.CanvasTextBackend>):Null<CanvasText.CanvasTextBackend> {
        canvas.clearMeasurements();
        return canvas.backend = backend;
    }

    /**
     * Sets the scale at which the Canvas fallback measures line layouts (the
     * device pixel ratio of the windows, see `CanvasFallbackText.layoutScale`).
     * Returns true when line layouts made before are stale (a canvas is set
     * and the scale changed); `TextSystem.setLayoutScaleFactor` then
     * invalidates them.
     */
    public function setCanvasLayoutScale(scale:Float):Bool {
        return canvas.setLayoutScale(scale) && canvas.backend != null;
    }

    /** The scale the Canvas fallback measures line layouts at (see `setCanvasLayoutScale`). */
    public inline function canvasLayoutScale():Float {
        return canvas.layoutScale;
    }

    /**
     * The font families installed on the system, loaded by name when no
     * added font has the family asked for (null: only the added fonts,
     * like GPUI's `new_without_system_fonts`). `App.defaultTextSystem()`
     * sets it on native desktop targets unless `glaze_no_system_fonts` is
     * defined (macOS and Windows, see `SystemFontFamilies`).
     */
    public var systemFamilies:Null<SystemFontFamilies> = null;

    /**
     * Adds the faces of the installed family `name` (see `systemFamilies`)
     * and returns its family name as the faces give it, or null when it is
     * not installed.
     */
    function loadSystemFamily(name:String):Null<String> {
        final families = systemFamilies;
        if (families == null || name.length == 0)
            return null;
        final lower = name.toLowerCase();
        // the names of the system fonts (`system-ui`, `ui-monospace`...):
        // their installed family, whose own name is hidden
        final alias = families.aliasFamily(lower);
        if (alias != null) {
            final aliasKey = '\x00alias:' + lower;
            if (systemFamilyNames.exists(aliasKey))
                return systemFamilyNames.get(aliasKey);
            final result = loadInstalledFamily(alias);
            systemFamilyNames.set(aliasKey, result);
            return result;
        }
        if (name.charAt(0) == '.')
            return null;
        if (systemFamilyNames.exists(lower))
            return systemFamilyNames.get(lower);
        if (lower == 'monospace') {
            // the generic family: the platform's monospace font, like a
            // browser's default fixed font (Menlo on macOS)
            var result:Null<String> = null;
            for (family in SystemFontFamilies.genericMonospaceFamilies()) {
                result = loadSystemFamily(family);
                if (result != null)
                    break;
            }
            systemFamilyNames.set(lower, result);
            return result;
        }
        final result = loadInstalledFamily(name);
        systemFamilyNames.set(lower, result);
        return result;
    }

    /** Family names (lowercase) read from the system to the family name of their faces */
    final installedFamilyNames:Map<String, Null<String>> = new Map();

    /**
     * Adds the faces of the installed family `name` and returns the family
     * name its faces give, or null when it is not installed.
     */
    function loadInstalledFamily(name:String):Null<String> {
        final families = systemFamilies;
        if (families == null)
            return null;
        final lower = name.toLowerCase();
        if (installedFamilyNames.exists(lower))
            return installedFamilyNames.get(lower);
        final added = families.loadFamily(name);
        for (face in added)
            addFace(face);
        final result = added.length > 0 ? added[0].familyName : null;
        installedFamilyNames.set(lower, result);
        return result;
    }

    /**
     * Whether the family `name` is added or installed (loading it from the
     * system when it is installed), without the substitutes of well known
     * names: what a CSS font family list tries in turn.
     */
    public function isFamilyAvailable(name:String):Bool {
        final resolvedName = Font.fontNameWithFallbacks(name, systemFontFallback);
        return hasFamily(resolvedName) || loadSystemFamily(resolvedName) != null;
    }

    /** Lowercased family names asked for to the family name of their loaded faces (null: not installed) */
    final systemFamilyNames:Map<String, Null<String>> = new Map();

    function set_systemFallback(fallback:Null<SystemFontFallback>):Null<SystemFontFallback> {
        systemFallback = fallback;
        coverageChecked.clear();
        fallbackGeneration++;
        return fallback;
    }

/// Fonts

    public function addFonts(fonts:Array<Bytes>):Void {
        fontIdsByFamilyCache.clear();
        coverageChecked.clear();
        fallbackGeneration++;
        canvas.clearMeasurements();
        for (bytes in fonts) {
            final count = ttf.Font.faceCount(bytes);
            if (count == 0)
                throw 'unsupported font data';
            for (i in 0...count) {
                faces.push(ttf.Font.fromBytes(bytes, i));
            }
        }
    }

    /**
     * Adds an already parsed face to the font database, like `addFonts()`
     * (for faces read piece by piece with `ttf.Font.fromSource()`, such as
     * the bundled emoji font, see `BundledEmojiFont`).
     */
    public function addFace(face:ttf.Font):Void {
        fontIdsByFamilyCache.clear();
        coverageChecked.clear();
        fallbackGeneration++;
        canvas.clearMeasurements();
        faces.push(face);
    }

    /**
     * The bundled emoji font once added (`BundledEmojiFont.addTo()`), null
     * otherwise.
     */
    public var bundledEmojiFace(default, null):Null<ttf.Font> = null;

    /**
     * Adds the bundled emoji font (`BundledEmojiFont`): a face of the font
     * database like the added fonts, so it comes before the fonts of the
     * operating system and the browser canvas for emoji.
     */
    public function addBundledEmojiFace(face:ttf.Font):Void {
        addFace(face);
        bundledEmojiFace = face;
    }

    /**
     * The face of the given family closest to the given weight and style,
     * or null (used to render SVG text, see `SvgFontProvider`). Generic CSS
     * families map to the system font (`monospace` to the first monospace face).
     */
    public function faceForFamily(family:String, bold:Bool, italic:Bool):Null<ttf.Font> {
        var name = Font.fontNameWithFallbacks(family, systemFontFallback);
        switch name {
            case '' | 'sans-serif' | 'serif' | 'cursive' | 'fantasy' | 'system-ui':
                name = systemFontFallback;
            case 'monospace':
                for (face in faces)
                    if (face.isMonospace)
                        return face;
                name = systemFontFallback;
            case _:
        }
        var best:Null<ttf.Font> = null;
        var bestScore = 0x7FFFFFFF;
        final weight = bold ? 700 : 400;
        for (face in faces) {
            if (face.familyName != name)
                continue;
            final score = Std.int(Math.abs(face.weight - weight)) + (face.italic != italic ? 1000 : 0);
            if (score < bestScore) {
                best = face;
                bestScore = score;
            }
        }
        return best;
    }

    public function allFontNames():Array<String> {
        final result:Array<String> = [];
        for (face in faces) {
            if (result.indexOf(face.familyName) == -1)
                result.push(face.familyName);
        }
        result.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
        return result;
    }

    static function fontKey(family:String, features:FontFeatures, fallbacks:Null<FontFallbacks>):String {
        return family + '\x00' + features.key() + '\x00' + (fallbacks != null ? fallbacks.key() : '-');
    }

    public function fontId(font:Font):FontId {
        final key = fontKey(font.family, font.features, font.fallbacks);
        var candidates = fontIdsByFamilyCache.get(key);
        if (candidates == null) {
            candidates = loadFamily(font.family, font.features, font.fallbacks);
            fontIdsByFamilyCache.set(key, candidates);
        }

        final ix = findBestMatch(font, candidates);
        var fontId = candidates[ix];
        if (CanvasFallbackText.isCanvasFontId(fontId))
            throw 'native font ID space exhausted';
        if (variableFonts && loadedFonts[fontId].face.isVariable)
            fontId = variationId(fontId, font);
        final face = loadedFonts[fontId].face;
        if (font.synthesizeStyle && !face.italic && (font.style == Italic || font.style == Oblique) && !loadedFonts[fontId].isKnownEmojiFont) {
            // the family has no italic face: the upright one, slanted
            fontId = syntheticObliqueId(fontId);
            if (font.wholeRunShaping)
                fontId = wholeRunId(fontId);
            if (font.preferColorEmoji)
                fontId = colorEmojiId(fontId);
            canvas.recordDescriptor(fontId, font, face.weight, Italic);
            return fontId;
        }
        if (font.wholeRunShaping)
            fontId = wholeRunId(fontId);
        if (font.preferColorEmoji)
            fontId = colorEmojiId(fontId);
        canvas.recordDescriptor(fontId, font, face.weight, face.italic ? Italic : Normal);
        return fontId;
    }

    /**
     * The font id of a variable loaded font at the weight and style of
     * `font`: the instance of its weight (`ttf.Font.coordsForWeight`: the
     * named instances of the font when it names its weights, else the
     * `wght` axis, clamped), slanted with the `ital` or `slnt` axis when an
     * italic is asked for and the face is upright. The loaded font itself
     * when that is its default instance.
     */
    function variationId(fontId:Int, font:Font):Int {
        final base = loadedFonts[fontId];
        final face = base.face;
        final weight:Float = font.weight;
        final italic = (font.style == Italic || font.style == Oblique) && !face.italic;
        final key = fontId + ':' + weight + (italic ? ':i' : ':n');
        final existing = variationIds.get(key);
        if (existing != null) {
            loadedFonts[existing].userFallbackChain = base.userFallbackChain;
            return existing;
        }
        final coords = face.coordsForWeight(weight);
        if (italic) {
            final ital = face.axisIndex('ital');
            final slnt = face.axisIndex('slnt');
            if (ital >= 0)
                coords[ital] = face.axes[ital].maxValue;
            else if (slnt >= 0 && face.axes[slnt].minValue < 0)
                coords[slnt] = face.axes[slnt].minValue;
        }
        final instance = face.instanceAt(coords);
        var id = fontId;
        if (instance != face) {
            id = loadedFonts.length;
            loadedFonts.push(new LoadedFont(instance, base.features, base.isKnownEmojiFont, base.userFallbackChain));
        }
        variationIds.set(key, id);
        return id;
    }

    /**
     * The face of a loaded font at a font size: the instance of its optical
     * size axis (`opsz`, the size in points clamped to the axis and
     * quantized to half a point), or its face when it has no such axis.
     */
    inline function sizedFace(loaded:LoadedFont, fontSize:Float):ttf.Font {
        return loaded.opszAxis < 0 || !variableFonts ? loaded.face : loaded.sizedFace(fontSize);
    }

    /** The whole run shaping font id of a loaded font id */
    final wholeRunIds:Map<Int, Int> = new Map();

    /**
     * The font id of a loaded font shaped by whole runs (`Font.wholeRunShaping`):
     * same face, features, fallbacks and oblique.
     */
    function wholeRunId(fontId:Int):Int {
        final existing = wholeRunIds.get(fontId);
        if (existing != null)
            return existing;
        final base = loadedFonts[fontId];
        final loaded = new LoadedFont(base.face, base.features, base.isKnownEmojiFont, base.userFallbackChain);
        loaded.obliqueSkew = base.obliqueSkew;
        loaded.opszAxis = base.opszAxis;
        loaded.wholeRuns = true;
        final id = loadedFonts.length;
        loadedFonts.push(loaded);
        wholeRunIds.set(fontId, id);
        return id;
    }

    /** The color emoji font id of a loaded font id */
    final colorEmojiIds:Map<Int, Int> = new Map();

    /**
     * The font id of a loaded font that prefers color emoji
     * (`Font.preferColorEmoji`): same face, features, fallbacks, oblique and
     * whole run shaping.
     */
    function colorEmojiId(fontId:Int):Int {
        final existing = colorEmojiIds.get(fontId);
        if (existing != null)
            return existing;
        final base = loadedFonts[fontId];
        final loaded = new LoadedFont(base.face, base.features, base.isKnownEmojiFont, base.userFallbackChain);
        loaded.obliqueSkew = base.obliqueSkew;
        loaded.wholeRuns = base.wholeRuns;
        loaded.opszAxis = base.opszAxis;
        loaded.preferColorEmoji = true;
        final id = loadedFonts.length;
        loadedFonts.push(loaded);
        colorEmojiIds.set(fontId, id);
        return id;
    }

    /** Whether a font id is shaped by whole runs (`Font.wholeRunShaping`) */
    @:allow(glaze.platform)
    function isWholeRunFont(fontId:Int):Bool {
        return fontId >= 0 && fontId < loadedFonts.length && loadedFonts[fontId].wholeRuns;
    }

    /** Whether a font id prefers color emoji (`Font.preferColorEmoji`) */
    @:allow(glaze.platform)
    function prefersColorEmoji(fontId:Int):Bool {
        return fontId >= 0 && fontId < loadedFonts.length && loadedFonts[fontId].preferColorEmoji;
    }

    /**
     * Whether a character is an emoji that `Font.preferColorEmoji` draws in
     * color: Unicode's `Extended_Pictographic`, unless `next` (the code point
     * after it) is variation selector 15 (U+FE0E, text presentation).
     */
    public static function isColorEmoji(c:Int, next:Int):Bool {
        if (c < 0xA9 || next == 0xFE0E)
            return false;
        return unicode_segmentation.Tables.emojiCategory(c) == unicode_segmentation.EmojiCat.EC_Extended_Pictographic;
    }

    /** The color font of each emoji code point (`colorEmojiFontId`), -1 for none */
    final colorEmojiFonts:Map<Int, Int> = new Map();

    var colorEmojiFontsGeneration:Int = -1;

    /**
     * The font id of the first face with color glyphs that maps `c` (the
     * added faces, then the system fallback faces), or -1.
     */
    function colorEmojiFontId(c:Int):Int {
        if (colorEmojiFontsGeneration != fallbackGeneration) {
            colorEmojiFonts.clear();
            colorEmojiFontsGeneration = fallbackGeneration;
        }
        final cached = colorEmojiFonts.get(c);
        if (cached != null)
            return cached;
        var result = -1;
        for (f in faces) {
            if (f.hasColorGlyphs && f.glyphForChar(c) != 0) {
                result = fontIdForFace(f);
                break;
            }
        }
        final system = systemFallback;
        if (result == -1 && system != null) {
            for (f in system.faces) {
                if (f.hasColorGlyphs && f.glyphForChar(c) != 0) {
                    result = fontIdForFace(f);
                    break;
                }
            }
        }
        colorEmojiFonts.set(c, result);
        return result;
    }

    /**
     * The font id of the synthetic oblique of a loaded font (same face,
     * features and fallbacks, glyphs slanted when rasterized like a
     * browser's synthetic italic: Skia's `setSkewX(-1/4)`).
     */
    function syntheticObliqueId(fontId:Int):Int {
        final existing = syntheticObliqueIds.get(fontId);
        if (existing != null)
            return existing;
        final base = loadedFonts[fontId];
        final loaded = new LoadedFont(base.face, base.features, base.isKnownEmojiFont, base.userFallbackChain);
        loaded.obliqueSkew = 0.25;
        loaded.opszAxis = base.opszAxis;
        final id = loadedFonts.length;
        loadedFonts.push(loaded);
        syntheticObliqueIds.set(fontId, id);
        return id;
    }

    function loadFamily(name:String, features:FontFeatures, fallbacks:Null<FontFallbacks>):Array<Int> {
        final loadedFontKey = fontKey(name, features, fallbacks);

        // Recurse with `fallbacks = null` so a fallback family cannot pull in
        // another chain. Missing fallback families are dropped so a typo in
        // settings still lets the primary family load.
        final userFallbackChain:Array<Int> = [];
        if (fallbacks != null && fallbacks.fallbackList().length > 0) {
            for (fallbackName in fallbacks.fallbackList()) {
                final fbKey = fontKey(fallbackName, features, null);
                var fbIds = fontIdsByFamilyCache.get(fbKey);
                if (fbIds == null) {
                    fbIds = loadFamily(fallbackName, features, null);
                    fontIdsByFamilyCache.set(fbKey, fbIds);
                }
                if (fbIds.length == 0)
                    continue;
                userFallbackChain.push(fbIds[0]);
            }
        }

        var resolvedName = Font.fontNameWithFallbacks(name, systemFontFallback);
        if (!hasFamily(resolvedName)) {
            // an installed family of the system, else a substitute
            final systemName = loadSystemFamily(resolvedName);
            if (systemName != null)
                resolvedName = systemName;
            else
                resolvedName = substituteFamily(resolvedName);
        }

        final ttfFeatures = featuresFor(features);

        final loadedFontIds:Array<Int> = [];
        for (faceIndex in 0...faces.length) {
            final face = faces[faceIndex];
            if (face.familyName != resolvedName)
                continue;

            final key = faceIndex + '\x00' + loadedFontKey;
            final existing = loadedFontIdsByKey.get(key);
            if (existing != null) {
                loadedFonts[existing].userFallbackChain = userFallbackChain;
                loadedFontIds.push(existing);
                continue;
            }

            // This only decides whether a face can be a primary font. The
            // editor measures layout with the width of 'm' and would panic
            // without it.
            if (face.glyphForChar('m'.code) == 0)
                continue;

            final fontId = loadedFonts.length;
            loadedFontIds.push(fontId);
            loadedFonts.push(new LoadedFont(face, ttfFeatures, isKnownEmojiFont(face.postScriptName), userFallbackChain));
            loadedFontIdsByKey.set(key, fontId);
        }

        return loadedFontIds;
    }

    /**
     * Well known monospace and sans serif families (the defaults of gpui-kit
     * themes, GPUI's fallback stack, the generic CSS families, common system
     * fonts) that stand in for the loaded fonts of the same kind when they
     * are not loaded themselves.
     */
    static final MONOSPACE_FAMILIES = [
        'monospace', 'Menlo', 'Monaco', 'Consolas', 'Courier', 'Courier New', 'SF Mono',
        'Lilex', 'IBM Plex Mono', 'JetBrains Mono', 'Fira Code', 'Fira Mono', 'Source Code Pro',
        'Ubuntu Mono', 'DejaVu Sans Mono', 'Noto Sans Mono', 'Liberation Mono', 'Cascadia Code',
        'Cascadia Mono', 'Roboto Mono', 'Hack', 'Inconsolata',
    ];

    static final SANS_FAMILIES = [
        'sans-serif', 'system-ui', 'serif', 'Helvetica', 'Helvetica Neue', 'Arial', 'Segoe UI',
        'Ubuntu', 'Adwaita Sans', 'Cantarell', 'Noto Sans', 'DejaVu Sans', 'IBM Plex Sans',
        'Inter', 'Roboto', 'Liberation Sans', 'SF Pro', 'SF Pro Text', 'SF Pro Display',
        '.AppleSystemUIFont', 'Open Sans', 'Lato', 'Verdana', 'Tahoma',
    ];

    function hasFamily(name:String):Bool {
        for (face in faces) {
            if (face.familyName == name)
                return true;
        }
        return false;
    }

    /** The loaded family standing in for a well known one that is not loaded, or the name itself. */
    function substituteFamily(name:String):String {
        if (MONOSPACE_FAMILIES.indexOf(name) != -1) {
            for (face in faces) {
                if (face.isMonospace)
                    return face.familyName;
            }
            return systemFontFallback;
        }
        if (SANS_FAMILIES.indexOf(name) != -1) {
            return systemFontFallback;
        }
        return name;
    }

    /** ttf shaper features for GPUI font features (applied over the defaults) */
    function featuresFor(features:FontFeatures):Features {
        final key = features.key();
        var result = featuresCache.get(key);
        if (result == null) {
            result = Features.DEFAULT;
            for (i in 0...features.length()) {
                final tag = features.tags[i];
                if (tag.length != 4)
                    throw 'Incorrect feature flag format';
                result = result.with(tag, features.values[i] != 0);
            }
            featuresCache.set(key, result);
        }
        return result;
    }

    /**
     * Emoji fonts, whose glyphs are polychrome: Noto Color Emoji (GPUI's
     * `check_is_known_emoji_font`), Apple Color Emoji (GPUI's macOS
     * `is_emoji`) and Segoe UI Emoji (the emoji font of the Windows system
     * fallback).
     */
    static function isKnownEmojiFont(postScriptName:String):Bool {
        return switch postScriptName {
            case 'NotoColorEmoji' | 'AppleColorEmoji' | '.AppleColorEmojiUI' | 'SegoeUIEmoji': true;
            case _: false;
        }
    }

    /**
     * Characters displayed as emoji by default (Unicode `Emoji_Presentation`,
     * from unicode-properties' emoji status, like the web fallback).
     */
    static function isEmojiPresentation(c:Int):Bool {
        if (c < 0x231A)
            return false;
        final status = CanvasFallbackTables.emojiStatus(c);
        // EmojiPresentation, EmojiPresentationAndModifierBase,
        // EmojiPresentationAndEmojiComponent, EmojiPresentationAndModifierAndEmojiComponent
        return status == 2 || status == 4 || status == 6 || status == 7;
    }

    function findBestMatch(font:Font, candidates:Array<Int>):Int {
        if (candidates.length == 0) {
            throw 'requested font family contains no font matching the other parameters';
        }
        if (candidates.length == 1) {
            return 0;
        }

        final targetWeight:Float = font.weight;
        final targetItalic = font.style == Italic || font.style == Oblique;

        var bestIndex = 0;
        var bestScore = 0x7FFFFFFF;

        for (index in 0...candidates.length) {
            final face = loadedFonts[candidates[index]].face;
            final stylePenalty = face.italic == targetItalic ? 0 : 1000;
            final weightDiff = Std.int(Math.abs(face.weight - Std.int(targetWeight)));
            final score = stylePenalty + weightDiff;

            if (score < bestScore) {
                bestScore = score;
                bestIndex = index;
            }
        }

        return bestIndex;
    }

    /**
     * Font id of a face used as a fallback by the shaper (Rust
     * `font_id_for_cosmic_id`): the first loaded font of that face, or a new
     * one without features.
     */
    function fontIdForFace(face:ttf.Font):Int {
        for (i in 0...loadedFonts.length) {
            if (loadedFonts[i].face == face)
                return i;
        }
        final fontId = loadedFonts.length;
        final loaded = new LoadedFont(face, Features.DEFAULT, isKnownEmojiFont(face.postScriptName), []);
        // a face of the system fallback keeps its default optical size
        if (loaded.opszAxis >= 0 && faces.indexOf(face.baseFont) == -1)
            loaded.opszAxis = -1;
        loadedFonts.push(loaded);
        return fontId;
    }

    /** The `ttf.Font` of a font id */
    public inline function ttfFont(fontId:FontId):ttf.Font {
        return loadedFonts[fontId].face;
    }

/// Metrics

    public function fontMetrics(fontId:FontId):FontMetrics {
        final face = loadedFonts[canvas.nativeFontId(fontId)].face;
        final m = face.metrics;
        final ascent = m.ascent;
        final descent = -m.descent;
        return new FontMetrics(
            m.unitsPerEm,
            ascent,
            -descent,
            m.lineGap,
            m.underlinePosition,
            m.underlineThickness,
            m.capHeight,
            m.xHeight,
            new Bounds(new Point(0.0, 0.0), new Size(advanceWidthMax(face), ascent + descent))
        );
    }

    /** `hhea.advanceWidthMax` (swash `Metrics::max_width`) */
    static function advanceWidthMax(face:ttf.Font):Float {
        final hhea = face.table('hhea');
        if (hhea < 0)
            return 0;
        final data = face.data;
        return (data.get(hhea + 10) << 8) | data.get(hhea + 11);
    }

    /** Ascent + descent in font units (swash advance height without `vmtx`) */
    static inline function advanceHeight(face:ttf.Font):Float {
        return face.metrics.ascent - face.metrics.descent;
    }

    public function typographicBounds(fontId:FontId, glyphId:GlyphId):Bounds {
        final canvasFont = canvas.canvasFont(fontId);
        if (canvasFont != null)
            return canvas.typographicBounds(canvasFont, fontId, glyphId);
        final face = loadedFonts[fontId].face;
        return new Bounds(new Point(0.0, 0.0), new Size(face.advance(glyphId), advanceHeight(face)));
    }

    public function advance(fontId:FontId, glyphId:GlyphId):Size {
        final canvasFont = canvas.canvasFont(fontId);
        if (canvasFont != null)
            return canvas.advance(canvasFont, fontId, glyphId);
        final face = loadedFonts[fontId].face;
        return new Size(face.advance(glyphId), advanceHeight(face));
    }

    public function glyphForChar(fontId:FontId, ch:Int):Null<GlyphId> {
        if (canvas.canvasFont(fontId) != null)
            return canvas.glyphForChar(fontId, ch);
        final glyphId = loadedFonts[fontId].face.glyphForChar(ch);
        return glyphId == 0 ? null : glyphId;
    }

/// Rasterization

    public function glyphRasterBounds(params:RenderGlyphParams):Bounds {
        if (canvas.canvasFont(params.fontId) != null)
            return canvas.glyphRasterBounds(params);
        final face = sizedFace(loadedFonts[params.fontId], params.fontSize);
        if (params.isEmoji) {
            final color = face.color();
            if (color != null && color.bounds(params.glyphId, params.fontSize * params.scaleFactor, subpixelOffsetX(params), subpixelOffsetY(params), colorBitmap))
                return new Bounds(new Point(colorBitmap.left, -colorBitmap.top), new Size(colorBitmap.width, colorBitmap.height));
        }
        final b = setupEffects(params)
            ? effects.rasterBounds(face, params.glyphId, params.fontSize * params.scaleFactor, subpixelOffsetX(params), subpixelOffsetY(params), bitmap)
            : rasterizer.rasterBounds(face, params.glyphId, params.fontSize * params.scaleFactor, subpixelOffsetX(params), subpixelOffsetY(params), bitmap);
        if (b.width <= 0 || b.height <= 0)
            return new Bounds(new Point(0, 0), new Size(0, 0));
        return new Bounds(new Point(b.left, -b.top), new Size(b.width, b.height));
    }

    static inline function subpixelOffsetX(params:RenderGlyphParams):Float {
        return params.subpixelVariantX / TextSystem.SUBPIXEL_VARIANTS_X / params.scaleFactor;
    }

    static inline function subpixelOffsetY(params:RenderGlyphParams):Float {
        return params.subpixelVariantY / TextSystem.SUBPIXEL_VARIANTS_Y / params.scaleFactor;
    }

    public function rasterizeGlyph(params:RenderGlyphParams, rasterBounds:Bounds):Bytes {
        final canvasFont = canvas.canvasFont(params.fontId);
        if (canvasFont != null)
            return canvas.rasterizeGlyph(canvasFont, params, rasterBounds);
        if (rasterBounds.size.width == 0 || rasterBounds.size.height == 0)
            throw 'glyph bounds are empty';
        if (params.subpixelRendering)
            throw 'subpixel rendering is not supported';
        final face = sizedFace(loadedFonts[params.fontId], params.fontSize);
        if (params.isEmoji)
            return rasterizeColorGlyph(face, params, rasterBounds);
        final b = setupEffects(params)
            ? effects.rasterize(face, params.glyphId, params.fontSize * params.scaleFactor, subpixelOffsetX(params), subpixelOffsetY(params), bitmap)
            : rasterizer.rasterize(face, params.glyphId, params.fontSize * params.scaleFactor, subpixelOffsetX(params), subpixelOffsetY(params), bitmap);
        final width = Std.int(rasterBounds.size.width);
        final height = Std.int(rasterBounds.size.height);
        final result = Bytes.alloc(width * height);
        result.fill(0, result.length, 0);
        if (b.data != null) {
            final w = Std.int(Math.min(width, b.width));
            for (row in 0...Std.int(Math.min(height, b.height))) {
                result.blit(row * width, b.data, row * b.width, w);
            }
        }
        return result;
    }

    /**
     * A polychrome glyph (Rust `rasterize_glyph` with `Content::Color`):
     * the color glyph converted from RGBA to BGRA, straight alpha. A glyph of
     * an emoji font without color data falls back on its outline (swash's
     * last `Source::Outline`), drawn black with the coverage as alpha.
     */
    function rasterizeColorGlyph(face:ttf.Font, params:RenderGlyphParams, rasterBounds:Bounds):Bytes {
        final width = Std.int(rasterBounds.size.width);
        final height = Std.int(rasterBounds.size.height);
        final result = Bytes.alloc(width * height * 4);
        result.fill(0, result.length, 0);
        final color = face.color();
        final size = params.fontSize * params.scaleFactor;
        if (color != null && color.rasterize(params.glyphId, size, subpixelOffsetX(params), subpixelOffsetY(params), colorBitmap)) {
            final c = colorBitmap;
            c.swapRedBlue();
            final w = Std.int(Math.min(width, c.width));
            for (row in 0...Std.int(Math.min(height, c.height)))
                result.blit(row * width * 4, c.data, row * c.width * 4, w * 4);
            c.data = null;
            return result;
        }
        final b = rasterizer.rasterize(face, params.glyphId, size, subpixelOffsetX(params), subpixelOffsetY(params), bitmap);
        if (b.data != null) {
            for (row in 0...Std.int(Math.min(height, b.height))) {
                for (x in 0...Std.int(Math.min(width, b.width)))
                    result.set((row * width + x) * 4 + 3, b.data.get(row * b.width + x));
            }
        }
        return result;
    }

    public function recommendedRenderingMode(fontId:FontId, fontSize:Pixels):TextRenderingMode {
        return Grayscale;
    }

    /**
     * The dilation code of a glyph painted in `color`: 0 with
     * `FontSmoothing.Thin`, 1 + the luminance level of the color with
     * `Dense` (see `FontSmoothing.dilationCodeForColor`).
     */
    public function glyphDilationForColor(color:Hsla):Int {
        if (fontSmoothing == Thin)
            return 0;
        // the color of consecutive glyphs is usually the same: no conversion
        if (color.h != lastDilationH || color.s != lastDilationS || color.l != lastDilationL || fontSmoothing != lastDilationSmoothing) {
            lastDilationH = color.h;
            lastDilationS = color.s;
            lastDilationL = color.l;
            lastDilationSmoothing = fontSmoothing;
            lastDilationCode = fontSmoothing.dilationCodeForColor(color);
        }
        return lastDilationCode;
    }

    var lastDilationH:Float = -1;
    var lastDilationS:Float = -1;
    var lastDilationL:Float = -1;
    var lastDilationSmoothing:FontSmoothing = Thin;
    var lastDilationCode:Int = 0;

    /**
     * Sets the outline effects of a glyph (synthetic oblique of its font,
     * dilation of its params); true when there is one.
     */
    function setupEffects(params:RenderGlyphParams):Bool {
        final ppem = params.fontSize * params.scaleFactor;
        effects.skewX = loadedFonts[params.fontId].obliqueSkew;
        effects.dilation = params.dilation > 0 ? FontSmoothing.denseDilation(ppem, params.dilation - 1) : 0;
        return effects.active();
    }

/// Layout

    public function layoutLine(text:String, fontSize:Pixels, runs:Array<FontRun>):LineLayout {
        if (canvas.backend == null)
            return nativeLayoutLine(text, fontSize, runs);
        // Rust `WebTextSystem::layout_line`: shape with the native fonts, then
        // replace eligible graphemes with canvas glyphs
        var nativeRuns = runs;
        for (run in runs) {
            if (CanvasFallbackText.isCanvasFontId(run.fontId)) {
                nativeRuns = [for (r in runs) new FontRun(r.len, canvas.nativeFontId(r.fontId))];
                break;
            }
        }
        final layout = nativeLayoutLine(text, fontSize, nativeRuns);
        canvas.applyFallback(text, nativeRuns, layout);
        return layout;
    }

    function nativeLayoutLine(text:String, fontSize:Pixels, runs:Array<FontRun>):LineLayout {
        if (containsParagraphSeparator(text)) {
            return layoutLineWithSeparators(text, fontSize, runs);
        }
        else {
            return layoutLineNoSeparators(text, fontSize, runs);
        }
    }

    static inline function isParagraphSeparator(c:Int):Bool {
        // Unicode bidi class B
        return c == 0x0A || c == 0x0D || (c >= 0x1C && c <= 0x1E) || c == 0x85 || c == 0x2029;
    }

    static function containsParagraphSeparator(text:String):Bool {
        for (i in 0...text.length) {
            if (isParagraphSeparator(StringTools.fastCodeAt(text, i)))
                return true;
        }
        return false;
    }

    function layoutLineWithSeparators(text:String, fontSize:Pixels, runs:Array<FontRun>):LineLayout {
        final layout = new LineLayout(fontSize, 0, 0, 0, [], Utf8.byteLength(text));
        final d = new Utf8Text(text);
        var paragraphStart = 0;
        for (k in 0...d.count) {
            final c = d.codePoints[k];
            if (!isParagraphSeparator(c))
                continue;
            final separatorStart = d.byteOffsets[k];
            final separatorEnd = separatorStart + Utf8.codePointLength(c);
            shapeSegment(text, paragraphStart, separatorStart, fontSize, runs, layout);
            shapeSegment(text, separatorStart, separatorEnd, fontSize, runs, layout);
            paragraphStart = separatorEnd;
        }
        shapeSegment(text, paragraphStart, d.byteLength, fontSize, runs, layout);
        return layout;
    }

    function shapeSegment(text:String, start:Int, end:Int, fontSize:Pixels, fontRuns:Array<FontRun>, layout:LineLayout):Void {
        if (end <= start)
            return;

        final segmentFontRuns = clipFontRuns(fontRuns, start, end);
        final segment = layoutLineNoSeparators(Utf8.substring(text, start, end), fontSize, segmentFontRuns);

        for (run in segment.runs) {
            for (glyph in run.glyphs) {
                glyph.index += start;
                glyph.position = new Point(glyph.position.x + layout.width, glyph.position.y);
            }
            final last = layout.runs.length > 0 ? layout.runs[layout.runs.length - 1] : null;
            if (last != null && (last.fontId:Int) == (run.fontId:Int)) {
                for (glyph in run.glyphs)
                    last.glyphs.push(glyph);
            }
            else {
                layout.runs.push(run);
            }
        }

        layout.width += segment.width;
        layout.ascent = Math.max(layout.ascent, segment.ascent);
        layout.descent = Math.max(layout.descent, segment.descent);
    }

    static function clipFontRuns(fontRuns:Array<FontRun>, start:Int, end:Int):Array<FontRun> {
        final clipped:Array<FontRun> = [];
        var offs = 0;
        for (run in fontRuns) {
            final runStart = offs;
            offs += run.len;
            if (offs <= start) {
                continue;
            }
            if (runStart >= end) {
                break;
            }
            final s = Std.int(Math.max(runStart, start));
            final e = Std.int(Math.min(offs, end));
            if (s < e) {
                clipped.push(new FontRun(e - s, run.fontId));
            }
        }
        return clipped;
    }

    // Spans of the line being laid out: [start, end) byte ranges and their font id
    final spanStarts:Array<Int> = [];
    final spanEnds:Array<Int> = [];
    final spanFontIds:Array<Int> = [];
    final shapeRuns:Array<ttf.shape.FontRun> = [];
    final fallbackLists:Map<Int, Array<ttf.Font>> = new Map();

    final fallbackListGenerations:Map<Int, Int> = new Map();

    /** Advanced when the faces or the system fallback faces change */
    var fallbackGeneration:Int = 0;

    /**
     * Faces tried for characters missing from `face`: every other face, in
     * the order fonts were added (cosmic-text falls back on its database),
     * then the system fallback faces loaded so far, file by file, the faces
     * of a file ordered by how close they are to the weight and style of
     * `face`.
     */
    function databaseFallbacks(face:ttf.Font):Array<ttf.Font> {
        if (face.isInstance)
            return instanceFallbacks(face);
        final faceIndex = faces.indexOf(face);
        var list = fallbackLists.get(faceIndex);
        if (list == null || fallbackListGenerations.get(faceIndex) != fallbackGeneration) {
            list = [for (f in faces) if (f != face) f];
            final system = systemFallback;
            if (system != null && system.faces.length > 0) {
                final order = [for (i in 0...system.faces.length) i];
                inline function distance(f:ttf.Font):Int {
                    return Std.int(Math.abs(f.weight - face.weight)) + (f.italic != face.italic ? 1000 : 0);
                }
                // Stable: insertion sort on (file rank, distance)
                for (i in 1...order.length) {
                    final v = order[i];
                    final rank = system.fileRanks[v];
                    final dist = distance(system.faces[v]);
                    var j = i - 1;
                    while (j >= 0) {
                        final o = order[j];
                        final oRank = system.fileRanks[o];
                        if (oRank < rank || (oRank == rank && distance(system.faces[o]) <= dist))
                            break;
                        order[j + 1] = o;
                        j--;
                    }
                    order[j + 1] = v;
                }
                for (i in order) {
                    final f = system.faces[i];
                    if (f != face)
                        list.push(f);
                }
            }
            fallbackLists.set(faceIndex, list);
            fallbackListGenerations.set(faceIndex, fallbackGeneration);
        }
        return list;
    }

    final instanceFallbackLists:haxe.ds.ObjectMap<ttf.Font, Array<ttf.Font>> = new haxe.ds.ObjectMap();

    final instanceFallbackGenerations:haxe.ds.ObjectMap<ttf.Font, Int> = new haxe.ds.ObjectMap();

    /**
     * `databaseFallbacks` for an instance of a variable font: every face
     * but its base font, then the system fallback faces ordered the same
     * way, by how close they are to the weight and style of the instance
     * (the fallback of a semibold instance is the semibold of the fallback
     * family).
     */
    function instanceFallbacks(face:ttf.Font):Array<ttf.Font> {
        var list = instanceFallbackLists.get(face);
        if (list == null || instanceFallbackGenerations.get(face) != fallbackGeneration) {
            final base = face.baseFont;
            list = [for (f in faces) if (f != base) f];
            final system = systemFallback;
            if (system != null && system.faces.length > 0) {
                final order = [for (i in 0...system.faces.length) i];
                inline function distance(f:ttf.Font):Int {
                    return Std.int(Math.abs(f.weight - face.weight)) + (f.italic != face.italic ? 1000 : 0);
                }
                // Stable: insertion sort on (file rank, distance)
                for (i in 1...order.length) {
                    final v = order[i];
                    final rank = system.fileRanks[v];
                    final dist = distance(system.faces[v]);
                    var j = i - 1;
                    while (j >= 0) {
                        final o = order[j];
                        final oRank = system.fileRanks[o];
                        if (oRank < rank || (oRank == rank && distance(system.faces[o]) <= dist))
                            break;
                        order[j + 1] = o;
                        j--;
                    }
                    order[j + 1] = v;
                }
                for (i in order) {
                    final f = system.faces[i];
                    if (f != base)
                        list.push(f);
                }
            }
            instanceFallbackLists.set(face, list);
            instanceFallbackGenerations.set(face, fallbackGeneration);
        }
        return list;
    }

    final sizedFallbackLists:haxe.ds.ObjectMap<Array<ttf.Font>, Map<Int, Array<ttf.Font>>> = new haxe.ds.ObjectMap();

    var sizedFallbackGeneration:Int = -1;

    /**
     * A fallback list at a font size: its faces of the font database that
     * have an optical size axis are replaced by their instance of that
     * size, so a fallback glyph is measured with the instance it is
     * rasterized from (`sizedFace`). The faces of the system fallback are
     * left as they are. The list itself when no face is concerned (every
     * list of static fonts).
     */
    function sizedFallbacks(list:Array<ttf.Font>, fontSize:Float):Array<ttf.Font> {
        if (!variableFonts)
            return list;
        // the words of a line usually share their list and their size
        if (list == lastSizedList && fontSize == lastSizedSize && sizedFallbackGeneration == fallbackGeneration)
            return lastSizedResult;
        final result = sizedFallbacksUncached(list, fontSize);
        lastSizedList = list;
        lastSizedSize = fontSize;
        lastSizedResult = result;
        return result;
    }

    var lastSizedList:Null<Array<ttf.Font>> = null;

    var lastSizedSize:Float = -1;

    var lastSizedResult:Null<Array<ttf.Font>> = null;

    function sizedFallbacksUncached(list:Array<ttf.Font>, fontSize:Float):Array<ttf.Font> {
        if (sizedFallbackGeneration != fallbackGeneration) {
            sizedFallbackLists.clear();
            sizedFallbackGeneration = fallbackGeneration;
        }
        var bySize = sizedFallbackLists.get(list);
        if (bySize == null) {
            var any = false;
            for (f in list) {
                if (f.axisIndex('opsz') >= 0 && faces.indexOf(f.baseFont) != -1) {
                    any = true;
                    break;
                }
            }
            bySize = new Map();
            // -1: the list has no face with an optical size
            if (!any)
                bySize.set(-1, list);
            sizedFallbackLists.set(list, bySize);
        }
        if (bySize.exists(-1))
            return list;
        final key = Math.round(fontSize * 2);
        var result = bySize.get(key);
        if (result == null) {
            result = [];
            for (f in list) {
                final opsz = f.axisIndex('opsz');
                if (opsz >= 0 && faces.indexOf(f.baseFont) != -1) {
                    final coords = f.variationCoords();
                    coords[opsz] = Math.round(f.axes[opsz].clamp(fontSize) * 2) / 2;
                    result.push(f.instanceAt(coords));
                }
                else {
                    result.push(f);
                }
            }
            bySize.set(key, result);
        }
        return result;
    }

    /** Code points whose coverage was checked (covered, or covered by no system font) */
    final coverageChecked:Map<Int, Bool> = new Map();

    /**
     * Loads the system fallback fonts needed by the characters of a line
     * that no face covers yet (before shaping, so the shaper can use them).
     */
    function ensureSystemCoverage(d:Utf8Text, colorEmoji:Bool):Void {
        final system = systemFallback;
        if (system == null)
            return;
        for (k in 0...d.count) {
            final c = d.codePoints[k];
            // Emoji sequences want a color font (same rules as the shaper,
            // and every emoji with `Font.preferColorEmoji`)
            final next = k + 1 < d.count ? d.codePoints[k + 1] : -1;
            if (next == 0xFE0F || (next >= 0x1F3FB && next <= 0x1F3FF) || (c >= 0x1F1E6 && c <= 0x1F1FF)
                || (c > 0x7F && next != 0xFE0E && isEmojiPresentation(c)) || (colorEmoji && isColorEmoji(c, next))) {
                final key = c | COLOR_COVERAGE;
                if (!coverageChecked.exists(key)) {
                    coverageChecked.set(key, true);
                    if (!anyColorFaceCovers(c, system)) {
                        final count = system.faces.length;
                        system.loadEmojiFace();
                        if (system.faces.length != count)
                            fallbackGeneration++;
                    }
                }
                // Drawn by the emoji font: no text font needed
                if (anyColorFaceCovers(c, system))
                    continue;
            }
            if (c <= 0x7F || coverageChecked.exists(c))
                continue;
            coverageChecked.set(c, true);
            final count = system.faces.length;
            if (anyFaceCovers(c, system)) {
                // A system file that was probed and left unread may map the
                // character and come before the system faces read so far
                if (!addedTextFaceCovers(c) && system.loadSkippedFor(c))
                    fallbackGeneration++;
                continue;
            }
            // First the files already tried for other characters, which
            // were left unread because they did not map those
            system.loadSkippedFor(c);
            if (system.faces.length == count || !anyFaceCovers(c, system))
                system.loadFaceFor(c);
            if (system.faces.length != count)
                fallbackGeneration++;
        }
    }

    /** Whether an added face (not a system one) without color glyphs maps the character */
    function addedTextFaceCovers(c:Int):Bool {
        for (f in faces) {
            if (f.glyphForChar(c) != 0 && !f.hasColorGlyphs)
                return true;
        }
        return false;
    }

    /** Key of `coverageChecked` for the color coverage of a code point */
    static inline final COLOR_COVERAGE = 0x40000000;

    function anyColorFaceCovers(c:Int, system:SystemFontFallback):Bool {
        for (f in faces) {
            if (f.hasColorGlyphs && f.glyphForChar(c) != 0)
                return true;
        }
        for (f in system.faces) {
            if (f.hasColorGlyphs && f.glyphForChar(c) != 0)
                return true;
        }
        return false;
    }

    /**
     * Whether a face without color glyphs maps the character (text
     * presentation: the shaper prefers them, so a color font covering it is
     * not enough).
     */
    function anyFaceCovers(c:Int, system:SystemFontFallback):Bool {
        for (f in faces) {
            if (f.glyphForChar(c) != 0 && !f.hasColorGlyphs)
                return true;
        }
        for (f in system.faces) {
            if (f.glyphForChar(c) != 0 && !f.hasColorGlyphs)
                return true;
        }
        return false;
    }

    /** Font size of the line being laid out (`addWord` picks the optical size instances with it) */
    var layoutFontSize:Float = 0;

    function layoutLineNoSeparators(text:String, fontSize:Pixels, fontRuns:Array<FontRun>):LineLayout {
        layoutFontSize = fontSize;
        final d = decoded.reset(text);
        final colorEmoji = anyColorEmojiRun(fontRuns);
        if (systemFallback != null)
            ensureSystemCoverage(d, colorEmoji);
        spanStarts.resize(0);
        spanEnds.resize(0);
        spanFontIds.resize(0);

        // Spans: primary font, or the user fallback covering each grapheme
        var offs = 0;
        for (run in fontRuns) {
            final runEnd = offs + run.len;
            if ((run.fontId:Int) < 0 || (run.fontId:Int) >= loadedFonts.length) {
                offs = runEnd;
                continue;
            }
            final loaded = loadedFonts[run.fontId];
            if (systemFallback != null) {
                computeSystemRunSpans(d, offs, runEnd, run.fontId, loaded.userFallbackChain, loaded.preferColorEmoji);
            }
            else if (loaded.preferColorEmoji) {
                computeRunSpans(d, offs, runEnd, run.fontId, loaded.userFallbackChain, true);
            }
            else if (loaded.userFallbackChain.length == 0) {
                if (runEnd > offs)
                    pushSpan(offs, runEnd, run.fontId);
            }
            else {
                computeRunSpans(d, offs, runEnd, run.fontId, loaded.userFallbackChain, false);
            }
            offs = runEnd;
        }

        // Shape each word on its own, like cosmic-text, or the whole line
        // when every run asks for whole run shaping, like a browser
        shapeRuns.resize(0);
        wordStarts.resize(0);
        if (spanStarts.length > 0) {
            if (allWholeRuns(fontRuns))
                addWord(0, d.byteLength);
            else
                addWordRuns(d);
        }

        if (shapeRuns.length == 0 || d.count == 0) {
            return new LineLayout(fontSize, 0, 0, 0, [], d.byteLength);
        }

        final hasTab = text.indexOf('\t') != -1;
        final shapedText = hasTab ? StringTools.replace(text, '\t', ' ') : text;
        final shaped = shaper.layoutLine(shapedText, fontSize, shapeRuns);

        // Layout of the glyphs in f32, like cosmic-text 0.19 (src/shape.rs:
        // `shape_fallback`, the tab stops of `ShapeLine::build`, then
        // `layout_to_buffer` without wrapping, alignment or hinting): advances
        // in ems (`x_advance as f32 / units_per_em`), tabs moved to the next
        // stop in ems, pixel advances `font_size.mul_add(advance, 0.0)` (the
        // exact product rounded once) accumulated glyph by glyph for the pen
        // position, and the line width summed word by word. GPUI places each
        // glyph at the pen position (`LayoutGlyph::x` and `y`): the glyph
        // offsets of the shaper are not applied.
        final size = f32(fontSize);
        final runs:Array<ShapedRun> = [];
        var tabX = 0.0;
        var x = 0.0;
        var width = 0.0;
        var wordWidth = 0.0;
        var wordIndex = 0;
        var spanIndex = 0;
        for (ttfRun in shaped.runs) {
            final face = ttfRun.font;
            final unitsPerEm = face.unitsPerEm;
            // Tracking of a variable font (`trak`), in whole font units per glyph:
            // the interpolated value is truncated toward zero, as CoreText (and
            // WebKit on top of it) do for the macOS system font
            final rawTracking = variableFonts && variableFontTracking && face.baseFont.isVariable && faces.indexOf(face.baseFont) != -1
                ? face.tracking(fontSize) : 0.0;
            final tracking = rawTracking < 0 ? Math.fceil(rawTracking) : Math.ffloor(rawTracking);
            for (g in ttfRun.glyphs) {
                while (spanIndex < spanStarts.length - 1 && g.index >= spanEnds[spanIndex])
                    spanIndex++;
                while (spanIndex > 0 && g.index < spanStarts[spanIndex])
                    spanIndex--;
                final spanFontId = spanFontIds[spanIndex];
                final spanLoaded = loadedFonts[spanFontId];
                final fontId = (spanLoaded.face == face || (spanLoaded.opszAxis >= 0 && sizedFace(spanLoaded, fontSize) == face))
                    ? spanFontId : fontIdForFace(face);
                final loaded = loadedFonts[fontId];

                var advance = tracking != 0 && g.advanceUnits != 0
                    ? f32((g.advanceUnits + tracking) / unitsPerEm)
                    : f32(g.advanceUnits / unitsPerEm);
                if (hasTab && d.codePointAtByte(g.index) == '\t'.code) {
                    // Tabs are shaped as spaces, then advance to the next tab stop
                    final tabXAdvance = f32(TAB_WIDTH * advance);
                    if (tabXAdvance > 0) {
                        final tabStop = f32(f32(Math.ffloor(f32(tabX / tabXAdvance)) + 1.0) * tabXAdvance);
                        advance = f32(tabStop - tabX);
                    }
                }
                tabX = f32(tabX + advance);
                final xAdvance = f32(size * advance);

                while (wordIndex < wordStarts.length - 1 && g.index >= wordStarts[wordIndex + 1]) {
                    width = f32(width + wordWidth);
                    wordWidth = 0.0;
                    wordIndex++;
                }
                wordWidth = f32(wordWidth + xAdvance);

                final isEmoji = loaded.isKnownEmojiFont;

                // Rust: "HACK: Prevent crash caused by variation selectors."
                // (Noto Color Emoji's glyph 3; glyph 3 of Apple Color Emoji
                // is its space, which GPUI's macOS platform keeps)
                if ((g.id:Int) == 3 && isEmoji && face.postScriptName == 'NotoColorEmoji') {
                    x = f32(x + xAdvance);
                    continue;
                }

                final glyph = new ShapedGlyph(g.id, new Point(x, 0.0), g.index, isEmoji);
                x = f32(x + xAdvance);
                final last = runs.length > 0 ? runs[runs.length - 1] : null;
                if (last != null && (last.fontId:Int) == fontId) {
                    last.glyphs.push(glyph);
                }
                else {
                    runs.push(new ShapedRun(fontId, [glyph]));
                }
            }
        }

        width = f32(width + wordWidth);

        return new LineLayout(fontSize, width, shaped.ascent, shaped.descent, runs, d.byteLength);
    }

    static inline function f32(value:Float):Float {
        return Shaper.f32(value);
    }

    static inline final TAB_WIDTH:Int = 4;

    /** Whether a run of a line uses a font that prefers color emoji */
    function anyColorEmojiRun(fontRuns:Array<FontRun>):Bool {
        for (run in fontRuns) {
            final id:Int = run.fontId;
            if (id >= 0 && id < loadedFonts.length && loadedFonts[id].preferColorEmoji)
                return true;
        }
        return false;
    }

    /** Whether every run of a line uses a font shaped by whole runs */
    function allWholeRuns(fontRuns:Array<FontRun>):Bool {
        var any = false;
        for (run in fontRuns) {
            final id:Int = run.fontId;
            if (id < 0 || id >= loadedFonts.length)
                continue;
            if (!loadedFonts[id].wholeRuns)
                return false;
            any = true;
        }
        return any;
    }

    inline function pushSpan(start:Int, end:Int, fontId:Int):Void {
        // cosmic-text keeps spans in a `RangeMap`, which coalesces adjacent
        // spans with the same attributes: runs of the same font that only
        // differ by their decorations are shaped together (kerning and
        // ligatures across the boundary)
        final last = spanStarts.length - 1;
        if (last >= 0 && spanEnds[last] == start && spanFontIds[last] == fontId) {
            spanEnds[last] = end;
            return;
        }
        spanStarts.push(start);
        spanEnds.push(end);
        spanFontIds.push(fontId);
    }

    /**
     * Groups the graphemes of a run into spans, by the font (primary or user
     * fallback) that covers them (Rust `compute_run_spans`). Graphemes are
     * approximated by code points followed by their continuation characters.
     */
    function computeRunSpans(d:Utf8Text, runOffset:Int, runEnd:Int, primary:Int, fallbackChain:Array<Int>, colorEmoji:Bool):Void {
        if (runEnd <= runOffset)
            return;
        var spanStart = runOffset;
        var spanSlot = -1;
        var spanFontId = primary;
        var k = d.indexAtByte(runOffset);
        while (k < d.count && d.byteOffsets[k] < runEnd) {
            final abs = d.byteOffsets[k];
            final ch = d.codePoints[k];
            final next = k + 1 < d.count && d.byteOffsets[k + 1] < runEnd ? d.codePoints[k + 1] : -1;
            k++;
            // Skip the rest of the grapheme
            while (k < d.count && d.byteOffsets[k] < runEnd && ttf.Utf8.isContinuation(d.codePoints[k]))
                k++;
            // `Font.preferColorEmoji`: an emoji goes to a color font
            final colorId = colorEmoji && isColorEmoji(ch, next) ? colorEmojiFontId(ch) : -1;
            if (colorId != -1) {
                if (colorId == spanFontId && spanSlot == COLOR_SLOT)
                    continue;
                if (abs > spanStart)
                    pushSpan(spanStart, abs, spanFontId);
                spanStart = abs;
                spanSlot = COLOR_SLOT;
                spanFontId = colorId;
                continue;
            }
            final nextSlot = pickCoveringSlot(ch, spanSlot == COLOR_SLOT ? -1 : spanSlot, primary, fallbackChain);
            if (nextSlot == spanSlot) {
                continue;
            }
            if (abs > spanStart) {
                pushSpan(spanStart, abs, spanFontId);
            }
            spanStart = abs;
            spanSlot = nextSlot;
            spanFontId = nextSlot < 0 ? primary : fallbackChain[nextSlot];
        }
        if (spanStart < runEnd) {
            pushSpan(spanStart, runEnd, spanFontId);
        }
    }

    /**
     * `computeRunSpans` with the fonts of the system: a grapheme that
     * neither the primary font, nor its user fallbacks, nor any added face
     * maps goes to the system font of its script in the order of the
     * system's lists (`SystemFontFallback.preferredFaceFor`: kana in
     * Hiragino Sans before the Hiragino Sans GB loaded for Han text, like
     * the per script fallbacks of cosmic-text and of a browser), instead of
     * the first system face loaded that maps it.
     */
    /** `computeRunSpans`'s slot of a span on a color emoji font */
    static inline final COLOR_SLOT = -2;

    function computeSystemRunSpans(d:Utf8Text, runOffset:Int, runEnd:Int, primary:Int, fallbackChain:Array<Int>, colorEmoji:Bool):Void {
        if (runEnd <= runOffset)
            return;
        final system = systemFallback;
        var spanStart = runOffset;
        var spanFontId = primary;
        var k = d.indexAtByte(runOffset);
        while (k < d.count && d.byteOffsets[k] < runEnd) {
            final abs = d.byteOffsets[k];
            final ch = d.codePoints[k];
            final next = k + 1 < d.count && d.byteOffsets[k + 1] < runEnd ? d.codePoints[k + 1] : -1;
            k++;
            while (k < d.count && d.byteOffsets[k] < runEnd && ttf.Utf8.isContinuation(d.codePoints[k]))
                k++;
            var fontId = primary;
            // `Font.preferColorEmoji`: an emoji goes to a color font
            final colorId = colorEmoji && isColorEmoji(ch, next) ? colorEmojiFontId(ch) : -1;
            if (colorId != -1) {
                fontId = colorId;
            }
            else if (ch > 0x7F && !covers(primary, ch)) {
                // the user fallback of the span when it maps the character
                // (Rust `pick_covering_slot`), else the first one that does
                if (spanFontId != primary && fallbackChain.indexOf(spanFontId) != -1 && covers(spanFontId, ch)) {
                    fontId = spanFontId;
                }
                else {
                    var found = false;
                    for (id in fallbackChain) {
                        if (covers(id, ch)) {
                            fontId = id;
                            found = true;
                            break;
                        }
                    }
                    if (!found && !addedFaceCovers(ch)) {
                        final count = system.faces.length;
                        final face = system.preferredFaceFor(ch);
                        if (system.faces.length != count)
                            fallbackGeneration++;
                        if (face != null)
                            fontId = fontIdForFace(face);
                    }
                }
            }
            if (fontId == spanFontId)
                continue;
            if (abs > spanStart)
                pushSpan(spanStart, abs, spanFontId);
            spanStart = abs;
            spanFontId = fontId;
        }
        if (spanStart < runEnd)
            pushSpan(spanStart, runEnd, spanFontId);
    }

    function addedFaceCovers(ch:Int):Bool {
        for (f in faces) {
            if (f.glyphForChar(ch) != 0)
                return true;
        }
        return false;
    }

    inline function covers(fontId:Int, ch:Int):Bool {
        return fontId >= 0 && fontId < loadedFonts.length && loadedFonts[fontId].face.glyphForChar(ch) != 0;
    }

    /** Slot of the font covering a character: -1 for the primary font, else an index in the chain */
    function pickCoveringSlot(ch:Int, current:Int, primary:Int, fallbackChain:Array<Int>):Int {
        if (ch <= 0x7F) {
            return -1;
        }
        if (covers(primary, ch)) {
            return -1;
        }
        final currentId = current < 0 ? primary : fallbackChain[current];
        if (covers(currentId, ch)) {
            return current;
        }
        for (i in 0...fallbackChain.length) {
            if (covers(fallbackChain[i], ch))
                return i;
        }
        return -1;
    }

    /** Byte offsets where the words of the line being laid out start */
    final wordStarts:Array<Int> = [];

    /**
     * Adds ttf runs for the words of the line, like cosmic-text's
     * `ShapeSpan::build` and `ShapeWord::build` (cosmic-text 0.19,
     * src/shape.rs, the line being one left to right span): words end at the
     * UAX#14 line break opportunities, except between two ASCII punctuation
     * characters that the font joins (a ligature or a contextual alternate,
     * found by shaping the pair alone); the whitespace at the end of a word
     * is split off, one word per whitespace character. Each word is shaped on
     * its own, so contextual rules do not see across a break opportunity
     * (in Inter, the hyphen of "234-" is `hyphen.case`), and a word that
     * spans several fonts is shaped in one run per font.
     */
    function addWordRuns(d:Utf8Text):Void {
        final end = d.byteLength;
        if (end <= 0)
            return;
        if (spanBytesText != d.text) {
            spanBytesText = d.text;
            spanBytes = Bytes.ofString(d.text, UTF8);
        }
        final breaks = unicode_linebreak.UnicodeLinebreak.linebreaksBytes(spanBytes, 0, end);
        var startWord = 0;
        while (breaks.nextBreak()) {
            final endLb = breaks.index;
            if (endLb > 0 && endLb < end) {
                final c1 = d.codePointAtByte(endLb - 1);
                final c2 = d.codePointAtByte(endLb);
                if (isAsciiPunctuation(c1) && isAsciiPunctuation(c2)) {
                    // The probe uses the font of the text after the break
                    final s = spanAt(endLb);
                    if (s >= 0 && joinsPair(loadedFonts[spanFontIds[s]], c1, c2))
                        continue;
                }
            }
            // Split off the whitespace at the end of the word
            var startLb = endLb;
            var k = d.indexAtByte(endLb) - 1;
            while (k >= 0 && d.byteOffsets[k] >= startWord && Utf8.isWhitespace(d.codePoints[k])) {
                startLb = d.byteOffsets[k];
                k--;
            }
            if (startWord < startLb)
                addWord(startWord, startLb);
            var offset = startLb;
            while (offset < endLb) {
                final len = Utf8.codePointLength(d.codePointAtByte(offset));
                addWord(offset, offset + len);
                offset += len;
            }
            startWord = endLb;
        }
    }

    /** Adds the runs of a word: one per span (font) it overlaps */
    function addWord(start:Int, end:Int):Void {
        wordStarts.push(start);
        for (s in 0...spanStarts.length) {
            final runStart = spanStarts[s] > start ? spanStarts[s] : start;
            final runEnd = spanEnds[s] < end ? spanEnds[s] : end;
            if (runStart >= runEnd)
                continue;
            final loaded = loadedFonts[spanFontIds[s]];
            shapeRuns.push(new ttf.shape.FontRun(runEnd - runStart, sizedFace(loaded, layoutFontSize),
                sizedFallbacks(databaseFallbacks(loaded.face), layoutFontSize), loaded.features));
        }
    }

    /** Index of the span containing a byte offset, or -1 */
    function spanAt(offset:Int):Int {
        for (s in 0...spanStarts.length) {
            if (offset >= spanStarts[s] && offset < spanEnds[s])
                return s;
        }
        return -1;
    }

    var spanBytesText:Null<String> = null;

    var spanBytes:Null<Bytes> = null;

    static inline function isAsciiPunctuation(c:Int):Bool {
        return (c >= 0x21 && c <= 0x2F) || (c >= 0x3A && c <= 0x40) || (c >= 0x5B && c <= 0x60) || (c >= 0x7B && c <= 0x7E);
    }

    final probeShaper = new Shaper();

    final joinedPairs:Map<String, Bool> = new Map();

    /**
     * cosmic-text's ligature probe: the pair shaped alone gives fewer glyphs
     * than characters, or glyphs other than the cmap's.
     */
    function joinsPair(loaded:LoadedFont, c1:Int, c2:Int):Bool {
        final key = loadedFonts.indexOf(loaded) + ':' + c1 + ':' + c2;
        final cached = joinedPairs.get(key);
        if (cached != null)
            return cached;
        final probe = String.fromCharCode(c1) + String.fromCharCode(c2);
        final shaped = probeShaper.layoutLine(probe, 16, [new ttf.shape.FontRun(2, loaded.face, [], loaded.features)]);
        final ids:Array<Int> = [];
        for (run in shaped.runs)
            for (glyph in run.glyphs)
                ids.push(glyph.id);
        final joined = ids.length < 2 || ids[0] != loaded.face.glyphForChar(c1) || ids[1] != loaded.face.glyphForChar(c2);
        joinedPairs.set(key, joined);
        return joined;
    }
}

private class LoadedFont {

    public final face:ttf.Font;

    public final features:Features;

    public final isKnownEmojiFont:Bool;

    /** Font ids of the user fallbacks, resolved at load time */
    public var userFallbackChain:Array<Int>;

    /** Horizontal shear of a synthetic oblique (0: upright as drawn) */
    public var obliqueSkew:Float = 0;

    /** Shaped by whole runs, not word by word (`Font.wholeRunShaping`) */
    public var wholeRuns:Bool = false;

    /** Emoji drawn with a color font (`Font.preferColorEmoji`) */
    public var preferColorEmoji:Bool = false;

    /**
     * Index of the optical size axis (`opsz`) of a variable face, -1 without
     * one or when the face keeps its default optical size (a face of the
     * system fallback)
     */
    public var opszAxis:Int;

    /** Instances of the face by optical size (keys in half points) */
    var sizedFaces:Null<Map<Int, ttf.Font>> = null;

    var lastSizeKey:Int = -1;

    var lastSizedFace:Null<ttf.Font> = null;

    public function new(face:ttf.Font, features:Features, isKnownEmojiFont:Bool, userFallbackChain:Array<Int>) {
        this.face = face;
        this.features = features;
        this.isKnownEmojiFont = isKnownEmojiFont;
        this.userFallbackChain = userFallbackChain;
        this.opszAxis = face.axisIndex('opsz');
    }

    /**
     * The instance of the face at the optical size of a font size (in
     * points, clamped to the axis, quantized to half a point): the other
     * axes keep the coordinates of the face.
     */
    public function sizedFace(fontSize:Float):ttf.Font {
        if (opszAxis < 0)
            return face;
        final axis = face.axes[opszAxis];
        final key = Math.round(axis.clamp(fontSize) * 2);
        if (key == lastSizeKey)
            return lastSizedFace;
        var sized = sizedFaces;
        if (sized == null) {
            sized = new Map();
            sizedFaces = sized;
        }
        var result = sized.get(key);
        if (result == null) {
            final coords = face.variationCoords();
            coords[opszAxis] = key / 2;
            result = face.instanceAt(coords);
            sized.set(key, result);
        }
        lastSizeKey = key;
        lastSizedFace = result;
        return result;
    }

}
