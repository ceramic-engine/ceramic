// New code for the Haxe port of gpui-kit (no Rust origin). See NOTICE.md.
package glaze.kit.audio;

import glaze.App;
import glaze.Bounds;
import glaze.Component;
import glaze.ElementId;
import glaze.ElementIdArg;
import glaze.Hsla;
import glaze.IntoElement;
import glaze.IntoHsla;
import glaze.Point;
import glaze.Size;
import glaze.StyleRefinement;
import glaze.Styled;
import glaze.Window;
import glaze.kit.theme.Theme;

import glaze.Prelude.*;

using glaze.kit.base.StyledExt;

/**
 * The shape of a sound: one column for each slice of the part shown, from
 * the lowest to the highest sample of the slice.
 *
 * The component does not know the samples. It asks `peaks` for the part it
 * shows, cut in as many slices as it has columns: the answer holds the
 * lowest then the highest value of each slice, from -1 to 1. `start` and
 * `end` tell the part shown as shares of the whole sound (0 to 1), so that
 * a view that zooms and scrolls only changes these two numbers.
 *
 * ```haxe
 * Waveform.component('wave').range(0.25, 0.5)
 *     .peaks((columns, start, end) -> wave.peaksOf(columns, start, end))
 * ```
 *
 * With `bar` over 1 the columns are bars with a gap between them, the look
 * of a small preview. `played` tints what is before a position.
 */
class Waveform extends Component implements Styled {

    final id:ElementId;

    final waveStyle:StyleRefinement = new StyleRefinement();

    /** The lowest and the highest value of each of `columns` slices of the part from `start` to `end` (shares of the sound). */
    @prop var peaks:Null<(columns:Int, start:Float, end:Float) -> Array<Float>> = null;

    /** Where the part shown starts, as a share of the sound. */
    @prop var start:Float = 0.;

    /** Where the part shown ends, as a share of the sound. */
    @prop var end:Float = 1.;

    /** The width of a column, in pixels. */
    @prop var bar:Float = 1.;

    /** The room between two columns, in pixels. */
    @prop var gap:Float = 0.;

    /** What is before this share of the sound is drawn in the played color. Under 0: nothing is. */
    @prop var played:Float = -1.;

    /** How much of the height a full scale sample takes: 1 touches the edges. */
    @prop var reach:Float = 1.;

    var waveColor:Null<Hsla> = null;

    var playedColor:Null<Hsla> = null;

    public function new(id:ElementIdArg) {
        super();
        this.id = id;
    }

    public inline function style():StyleRefinement {
        return waveStyle;
    }

    /** The part shown, as shares of the sound. */
    public function range(start:Float, end:Float):Waveform {
        this.start = start;
        this.end = end;
        return this;
    }

    /** The color of the shape, instead of the muted foreground of the theme. */
    public function color(color:IntoHsla):Waveform {
        waveColor = color;
        return this;
    }

    /** The color of what was played, instead of the primary color of the theme. */
    public function colorPlayed(color:IntoHsla):Waveform {
        playedColor = color;
        return this;
    }

    /** How many columns fit in a width. */
    public static function columnsIn(width:Float, bar:Float, gap:Float):Int {
        final step = Math.max(1., bar) + Math.max(0., gap);
        return width > 0. ? Math.floor((width + Math.max(0., gap)) / step) : 0;
    }

    /**
     * Where a column goes in a height: its top and its height, around the
     * middle. A silent slice still shows a line one pixel high.
     */
    public static function column(low:Float, high:Float, height:Float, reach:Float):{top:Float, height:Float} {
        if (low < -1.) low = -1.;
        if (high > 1.) high = 1.;
        if (high < low) high = low;
        final half = height * 0.5 * reach;
        final middle = height * 0.5;
        final tall = (high - low) * half;
        // Too thin to be seen: a line one pixel high, where the slice is
        if (tall < 1.) return { top: middle - (high + low) * 0.5 * half - 0.5, height: 1. };
        final top = middle - high * half;
        return { top: top, height: tall };
    }

    public function render(window:Window, cx:App):IntoElement {
        final theme = Theme.global(cx);
        final source = peaks;
        final from = start;
        final to = end;
        final wide = Math.max(1., bar);
        final between = Math.max(0., gap);
        final scale = reach;
        final position = played;
        final rest:Hsla = waveColor != null ? waveColor : theme.mutedForeground;
        final lit:Hsla = playedColor != null ? playedColor : theme.primary;
        return div().id(id).relative().wFull().hFull().refineStyle(waveStyle)
            .child(canvas((_, _, _) -> null, (bounds:Bounds, _, window:Window, _) -> {
                if (source == null || !(to > from)) return;
                final width:Float = bounds.size.width;
                final height:Float = bounds.size.height;
                final count = columnsIn(width, wide, between);
                if (count <= 0 || height <= 0.) return;
                final values = source(count, from, to);
                if (values == null) return;
                final left:Float = bounds.origin.x;
                final top:Float = bounds.origin.y;
                final shown = Std.int(Math.min(count, values.length >> 1));
                for (i in 0...shown) {
                    final at = column(values[i * 2], values[i * 2 + 1], height, scale);
                    final share = from + (to - from) * (i + 0.5) / count;
                    window.paintQuad(fill(new Bounds(new Point(left + i * (wide + between), top + at.top), new Size(px(wide), px(at.height))),
                        position >= 0. && share <= position ? lit : rest));
                }
            }).absolute().inset0());
    }

}
