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
import glaze.MouseButton;
import glaze.Point;
import glaze.Size;
import glaze.StyleRefinement;
import glaze.Styled;
import glaze.Window;
import glaze.kit.theme.Theme;

import glaze.Prelude.*;

using glaze.kit.base.StyledExt;

/** A mark of a time ruler. */
typedef TimeRulerTick = {
    /** Where it is, in pixels from the left of the ruler. */
    var x:Float;
    /** The time it marks, in seconds. */
    var time:Float;
    /** What it is called (`1.5`, `0:12`, `3` for a bar), or null for a small mark. */
    var label:Null<String>;
    /** A mark with a name is a major one. */
    var major:Bool;
};

/**
 * A ruler of time above a view that scrolls and zooms: in seconds, or in
 * bars and beats when it is given a tempo.
 *
 * `start` is the time at its left edge and `scale` the pixels of a second.
 * The marks are spaced so that their names never touch: the step between
 * two named marks is the smallest of 1, 2, 5, 10... (seconds) or of 1, 2,
 * 4, 8... (bars) that leaves `spacing` pixels between them.
 *
 * ```haxe
 * TimeRuler.component('ruler').start(scroll).scale(zoom).tempo(120).beatsPerBar(4)
 *     .onSeek((seconds, _, _) -> player.position = seconds)
 * ```
 */
class TimeRuler extends Component implements Styled {

    final id:ElementId;

    final rulerStyle:StyleRefinement = new StyleRefinement();

    /** The time at the left edge, in seconds. */
    @prop var start:Float = 0.;

    /** The width of a second, in pixels. */
    @prop var scale:Float = 100.;

    /** Beats per minute. Over 0, the ruler counts bars and beats. */
    @prop var tempo:Float = 0.;

    @prop var beatsPerBar:Int = 4;

    /** The least room between two named marks, in pixels. */
    @prop var spacing:Float = 64.;

    /** Called with the time under the pointer, on a press and while it is dragged. */
    @prop var onSeek:Null<(Float, Window, App) -> Void> = null;

    var markColor:Null<Hsla> = null;

    var nameGround:Null<Hsla> = null;

    public function new(id:ElementIdArg) {
        super();
        this.id = id;
    }

    public inline function style():StyleRefinement {
        return rulerStyle;
    }

    /** The color of the marks and of their names, instead of the muted foreground of the theme. */
    public function color(color:IntoHsla):TimeRuler {
        markColor = color;
        return this;
    }

    /**
     * A ground behind the name of each mark, or none (the default). An app that draws a
     * playhead under the ruler gives the color the ruler is on: the line then goes under
     * the names instead of through them.
     */
    public function labelGround(color:IntoHsla):TimeRuler {
        nameGround = color;
        return this;
    }

    /** A time in seconds as a ruler names it: `0.25`, `7`, `1:05`. */
    public static function timeLabel(seconds:Float, step:Float):String {
        final rounded = Math.round(seconds * 1000.) / 1000.;
        if (step >= 1. && rounded >= 60.) {
            final whole = Math.round(rounded);
            final rest = whole % 60;
            return Std.int(whole / 60) + ':' + (rest < 10 ? '0' : '') + rest;
        }
        if (step >= 1.) return Std.string(Math.round(rounded));
        final decimals = step >= 0.1 ? 1 : (step >= 0.01 ? 2 : 3);
        final factor = Math.pow(10, decimals);
        var text = Std.string(Math.round(rounded * factor) / factor);
        // Every mark of a ruler has as many decimals as its step asks for
        var dot = text.indexOf('.');
        if (dot == -1) {
            text += '.';
            dot = text.length - 1;
        }
        while (text.length - dot - 1 < decimals) text += '0';
        return text;
    }

    /** The step between two named marks, in seconds, for a scale. */
    public static function secondsStep(scale:Float, spacing:Float):Float {
        if (!(scale > 0.)) return 1.;
        final wanted = spacing / scale;
        var step = 0.001;
        final factors = [1., 2., 5.];
        while (true) {
            for (factor in factors) {
                if (step * factor >= wanted) return step * factor;
            }
            step *= 10.;
            if (step > 100000.) return step;
        }
    }

