// Ported from gpui-kit 0.8.1: crates/base/src/positioner.rs
// Original code Copyright 2024-2026 Longbridge, licensed under Apache-2.0.
// Modified: translated from Rust to Haxe for Ceramic. See NOTICE.md.
package glaze.kit.base;

import glaze.Anchor;
import glaze.AnyElement;
import glaze.App;
import glaze.Bounds;
import glaze.Decorations;
import glaze.Display;
import glaze.Edges;
import glaze.Element;
import glaze.GlobalElementId;
import glaze.HitboxBehavior;
import glaze.IntoElement;
import glaze.LayoutId;
import glaze.ParentElement;
import glaze.Point;
import glaze.Position;
import glaze.Size;
import glaze.Style;
import glaze.Window;
import glaze.kit.base.Geometry.Placement;
import glaze.util.MathUtil;

/**
 * Shared popup positioning.
 *
 * Every anchored surface in Base resolves its position here so that flipping,
 * alignment, and viewport clamping cannot drift apart between popups,
 * tooltips, and menus.
 */
enum abstract Align(Int) {

    /** Align with the trigger's leading edge. */
    var Start = 0;

    /** Center on the trigger (the default). */
    var Center = 1;

    /** Align with the trigger's trailing edge. */
    var End = 2;

}

/**
 * How a popup derives its position.
 */
enum PositionerStrategy {

    /**
     * Place `anchor`'s corner of the popup at `position`, then clamp into the
     * viewport. This reproduces GPUI's `anchored` corner behavior and does not
     * flip to the opposite side.
     */
    Corner(anchor:Anchor, position:Point);

    /**
     * Place the popup on `placement`'s side of the trigger, flipping to the
     * opposite side when it does not fit, then clamp into the viewport.
     */
    Side(triggerBounds:Bounds, placement:Null<Placement>, align:Align, offset:Float);

}

/**
 * The bounds a popup resolved to, and the side it ended up on.
 */
class ResolvedPosition {

    /** Final popup bounds in window coordinates. */
    public final bounds:Bounds;

    /**
     * The side the popup was placed on. `null` for corner positioning, which
     * has no notion of a side.
     */
    public final placement:Null<Placement>;

    public function new(bounds:Bounds, placement:Null<Placement>) {
        this.bounds = bounds;
        this.placement = placement;
    }

    public function equals(other:ResolvedPosition):Bool {
        return bounds.equals(other.bounds) && placement == other.placement;
    }

}

/**
 * A mutable cell holding a point (Rust `Rc<Cell<Point<Pixels>>>`).
 */
class PointCell {

    public var value:Point;

    public function new(value:Point) {
        this.value = value;
    }

}

/**
 * An unstyled element that positions its children as an anchored popup.
 *
 * This owns measurement, side selection, alignment, and viewport clamping. It
 * installs no presentation of its own and adds no wrapper element around its
 * children.
 */
class Positioner extends Element implements ParentElement {

    @:allow(glaze.kit.base)
    var strategy:PositionerStrategy;

    var cornerPosition:Null<PointCell> = null;

    /** Addition: the trigger a corner-anchored popup may go to the other side of (see `flipsAround`). */
    var flipTrigger:Null<glaze.kit.base.Popup.BoundsCell> = null;

    var flipOffset:Float = 0.;

    /** Addition: the side the popup is on since it opened, or null when no one keeps it. */
    var flipKept:Null<glaze.kit.base.Popup.FlipMemory> = null;

    var onPositionCallback:Null<(ResolvedPosition) -> Void> = null;

    var marginValue:Float = 4.;

    var occludeValue:Bool = false;

    /** Addition (KIT-096): whether the bands of the window (`ClearBands`) are kept clear. */
    var bandsKeptClear:Bool = false;

    final childElements:Array<AnyElement> = [];

    // Rust `PositionerState`
    final childLayoutIds:Array<LayoutId> = [];

    function new(strategy:PositionerStrategy) {
        this.strategy = strategy;
    }

    /**
     * Places the popup on a side of `triggerBounds`, flipping when needed.
     */
    public static function side(triggerBounds:Bounds):Positioner {
        return new Positioner(Side(triggerBounds, null, Center, 0.));
    }

    /**
     * Places `anchor`'s corner of the popup at `position`.
     *
     * This is the corner-anchoring path used by triggers that were written
     * against GPUI's `anchored` element. It clamps into the viewport without
     * changing the requested anchor.
     */
    public static function corner(anchor:Anchor, position:Point):Positioner {
        return new Positioner(Corner(anchor, position));
    }

