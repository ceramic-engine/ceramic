// New code for the Haxe port of gpui-kit (no Rust origin). See NOTICE.md.
package glaze.kit.audio;

import glaze.App;
import glaze.Component;
import glaze.ElementId;
import glaze.ElementIdArg;
import glaze.Hsla;
import glaze.IntoElement;
import glaze.IntoHsla;
import glaze.StyleRefinement;
import glaze.Styled;
import glaze.Window;
import glaze.kit.theme.Theme;

import glaze.Prelude.*;

using glaze.kit.base.StyledExt;

/**
 * The level of a sound that plays: a bar that follows the level, a line
 * that stays where the level last peaked, and a light that goes on when
 * the level went over full scale and stays on until it is clicked.
 *
 * The component only shows what it is given: the level and the peak are
 * amplitudes (1 is full scale), measured and held by the caller. The bar
 * is not linear: half of its length is 24 dB under full scale, as on a
 * mixing desk, so that quiet sounds can be read (`floor` sets the level of
 * its empty end, -48 dB by default). `linear` shows the amplitude as it is.
 *
 * ```haxe
 * LevelMeter.component('music-level').level(bus.level).peak(held).clipped(clipped)
 *     .onClipClick((_, _) -> clipped = false)
 * ```
 */
class LevelMeter extends Component implements Styled {

    final id:ElementId;

    final meterStyle:StyleRefinement = new StyleRefinement();

    /** The level now, as an amplitude. */
    @prop var level:Float = 0.;

    /** The highest level of the last moments, shown as a line. Under 0: no line. */
    @prop var peak:Float = -1.;

    /** The level went over full scale. */
    @prop var clipped:Bool = false;

    /** Laid out from left to right instead of from bottom to top. */
    @prop var horizontal:Bool = false;

    /** The amplitude is shown as it is, instead of in decibels. */
    @prop var linear:Bool = false;

    /** The level of the empty end of the bar, in decibels. */
    @prop var floor:Float = -48.;

    /** The thickness of the bar, in pixels. */
    @prop var thickness:Float = 6.;

    /** Called when the light of a clipped meter is clicked. */
    @prop var onClipClick:Null<(Window, App) -> Void> = null;

    var barColor:Null<Hsla> = null;

    var hotColor:Null<Hsla> = null;

    var clipColor:Null<Hsla> = null;

    public function new(id:ElementIdArg) {
        super();
        this.id = id;
    }

    public inline function style():StyleRefinement {
        return meterStyle;
    }

    /** The color of the bar, instead of the success color of the theme. */
    public function color(color:IntoHsla):LevelMeter {
        barColor = color;
        return this;
    }

    /** The color of the top of the bar, close to full scale, instead of the warning color of the theme. */
    public function colorHot(color:IntoHsla):LevelMeter {
        hotColor = color;
        return this;
    }

    /** The color of the light, instead of the danger color of the theme. */
    public function colorClip(color:IntoHsla):LevelMeter {
        clipColor = color;
        return this;
    }

    /** How much of the bar an amplitude fills, from 0 to 1. */
    public static function share(level:Float, floor:Float, linear:Bool):Float {
        if (!(level > 0.)) return 0.;
        if (linear) return level > 1. ? 1. : level;
        if (!(floor < 0.)) floor = -48.;
        final decibels = 20. * Math.log(level) / Math.log(10);
        final result = 1. - decibels / floor;
        return result < 0. ? 0. : (result > 1. ? 1. : result);
    }

    /** Where the bar turns to its hot color: 6 dB under full scale. */
    public static function hotShare(floor:Float, linear:Bool):Float {
        return share(0.5, floor, linear);
    }

    public function render(window:Window, cx:App):IntoElement {
        final theme = Theme.global(cx);
        final filled = share(level, floor, linear);
        final held = peak >= 0. ? share(peak, floor, linear) : -1.;
        final hot = hotShare(floor, linear);
        final calm:Hsla = barColor != null ? barColor : theme.success;
        final warm:Hsla = hotColor != null ? hotColor : theme.warning;
        final red:Hsla = clipColor != null ? clipColor : theme.danger;
        final track = theme.border;
        final thick = thickness;
        final click = onClipClick;

        final light = div().id(ElementId.NamedChild(id, 'clip')).flexShrink0().rounded(px(1.5)).bg(clipped ? red : track);
        if (click != null && clipped) light.cursorPointer().onClick((_, window, cx) -> click(window, cx));
        final bar = div().id(ElementId.NamedChild(id, 'bar')).relative().flex1().rounded(px(1.5)).bg(track).overflowHidden();
        final root = div().id(id).flex().flexShrink0().gap(px(2.)).refineStyle(meterStyle);
        if (horizontal) {
            root.flexRow().h(px(thick)).minW(px(24.));
            light.w(px(4.)).hFull();
            bar.hFull();
            // The calm part, then the hot one over it
            bar.child(div().id(ElementId.NamedChild(id, 'level')).absolute().left(px(0.)).top(px(0.)).bottom(px(0.)).w(relative(Math.min(filled, hot))).bg(calm));
            if (filled > hot) bar.child(div().id(ElementId.NamedChild(id, 'hot')).absolute().left(relative(hot)).top(px(0.)).bottom(px(0.)).w(relative(filled - hot)).bg(warm));
            if (held > 0.) bar.child(div().id(ElementId.NamedChild(id, 'peak')).absolute().left(relative(held)).ml(px(-1.)).top(px(0.)).bottom(px(0.)).w(px(1.)).bg(held > hot ? warm : calm));
            return root.child(bar).child(light);
        }
        root.flexCol().w(px(thick)).minH(px(24.));
        light.h(px(4.)).wFull();
        bar.wFull();
        bar.child(div().id(ElementId.NamedChild(id, 'level')).absolute().left(px(0.)).right(px(0.)).bottom(px(0.)).h(relative(Math.min(filled, hot))).bg(calm));
        if (filled > hot) bar.child(div().id(ElementId.NamedChild(id, 'hot')).absolute().left(px(0.)).right(px(0.)).bottom(relative(hot)).h(relative(filled - hot)).bg(warm));
        if (held > 0.) bar.child(div().id(ElementId.NamedChild(id, 'peak')).absolute().left(px(0.)).right(px(0.)).bottom(relative(held)).h(px(1.)).bg(held > hot ? warm : calm));
        return root.child(light).child(bar);
    }

}