    /**
     * The marks of a ruler `width` pixels wide. With a tempo: a named mark
     * each few bars and a small one at each beat, or at each bar when the
     * beats would touch. Without: named marks at a round step of seconds,
     * each cut in five (or in four, or in two) by small ones.
     */
    public static function ticks(start:Float, width:Float, scale:Float, tempo:Float, beatsPerBar:Int, spacing:Float):Array<TimeRulerTick> {
        final result:Array<TimeRulerTick> = [];
        if (!(scale > 0.) || !(width > 0.)) return result;
        final end = start + width / scale;
        if (tempo > 0.) {
            if (beatsPerBar < 1) beatsPerBar = 1;
            final beat = 60. / tempo;
            final bar = beat * beatsPerBar;
            var every = 1;
            while (bar * every * scale < spacing) every *= 2;
            // The small marks: beats, then bars, when they have room
            final small = beat * scale >= 6. && every == 1 ? beat : (bar * scale >= 6. ? bar : 0.);
            final firstBar = Math.floor(Math.max(0., start) / bar);
            var index = firstBar;
            while (index * bar <= end) {
                if (index % every == 0 && index * bar >= start) {
                    result.push({ x: (index * bar - start) * scale, time: index * bar, label: Std.string(index + 1), major: true });
                }
                if (small > 0.) {
                    final count = small == beat ? beatsPerBar : 1;
                    for (inner in 0...count) {
                        final time = index * bar + inner * beat;
                        if (time < start || time > end) continue;
                        if (inner == 0 && index % every == 0) continue;
                        result.push({ x: (time - start) * scale, time: time, label: null, major: false });
                    }
                }
                index++;
                if (result.length > 4000) break;
            }
            return result;
        }
        final step = secondsStep(scale, spacing);
        // 1, 2 and 5 are cut in 5, 4 and 5 parts
        final lead = step / Math.pow(10, Math.floor(Math.log(step) / Math.log(10) + 1e-9));
        final parts = Math.abs(lead - 2.) < 0.01 ? 4 : 5;
        final small = step / parts;
        var index = Math.floor(Math.max(0., start) / small);
        while (index * small <= end) {
            final time = index * small;
            if (time >= start) {
                final major = index % parts == 0;
                result.push({ x: (time - start) * scale, time: time, label: major ? timeLabel(time, step) : null, major: major });
            }
            index++;
            if (result.length > 4000) break;
        }
        return result;
    }

    public function render(window:Window, cx:App):IntoElement {
        final theme = Theme.global(cx);
        final from = start;
        final zoom = scale;
        final bpm = tempo;
        final beats = beatsPerBar;
        final room = spacing;
        final color:Hsla = markColor != null ? markColor : theme.mutedForeground;
        final seek = onSeek;
        final rulerId = id;
        final state:RulerState = window.useKeyedState(ElementId.NamedChild(rulerId, 'ruler-state'), cx, _ -> new RulerState()).read(cx).value;

        final ruler = div().id(rulerId).relative().wFull().h(px(20.)).overflowHidden().textSize(px(10.)).textColor(color).refineStyle(rulerStyle);
        // The width the names of the marks are laid out for: the one the ruler was last drawn at
        final width:Float = state.bounds != null ? (state.bounds.size.width : Float) : 0.;
        ruler.child(canvas((bounds:Bounds, window:Window, cx:App) -> {
            state.bounds = bounds;
            // The ruler is not as wide as its names were laid out for (it was just made, or its panel
            // was resized): they are laid out again, so that they go as far as the marks
            if (Math.abs((bounds.size.width : Float) - width) > 0.5) window.defer(cx, (window, cx) -> window.refresh());
            return null;
        }, (bounds:Bounds, _, window:Window, _) -> {
            final left:Float = bounds.origin.x;
            final bottom:Float = (bounds.origin.y : Float) + (bounds.size.height : Float);
            for (tick in ticks(from, bounds.size.width, zoom, bpm, beats, room)) {
                final tall = tick.major ? 7. : 3.;
                window.paintQuad(fill(new Bounds(new Point(Math.round(left + tick.x), bottom - tall), new Size(px(1.), px(tall))),
                    tick.major ? color : color.opacity(0.55)));
            }
        }).absolute().inset0());
        // The names, each to the right of its mark (none before the ruler was drawn once: its width is not known yet)
        if (width > 0.) {
            for (tick in ticks(from, width, zoom, bpm, beats, room)) {
                if (tick.label == null) continue;
                final name = div().absolute().left(px(Math.round(tick.x) + 4.)).top(px(1.)).whitespaceNowrap().child(tick.label);
                if (nameGround != null) name.bg(nameGround);
                ruler.child(name);
            }
        }
        if (seek == null) return ruler;

        function seekTo(position:Point, window:Window, cx:App):Void {
            final bounds = state.bounds;
            if (bounds == null || !(zoom > 0.)) return;
            final time = from + ((position.x : Float) - (bounds.origin.x : Float)) / zoom;
            seek(time < 0. ? 0. : time, window, cx);
        }
        return ruler
            .onMouseDown(MouseButton.Left, (event, window, cx) -> {
                state.seeking = true;
                seekTo(event.position, window, cx);
            })
            .onMouseMove((event, window, cx) -> {
                if (state.seeking && event.pressedButton == MouseButton.Left) seekTo(event.position, window, cx);
                else state.seeking = false;
            })
            .onMouseUp(MouseButton.Left, (_, _, _) -> state.seeking = false)
            .onMouseUpOut(MouseButton.Left, (_, _, _) -> state.seeking = false);
    }

}

/** What a ruler keeps between two frames. */
private class RulerState {

    public var bounds:Null<Bounds> = null;

    public var seeking:Bool = false;

    public function new() {}

}