    /**
     * Updates the requested corner position. It has no effect on a
     * side-positioned popup.
     */
    public function position(position:Point):Positioner {
        switch strategy {
            case Corner(anchor, _):
                strategy = Corner(anchor, position);
            case _:
        }
        return this;
    }

    /**
     * Sets the preferred side. Only meaningful for `Positioner.side`.
     */
    public function placement(placement:Placement):Positioner {
        switch strategy {
            case Side(triggerBounds, _, align, offset):
                strategy = Side(triggerBounds, placement, align, offset);
            case _:
        }
        return this;
    }

    /**
     * Sets the alignment along the chosen side. Only meaningful for
     * `Positioner.side`.
     */
    public function align(align:Align):Positioner {
        switch strategy {
            case Side(triggerBounds, placement, _, offset):
                strategy = Side(triggerBounds, placement, align, offset);
            case _:
        }
        return this;
    }

    /**
     * Sets the gap between the trigger and the popup. Only meaningful for
     * `Positioner.side`.
     */
    public function offset(offset:Float):Positioner {
        switch strategy {
            case Side(triggerBounds, placement, align, _):
                strategy = Side(triggerBounds, placement, align, offset);
            case _:
        }
        return this;
    }

    // Read after trigger prepaint so an open popup follows a moving trigger.
    @:allow(glaze.kit.base)
    function trackedCornerPosition(position:PointCell):Positioner {
        cornerPosition = position;
        return this;
    }

    /**
     * Addition: lets a corner-anchored popup that opens below (or above)
     * `trigger` go to its other side when it does not fit on the side asked
     * for, instead of being clamped over the trigger: a popup never covers
     * what it comes from while one of the two sides has room for it. It
     * keeps its horizontal anchor. `offset` is the gap kept from the trigger.
     *
     * `kept` remembers the side from a frame to the next: the popup then
     * stays on the side it is on while it fits there (see `flippedKeeping`).
     */
    @:allow(glaze.kit.base)
    function flipsAround(trigger:glaze.kit.base.Popup.BoundsCell, offset:Float, ?kept:glaze.kit.base.Popup.FlipMemory):Positioner {
        flipTrigger = trigger;
        flipOffset = offset;
        flipKept = kept;
        return this;
    }

    /**
     * Observe resolved geometry before children prepaint.
     */
    public function onPosition(callback:(ResolvedPosition) -> Void):Positioner {
        onPositionCallback = callback;
        return this;
    }

    /**
     * Blocks the mouse over the positioned popup.
     *
     * Off by default, because a tooltip that swallowed the pointer would
     * un-hover the very trigger keeping it open. An interactive surface (a
     * popover, a menu, a dropdown) wants it on: what the surface covers is
     * the surface's, not the panel underneath.
     */
    public function occlude():Positioner {
        occludeValue = true;
        return this;
    }

    /**
     * Addition (KIT-096): keeps the popup off the bands of its window
     * (`ClearBands`) when it can. Only meaningful for `Positioner.side`
     * placed above or below its trigger: the popup goes to the other side
     * when the side it would take covers a band and the other side does
     * not, or covers less. Off by default; tooltips turn it on.
     */
    public function clearOfBands():Positioner {
        bandsKeptClear = true;
        return this;
    }

    /**
     * Sets the minimum distance kept between the popup and the viewport edge.
     */
    public function margin(margin:Float):Positioner {
        marginValue = margin;
        return this;
    }

    public function extend(elements:Array<AnyElement>):Void {
        for (element in elements) {
            childElements.push(element);
        }
    }

    public function child(child:IntoElement):Positioner {
        if (child != null) childElements.push(child);
        return this;
    }

    public function children(children:Array<IntoElement>):Positioner {
        for (child in children) {
            if (child != null) childElements.push(child);
        }
        return this;
    }

    /**
     * The part of the window's viewport that is frame rather than content, per
     * side.
     *
     * A window drawn with client-side decorations pads its content by the client
     * inset to make room for a shadow, except along an edge that is tiled against
     * the screen. A server-decorated window has no frame of its own.
     */
    @:allow(tests)
    static function frameInsets(decorations:Decorations, clientInset:Float):Edges {
        return switch decorations {
            case Server: new Edges();
            case Client(tiling): new Edges(
                    tiling.top ? 0. : clientInset,
                    tiling.right ? 0. : clientInset,
                    tiling.bottom ? 0. : clientInset,
                    tiling.left ? 0. : clientInset
                );
        }
    }

