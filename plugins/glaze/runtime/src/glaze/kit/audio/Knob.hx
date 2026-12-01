// New code for the Haxe port of gpui-kit (no Rust origin). See NOTICE.md.
package glaze.kit.audio;

import glaze.App;
import glaze.Bounds;
import glaze.Component;
import glaze.Context;
import glaze.CursorStyle;
import glaze.DragMoveEvent;
import glaze.ElementId;
import glaze.ElementIdArg;
import glaze.Hsla;
import glaze.IntoElement;
import glaze.IntoHsla;
import glaze.Model;
import glaze.MouseButton;
import glaze.PathBuilder;
import glaze.Point;
import glaze.Render;
import glaze.StyleRefinement;
import glaze.Styled;
import glaze.Window;
import glaze.kit.Sizable;
import glaze.kit.Size;
import glaze.kit.Size.IntoSize;
import glaze.kit.theme.Theme;

import glaze.Prelude.*;

using glaze.kit.base.StyledExt;

/** The drag value of a knob. */
private class DragKnob {

    public final id:ElementId;

    public function new(id:ElementId) {
        this.id = id;
    }

}

/** The (empty) view of a knob drag: the knob itself shows the drag. */
private class EmptyKnobView extends Model implements Render {

    public function new() {
        super();
    }

    public function render(window:Window, cx:Context<Dynamic>):IntoElement {
        return new glaze.Empty();
    }

}

/** A turn in progress, kept as long as the knob is rendered. */
private class KnobGesture {

    public var active:Bool = false;

    /** Where the pointer was last, vertically. */
    public var pointerY:Float = 0.;

    /** The value the gesture has reached, before it is rounded to the step. */
    public var value:Float = 0.;

    public function new() {}

}

/**
 * A rotary knob for a value between two bounds, as on a mixing desk: an
 * arc filled up to the value, and a mark that points at it.
 *
 * It is turned by dragging up and down, not around: the whole range is
 * `travel` pixels (150 by default), and ten times as much while Shift is
 * held. A double click gives back the default value, when there is one.
 * With `bipolar` the arc is filled from the middle of the range, for a
 * value that goes both ways (a pan).
 *
 * Like a `Slider`, the value is the caller's: `onChange` at each move,
 * `onRelease` once when the pointer is released.
 *
 * ```haxe
 * Knob.component('cutoff').range(20, 20000).value(filter.cutoff)
 *     .onChange((value, _, _) -> filter.cutoff = value)
 * ```
 */
class Knob extends Component implements Styled implements Sizable {

    /** Where the arc starts and how far it goes, in degrees clockwise from the right: a gap at the bottom. */
    public static inline final ARC_START:Float = 135.;

    public static inline final ARC_SWEEP:Float = 270.;

    final id:ElementId;

    final knobStyle:StyleRefinement = new StyleRefinement();

    @prop var value:Float = 0.;

    @prop var min:Float = 0.;

    @prop var max:Float = 1.;

    /** The values a turn stops on: multiples of the step. 0: any value. */
    @prop var step:Float = 0.;

    /** The value a double click gives back. NaN: a double click does nothing. */
    @prop var defaultValue:Float = Math.NaN;

    /** The arc is filled from the middle of the range. */
    @prop var bipolar:Bool = false;

    /** The pixels of a drag over the whole range. */
    @prop var travel:Float = 150.;

    @prop var disabled:Bool = false;

    @prop var onChange:Null<(Float, Window, App) -> Void> = null;

    @prop var onRelease:Null<(Float, Window, App) -> Void> = null;

    var arcColor:Null<Hsla> = null;

    var sizeValue:Size = Medium;

    public function new(id:ElementIdArg) {
        super();
        this.id = id;
    }

    public inline function style():StyleRefinement {
        return knobStyle;
    }

    public function range(min:Float, max:Float):Knob {
        this.min = min;
        this.max = max;
        return this;
    }

    /** The color of the filled arc, instead of the primary color of the theme. */
    public function color(color:IntoHsla):Knob {
        arcColor = color;
        return this;
    }

    public function withSize(size:IntoSize):Knob {
        this.sizeValue = size;
        return this;
    }

    public function setSize(size:Size):Void {
        this.sizeValue = size;
    }

    /** A value kept in its range and rounded to the step. */
    public static function settled(value:Float, min:Float, max:Float, step:Float):Float {
        if (step > 0.) {
            value = min + Math.round((value - min) / step) * step;
            // Without the noise of the multiplication (0.1 * 3)
            value = Math.round(value * 1e6) / 1e6;
        }
        return value < min ? min : (value > max ? max : value);
    }

    /** The share of the range a value is at, from 0 to 1. */
    public static function shareOf(value:Float, min:Float, max:Float):Float {
        if (!(max > min)) return 0.;
        final share = (value - min) / (max - min);
        return share < 0. ? 0. : (share > 1. ? 1. : share);
    }

    /** The direction the mark points to for a share of the range, in degrees clockwise from the right. */
    public static function angleOf(share:Float):Float {
        return ARC_START + ARC_SWEEP * share;
    }