    /**
     * Resolves the bounds of a popup of `popupSize`.
     *
     * Side placement picks the preferred side when the popup fits, otherwise the
     * opposite side, otherwise whichever side has more room. The result is always
     * clamped into the viewport, keeping `margin` from each edge.
     */
    @:allow(tests)
    static function resolve(strategy:PositionerStrategy, popupSize:Size, viewportSize:Size, margin:Edges, ?obstacle:Bounds, ?bands:Array<Bounds>):ResolvedPosition {
        final position = switch strategy {
            case Corner(anchor, position):
                new ResolvedPosition(clamp(Bounds.fromAnchorAndSize(anchor, position, popupSize), viewportSize, margin), null);
            case Side(triggerBounds, placement, align, offset):
                var placement = resolvePlacement(triggerBounds, popupSize, viewportSize, margin, placement);
                if (bands != null && bands.length > 0) {
                    placement = sideClearOfBands(triggerBounds, popupSize, viewportSize, margin, placement, align, offset, bands);
                }
                final origin = sideOrigin(triggerBounds, popupSize, placement, align, offset);
                new ResolvedPosition(clamp(new Bounds(origin, popupSize), viewportSize, margin), placement);
        }
        return obstacle != null ? avoid(position, strategy, obstacle, viewportSize, margin) : position;
    }

    /**
     * Moves a popup out of `obstacle`, a part of the window the system draws
     * over (`Window.systemControlsBounds`, at the top left): a popup above
     * its trigger goes below it, any other moves down, past the obstacle.
     * Not done in Rust, where the port's windows had no such part.
     */
    static function avoid(position:ResolvedPosition, strategy:PositionerStrategy, obstacle:Bounds, viewportSize:Size, margin:Edges):ResolvedPosition {
        final kept = obstacle.extend(margin);
        if (!position.bounds.intersects(kept)) return position;
        final size = position.bounds.size;
        switch strategy {
            case Side(triggerBounds, _, align, offset) if (position.placement == Placement.Top):
                final origin = sideOrigin(triggerBounds, size, Placement.Bottom, align, offset);
                final below = clamp(new Bounds(origin, size), viewportSize, margin);
                if (!below.intersects(kept)) return new ResolvedPosition(below, Placement.Bottom);
            case _:
        }
        final moved = new Bounds(new Point(position.bounds.origin.x, kept.bottom()), size);
        return new ResolvedPosition(moved, position.placement);
    }

    /**
     * Addition: the corner strategy of a popup below or above `trigger`,
     * moved to the other side of it when the popup does not fit on the side
     * asked for and fits on the other one, or has more room there.
     */
    @:allow(tests)
    static function flipped(strategy:PositionerStrategy, trigger:Bounds, offset:Float, popupSize:Size, viewportSize:Size, margin:Edges):PositionerStrategy {
        return flips(strategy, trigger, offset, popupSize, viewportSize, margin) ? otherSide(strategy, trigger, offset) : strategy;
    }

    /** Addition: whether `flipped` moves the popup to the other side of `trigger`. */
    static function flips(strategy:PositionerStrategy, trigger:Bounds, offset:Float, popupSize:Size, viewportSize:Size, margin:Edges):Bool {
        final bottomLimit = Math.max(viewportSize.height - margin.bottom, margin.top);
        final availableAbove = Math.max(trigger.top() - offset - margin.top, 0.);
        final availableBelow = Math.max(bottomLimit - trigger.bottom() - offset, 0.);
        final height:Float = popupSize.height;
        return switch strategy {
            case Corner(TopLeft | TopCenter | TopRight, _):
                height > availableBelow && (height <= availableAbove || availableAbove > availableBelow);
            case Corner(BottomLeft | BottomCenter | BottomRight, _):
                height > availableAbove && (height <= availableBelow || availableBelow > availableAbove);
            case _: false;
        }
    }

    /**
     * Addition: the corner strategy of a popup below `trigger` for one above
     * it, and the reverse, with the same horizontal anchor.
     */
    static function otherSide(strategy:PositionerStrategy, trigger:Bounds, offset:Float):PositionerStrategy {
        return switch strategy {
            case Corner(TopLeft, position): Corner(BottomLeft, new Point(position.x, trigger.top() - offset));
            case Corner(TopCenter, position): Corner(BottomCenter, new Point(position.x, trigger.top() - offset));
            case Corner(TopRight, position): Corner(BottomRight, new Point(position.x, trigger.top() - offset));
            case Corner(BottomLeft, position): Corner(TopLeft, new Point(position.x, trigger.bottom() + offset));
            case Corner(BottomCenter, position): Corner(TopCenter, new Point(position.x, trigger.bottom() + offset));
            case Corner(BottomRight, position): Corner(TopRight, new Point(position.x, trigger.bottom() + offset));
            case _: strategy;
        }
    }

    /**
     * Addition: `flipped`, for a popup that stays open while its size
     * changes. `kept` holds the side it is on: the popup is first tried
     * there, and goes to the other side only when it no longer fits where it
     * is and fits, or has more room, on the other one. A popup that went
     * above its trigger stays above it when its content gets shorter.
     */
    @:allow(tests)
    static function flippedKeeping(strategy:PositionerStrategy, kept:glaze.kit.base.Popup.FlipMemory, trigger:Bounds, offset:Float, popupSize:Size,
            viewportSize:Size, margin:Edges):PositionerStrategy {
        final from = kept.decided && kept.other ? otherSide(strategy, trigger, offset) : strategy;
        final moved = flips(from, trigger, offset, popupSize, viewportSize, margin);
        kept.other = kept.decided && kept.other ? !moved : moved;
        kept.decided = true;
        return moved ? otherSide(from, trigger, offset) : from;
    }

    static function resolvePlacement(triggerBounds:Bounds, popupSize:Size, viewportSize:Size, margin:Edges, preferred:Null<Placement>):Placement {
        final rightLimit = Math.max(viewportSize.width - margin.right, margin.left);
        final bottomLimit = Math.max(viewportSize.height - margin.bottom, margin.top);
        final availableLeft = Math.max(triggerBounds.left() - margin.left, 0.);
        final availableRight = Math.max(rightLimit - triggerBounds.right(), 0.);
        final availableAbove = Math.max(triggerBounds.top() - margin.top, 0.);
        final availableBelow = Math.max(bottomLimit - triggerBounds.bottom(), 0.);

        if (preferred == Placement.Right) {
            if (popupSize.width <= availableRight) return Placement.Right;
            if (popupSize.width <= availableLeft) return Placement.Left;
            if (availableRight >= availableLeft) return Placement.Right;
            return Placement.Left;
        }
        if (preferred == Placement.Left) {
            if (popupSize.width <= availableLeft) return Placement.Left;
            if (popupSize.width <= availableRight) return Placement.Right;
            if (availableLeft >= availableRight) return Placement.Left;
            return Placement.Right;
        }
        if (preferred == Placement.Bottom) {
            if (popupSize.height <= availableBelow) return Placement.Bottom;
            if (popupSize.height <= availableAbove) return Placement.Top;
            if (availableBelow >= availableAbove) return Placement.Bottom;
            return Placement.Top;
        }
        // Placement.Top or none
        if (popupSize.height <= availableAbove) return Placement.Top;
        if (popupSize.height <= availableBelow) return Placement.Bottom;
        if (availableBelow >= availableAbove) return Placement.Bottom;
        return Placement.Top;
    }

    /**
     * Addition (KIT-096): the side of a popup above or below its trigger
     * once the bands of the window are kept clear. `placement` is kept when
     * it covers no band; otherwise the other side is taken when the popup
     * fits there and covers less of the bands there. A band that holds the
     * centre of the trigger does not count.
     */
    static function sideClearOfBands(triggerBounds:Bounds, popupSize:Size, viewportSize:Size, margin:Edges, placement:Placement, align:Align, offset:Float,
            bands:Array<Bounds>):Placement {
        if (placement != Placement.Top && placement != Placement.Bottom) return placement;
        final here = bandsCovered(triggerBounds, popupSize, viewportSize, margin, placement, align, offset, bands);
        if (here == 0.) return placement;
        final other = placement == Placement.Top ? Placement.Bottom : Placement.Top;
        final available = other == Placement.Top
            ? triggerBounds.top() - margin.top
            : Math.max(viewportSize.height - margin.bottom, margin.top) - triggerBounds.bottom();
        if (popupSize.height + offset > available) return placement;
        final there = bandsCovered(triggerBounds, popupSize, viewportSize, margin, other, align, offset, bands);
        return there < here ? other : placement;
    }

    /** Addition (KIT-096): how much of the bands a popup on `placement` covers, in square pixels. */
    static function bandsCovered(triggerBounds:Bounds, popupSize:Size, viewportSize:Size, margin:Edges, placement:Placement, align:Align, offset:Float,
            bands:Array<Bounds>):Float {
        final popup = clamp(new Bounds(sideOrigin(triggerBounds, popupSize, placement, align, offset), popupSize), viewportSize, margin);
        final trigger = triggerBounds.center();
        var covered = 0.;
        for (band in bands) {
            if (band.contains(trigger) || !band.intersects(popup)) continue;
            final common = band.intersect(popup);
            covered += common.size.width * common.size.height;
        }
        return covered;
    }