    /** An arc of a circle as a path, from an angle to another (degrees, clockwise from the right). */
    static function arc(center:Point, radius:Float, from:Float, to:Float, width:Float):Null<glaze.Path> {
        if (Math.abs(to - from) < 0.5) return null;
        final line = PathBuilder.stroke(px(width));
        // Short straight pieces: an arc drawn this way has the same thickness all along
        final pieces = Std.int(Math.max(2, Math.ceil(Math.abs(to - from) / 6.)));
        for (i in 0...pieces + 1) {
            final angle = (from + (to - from) * i / pieces) * Math.PI / 180.;
            final point = new Point((center.x : Float) + Math.cos(angle) * radius, (center.y : Float) + Math.sin(angle) * radius);
            if (i == 0) line.moveTo(point);
            else line.lineTo(point);
        }
        return try line.build() catch (e:haxe.Exception) null;
    }

    public function render(window:Window, cx:App):IntoElement {
        final theme = Theme.global(cx);
        final diameter:Float = switch sizeValue {
            case XSmall: 20.;
            case Small: 24.;
            case Medium: 32.;
            case Large: 44.;
            case Size(value): value;
        }
        final low = min;
        final high = max;
        final shown = value;
        final stepped = step;
        final byDefault = defaultValue;
        final fromMiddle = bipolar;
        final pixels = travel > 0. ? travel : 150.;
        final color:Hsla = arcColor != null ? arcColor : theme.primary;
        final track = theme.border;
        final mark = theme.foreground;
        final knobId = id;
        final gesture:KnobGesture = window.useKeyedState(ElementId.NamedChild(knobId, 'knob-gesture'), cx, _ -> new KnobGesture()).read(cx).value;
        final change = onChange;
        final release = onRelease;

        final knob = div().id(knobId).relative().flexShrink0().w(px(diameter)).h(px(diameter)).refineStyle(knobStyle)
            .child(canvas((_, _, _) -> null, (bounds:Bounds, _, window:Window, _) -> {
                final center = bounds.center();
                final thick = diameter >= 30. ? 3. : 2.;
                final radius = (bounds.size.width : Float) / 2. - thick / 2. - 0.5;
                final share = shareOf(shown, low, high);
                final whole = arc(center, radius, ARC_START, ARC_START + ARC_SWEEP, thick);
                if (whole != null) window.paintPath(whole, track);
                final from = fromMiddle ? angleOf(0.5) : ARC_START;
                final filled = arc(center, radius, Math.min(from, angleOf(share)), Math.max(from, angleOf(share)), thick);
                if (filled != null) window.paintPath(filled, color);
                // The mark: from near the center to under the arc
                final angle = angleOf(share) * Math.PI / 180.;
                final needle = PathBuilder.stroke(px(1.5));
                needle.moveTo(new Point((center.x : Float) + Math.cos(angle) * radius * 0.3, (center.y : Float) + Math.sin(angle) * radius * 0.3));
                needle.lineTo(new Point((center.x : Float) + Math.cos(angle) * (radius - thick), (center.y : Float) + Math.sin(angle) * (radius - thick)));
                final path = try needle.build() catch (e:haxe.Exception) null;
                if (path != null) window.paintPath(path, mark);
            }).absolute().inset0());
        if (disabled) return knob.opacity(0.5);

        function turnTo(position:Point, fine:Bool, window:Window, cx:App):Void {
            if (!gesture.active) {
                gesture.active = true;
                gesture.value = shown;
            }
            else {
                // Up is more
                final moved = gesture.pointerY - (position.y : Float);
                gesture.value += moved * (high - low) / (pixels * (fine ? 10. : 1.));
                if (gesture.value < low) gesture.value = low;
                if (gesture.value > high) gesture.value = high;
                if (change != null) change(settled(gesture.value, low, high, stepped), window, cx);
            }
            gesture.pointerY = position.y;
        }
        function end(window:Window, cx:App):Void {
            if (!gesture.active) return;
            gesture.active = false;
            if (release != null) release(settled(gesture.value, low, high, stepped), window, cx);
        }
        return knob
            .cursor(CursorStyle.ResizeUpDown)
            .onMouseDown(MouseButton.Left, (event, window, cx) -> {
                cx.stopPropagation();
                if (event.clickCount >= 2 && !Math.isNaN(byDefault)) {
                    final back = settled(byDefault, low, high, stepped);
                    gesture.active = false;
                    if (change != null) change(back, window, cx);
                    if (release != null) release(back, window, cx);
                    return;
                }
                turnTo(event.position, event.modifiers.shift, window, cx);
            })
            .onDrag(new DragKnob(knobId), (_, _, _, cx) -> {
                cx.stopPropagation();
                return cx.newEntity((_:Context<EmptyKnobView>) -> new EmptyKnobView());
            })
            .onDragMove(DragKnob, (event:DragMoveEvent<DragKnob>, window, cx) -> {
                if (!Type.enumEq(event.drag(cx).id, knobId)) return;
                turnTo(event.event.position, event.event.modifiers.shift, window, cx);
            })
            .onMouseUp(MouseButton.Left, (_, window, cx) -> end(window, cx))
            .onMouseUpOut(MouseButton.Left, (_, window, cx) -> end(window, cx));
    }

}