    static function sideOrigin(triggerBounds:Bounds, popupSize:Size, placement:Placement, align:Align, offset:Float):Point {
        final alignedX = switch align {
            case Start: triggerBounds.left();
            case Center: triggerBounds.center().x - popupSize.width / 2;
            case End: triggerBounds.right() - popupSize.width;
        };
        final alignedY = switch align {
            case Start: triggerBounds.top();
            case Center: triggerBounds.center().y - popupSize.height / 2;
            case End: triggerBounds.bottom() - popupSize.height;
        };

        return switch placement {
            case Top: new Point(alignedX, triggerBounds.top() - popupSize.height - offset);
            case Bottom: new Point(alignedX, triggerBounds.bottom() + offset);
            case Left: new Point(triggerBounds.left() - popupSize.width - offset, alignedY);
            case Right: new Point(triggerBounds.right() + offset, alignedY);
        }
    }

    static function clamp(bounds:Bounds, viewportSize:Size, margin:Edges):Bounds {
        final rightLimit = Math.max(viewportSize.width - margin.right, margin.left);
        final bottomLimit = Math.max(viewportSize.height - margin.bottom, margin.top);

        var x = bounds.origin.x;
        var y = bounds.origin.y;
        final width = bounds.size.width;
        final height = bounds.size.height;
        if (x + width > rightLimit) {
            x -= x + width - rightLimit;
        }
        if (x < margin.left) {
            x = margin.left;
        }
        if (y + height > bottomLimit) {
            y -= y + height - bottomLimit;
        }
        if (y < margin.top) {
            y = margin.top;
        }

        return new Bounds(new Point(x, y), bounds.size);
    }

    public function requestLayout(id:Null<GlobalElementId>, window:Window, cx:App):LayoutId {
        childLayoutIds.resize(0);
        for (child in childElements) {
            childLayoutIds.push(child.requestLayout(window, cx));
        }
        final style = new Style();
        style.position = Position.Absolute;
        style.display = Display.Flex;
        return window.requestLayout(style, childLayoutIds, cx);
    }

    public function prepaint(id:Null<GlobalElementId>, bounds:Bounds, window:Window, cx:App):Void {
        if (childLayoutIds.length == 0) {
            return;
        }

        var childMin = new Point(PIXELS_MAX, PIXELS_MAX);
        var childMax = new Point(0, 0);
        for (childLayoutId in childLayoutIds) {
            final childBounds = window.layoutBounds(childLayoutId);
            childMin = childMin.min(childBounds.origin);
            childMax = childMax.max(childBounds.bottomRight());
        }

        final popupSize = new Size(childMax.x - childMin.x, childMax.y - childMin.y);
        // Rust reads `window.window_decorations()` and `window.client_inset()`:
        // the port's windows have no client side decorations (server, no inset).
        final frame = frameInsets(Decorations.Server, 0.);
        var strategy = this.strategy;
        if (cornerPosition != null) {
            switch strategy {
                case Corner(anchor, _):
                    strategy = Corner(anchor, cornerPosition.value);
                case _:
            }
        }
        final margin = marginValue;
        if (flipTrigger != null) {
            final insets = frame.map(inset -> inset + margin);
            strategy = flipKept != null
                ? flippedKeeping(strategy, flipKept, flipTrigger.value, flipOffset, popupSize, window.viewportSize(), insets)
                : flipped(strategy, flipTrigger.value, flipOffset, popupSize, window.viewportSize(), insets);
        }
        final bands = bandsKeptClear ? ClearBands.of(window) : null;
        final position = resolve(strategy, popupSize, window.viewportSize(), frame.map(inset -> inset + margin), window.systemControlsBounds(), bands);
        if (onPositionCallback != null) {
            onPositionCallback(position);
        }
        // Ahead of the children so it blocks what is behind the popup without
        // blocking the popup's own content.
        if (occludeValue) {
            window.insertHitbox(position.bounds, HitboxBehavior.BlockMouse);
        }

        final offset = new Point(MathUtil.round(position.bounds.origin.x - bounds.origin.x), MathUtil.round(position.bounds.origin.y - bounds.origin.y));

        window.withElementOffset(offset, window -> {
            for (child in childElements) {
                child.prepaint(window, cx);
            }
            return null;
        });
    }

    public function paint(id:Null<GlobalElementId>, bounds:Bounds, window:Window, cx:App):Void {
        for (child in childElements) {
            child.paint(window, cx);
        }
    }

    /** Rust `Pixels::MAX` (`f32::MAX`). */
    static inline final PIXELS_MAX:Float = 3.4028234663852886e38;

}
