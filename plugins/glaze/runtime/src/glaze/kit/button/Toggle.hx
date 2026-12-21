// Ported from gpui-kit 0.8.1: crates/component/src/button/toggle.rs
// Original code Copyright 2024-2026 Longbridge, licensed under Apache-2.0.
// Modified: translated from Rust to Haxe for Ceramic. See NOTICE.md.
package glaze.kit.button;

import glaze.AnyElement;
import glaze.App;
import glaze.kit.CheckedListener;
import glaze.kit.ValueListener;
import glaze.Axis;
import glaze.Component;
import glaze.ElementId;
import glaze.ElementIdArg;
import glaze.IntoElement;
import glaze.ParentElement;
import glaze.StyleRefinement;
import glaze.Styled;
import glaze.Window;
import glaze.kit.base.ComponentTraits;
import glaze.kit.Icon;
import glaze.kit.Sizable;
import glaze.kit.Size;
import glaze.kit.Size.IntoSize;
import glaze.kit.theme.Theme;

import glaze.Prelude.*;
import glaze.kit.base.Prelude.*;
import glaze.kit.tooltip.Tooltip.ComponentTooltip;

using glaze.kit.base.StyledExt;

/**
 * The variant of a `Toggle` (default `Ghost`).
 */
enum abstract ToggleVariant(Int) {
    var Ghost;
    var Outline;
}

/**
 * A toggle button: a controlled pressed state shown with the accent colors.
 *
 * The tooltip is a managed tooltip (`glaze.kit.tooltip`), also
 * announced as the accessibility label.
 */
class Toggle extends Component implements Styled implements ParentElement implements Sizable implements Disableable {

    final id:ElementId;

    @:allow(glaze.kit, tests)
    final toggleStyle:StyleRefinement = new StyleRefinement();

    /**
     * Set the checked state of the toggle, default: false
     */
    @:allow(glaze.kit, tests)
    @prop var checked:Bool = false;

    @:allow(glaze.kit, tests)
    var sizeValue:Size = Medium;

    @:allow(glaze.kit, tests)
    var variantValue:ToggleVariant = Ghost;

    @:allow(glaze.kit, tests)
    @prop var disabled:Bool = false;

    var borderCorners:Array<Bool> = [true, true, true, true];

    var borderEdges:Array<Bool> = [true, true, true, true];

    @:allow(glaze.kit, tests)
    final childElements:Array<AnyElement> = [];

    @:allow(glaze.kit, tests)
    var onClickHandler:Null<(Bool, Window, App) -> Void> = null;

    /**
     * Set tooltip text for the toggle.
     */
    @prop var tooltip:Null<String> = null;

    /** Addition (KIT-091): the look of the toggle under the pointer while it is not pressed, or null for the accent. */
    @:allow(glaze.kit, tests)
    var hoverLook:Null<(glaze.StyleBuilder) -> glaze.StyleBuilder> = null;

    /**
     * Overrides how long the pointer must rest before the tooltip shows, in seconds.
     */
    @prop var tooltipShowDelay:Null<Float> = null;

    /** Addition (KIT-093): the action whose key binding the tooltip shows at the right of its text, as `Button.tooltipWithAction` does. */
    @:allow(glaze.kit, tests)
    var tooltipActionValue:Null<{action:glaze.Action, context:Null<String>}> = null;

    /**
     * Addition (KIT-093): the tooltip `tooltip`, with the key binding of
     * `action` (looked up in `context`, a key context such as
     * `"Workspace"`, or among the bindings without one when null) at its
     * right, as `Button.tooltipWithAction` gives it.
     */
    public function tooltipWithAction(tooltip:String, action:glaze.Action, context:Null<String>):Toggle {
        this.tooltip = tooltip;
        tooltipActionValue = {action: action, context: context};
        return this;
    }

    /** Addition (KIT-102): a tooltip built by the app, in place of the text of `tooltip`. */
    @:allow(glaze.kit, tests)
    var tooltipBuilderValue:Null<(Window, App) -> glaze.AnyView> = null;

    /**
     * Addition (KIT-102): a tooltip built by the app (`Tooltip.element`, any
     * content), in place of the text of `tooltip`, shown as the text one is.
     */
    public function tooltipView(builder:(Window, App) -> glaze.AnyView):Toggle {
        tooltipBuilderValue = builder;
        return this;
    }

    /**
     * Create a new Toggle element.
     */
    public function new(id:ElementIdArg) {
        super();
        this.id = id;
    }

    public inline function style():StyleRefinement {
        return toggleStyle;
    }

    public function extend(elements:Array<AnyElement>):Void {
        for (element in elements) childElements.push(element);
    }

    public function child(child:IntoElement):Toggle {
        if (child != null) childElements.push(child);
        return this;
    }

    /**
     * Add a label to the toggle.
     */
    public function label(label:String):Toggle {
        childElements.push((label:IntoElement));
        return this;
    }

    /**
     * Add icon to the toggle.
     */
    public function icon(icon:IntoIcon):Toggle {
        childElements.push(((icon:Icon):IntoElement));
        return this;
    }

    /**
     * Set the callback to be called when the toggle is clicked, with the new
     * checked state of the toggle. Also written `onClick(checked -> ...)`
     * or `onClick(() -> ...)` (`CheckedListener`).
     */
    public function onClick(handler:CheckedListener):Toggle {
        onClickHandler = handler;
        return this;
    }

    /**
     * Addition (KIT-091): the look of the toggle under the pointer while it is not pressed, in place
     * of the accent ground of the theme (an app whose pressed toggles are on that same ground can
     * keep the two apart). Null (the default) keeps the accent.
     */
    public function hover(f:Null<(glaze.StyleBuilder) -> glaze.StyleBuilder>):Toggle {
        hoverLook = f;
        return this;
    }

    @:allow(glaze.kit, tests)
    function withBorderCorners(topLeft:Bool, topRight:Bool, bottomRight:Bool, bottomLeft:Bool):Toggle {
        borderCorners = [topLeft, topRight, bottomRight, bottomLeft];
        return this;
    }

    @:allow(glaze.kit, tests)
    function withBorderEdges(top:Bool, right:Bool, bottom:Bool, left:Bool):Toggle {
        borderEdges = [top, right, bottom, left];
        return this;
    }

    public function withVariant(variant:ToggleVariant):Toggle {
        variantValue = variant;
        return this;
    }

    /** Set the variant to ghost. */
    public inline function ghost():Toggle return withVariant(Ghost);

    /** Set the variant to outline. */
    public inline function outline():Toggle return withVariant(Outline);

    public function setDisabled(disabled:Bool):Void {
        this.disabled = disabled;
    }

    public function withSize(size:IntoSize):Toggle {
        this.sizeValue = size;
        return this;
    }

    public function render(window:Window, cx:App):IntoElement {
        final size = sizeValue;
        final theme = Theme.global(cx);
        final checked = this.checked;
        final disabled = this.disabled;
        final hoverable = !disabled && !checked;
        final rounding = theme.radius;
        final pressedBackground = theme.tokens.accent;
        final pressedForeground = theme.accentForeground;
        final instanceStyle = toggleStyle.clone();

        final toggle = glaze.kit.base.Toggle.component(id).pressed(checked).disabled(disabled);
        if (tooltip != null) toggle.accessibilityLabel(tooltip);
        final onClick = onClickHandler;
        if (onClick != null) {
            toggle.onChange((next, _, window, cx) -> onClick(next, window, cx));
        }
        toggle.flex().flexRow().lineHeight(glaze.Prelude.relative(1.25)).itemsCenter().justifyCenter();
        switch size {
            case XSmall: toggle.minW5().h5().px0p5().textXs();
            case Small: toggle.minW6().h6().px1().textSm();
            case Large: toggle.minW9().h9().px3().textBase();
            case _: toggle.minW8().h8().px2().textSm();
        }
        if (borderCorners[0]) toggle.roundedTl(rounding);
        if (borderCorners[1]) toggle.roundedTr(rounding);
        if (borderCorners[3]) toggle.roundedBl(rounding);
        if (borderCorners[2]) toggle.roundedBr(rounding);
        if (variantValue == Outline) {
            if (borderEdges[3]) toggle.borderL1();
            if (borderEdges[1]) toggle.borderR1();
            if (borderEdges[0]) toggle.borderT1();
            if (borderEdges[2]) toggle.borderB1();
            toggle.borderColor(theme.border).bg(theme.tokens.background.background);
        }
        if (hoverable) {
            final look = hoverLook;
            toggle.hover(look != null ? look : s -> s.bg(theme.tokens.accent.background).textColor(theme.accentForeground));
        }
        toggle.styles(styles -> styles.pressed(s -> s
            .bg(pressedBackground.background)
            .textColor(pressedForeground)
            .refineStyle(instanceStyle)));
        toggle.refineStyle(toggleStyle);
        toggle.extend(childElements);
        final tip = ComponentTooltip.of(tooltip, tooltipShowDelay);
        // KIT-093: the key of an action at the right of the text
        if (tooltip != null && tooltipActionValue != null) tip.text = {text: tooltip, action: tooltipActionValue};
        // KIT-102: a tooltip built by the app wins over the text
        if (tooltipBuilderValue != null) tip.builder = tooltipBuilderValue;
        return tip.apply(toggle, toggle.base);
    }

}

/**
 * A group of toggles.
 */
class ToggleGroup extends Component implements Styled implements Sizable implements Disableable {

    final id:ElementId;

    final groupStyle:StyleRefinement = new StyleRefinement();

    @:allow(glaze.kit, tests)
    var sizeValue:Size = Medium;

    @:allow(glaze.kit, tests)
    var variantValue:ToggleVariant = Ghost;

    @:allow(glaze.kit, tests)
    @prop var disabled:Bool = false;

    @:allow(glaze.kit, tests)
    var segmentedValue:Bool = false;

    @:allow(glaze.kit, tests)
    final items:Array<Toggle> = [];

    @:allow(glaze.kit, tests)
    @prop var onClick:Null<(Array<Bool>, Window, App) -> Void> = null;

    /**
     * Create a new ToggleGroup element.
     */
    public function new(id:ElementIdArg) {
        super();
        this.id = id;
    }

    public inline function style():StyleRefinement {
        return groupStyle;
    }

    /**
     * Add a child `Toggle` to the group.
     */
    public function child(toggle:Toggle):ToggleGroup {
        if (toggle != null) items.push(toggle);
        return this;
    }

    /**
     * Add multiple `Toggle`s to the group.
     */
    public function children(children:Array<Toggle>):ToggleGroup {
        for (child in children) if (child != null) items.push(child);
        return this;
    }

    /**
     * Set the callback to be called when the toggle group changes, with the
     * new check state of each `Toggle` in the group. Also written
     * `onClick(states -> ...)` or `onClick(() -> ...)` (`ValueListener`).
     */
    public function onClick(onClick:ValueListener<Array<Bool>>):ToggleGroup {
        this.onClick = onClick;
        return this;
    }

    /**
     * Render the group as a connected segmented control.
     *
     * This keeps the existing multi-toggle behavior, but removes the default
     * gap and joins adjacent item borders into a single segmented outline.
     */
    public function segmented():ToggleGroup {
        segmentedValue = true;
        return this;
    }

    public function withSize(size:IntoSize):ToggleGroup {
        this.sizeValue = size;
        return this;
    }

    public function withVariant(variant:ToggleVariant):ToggleGroup {
        variantValue = variant;
        return this;
    }

    public inline function ghost():ToggleGroup return withVariant(Ghost);

    public inline function outline():ToggleGroup return withVariant(Outline);

    public function setDisabled(disabled:Bool):Void {
        this.disabled = disabled;
    }

    public function render(window:Window, cx:App):IntoElement {
        final size = sizeValue;
        final disabled = this.disabled;
        final itemsLen = items.length;
        final checks = [for (item in items) item.checkedProp];
        final clickedIndex:Array<Null<Int>> = [null];

        final row = hFlex().itemsCenter();
        if (!segmentedValue) row.gap2();
        row.refineStyle(groupStyle);
        for (ix in 0...items.length) {
            final item = items[ix];
            if (!segmentedValue || itemsLen == 1) {
                // Unchanged
            } else if (ix == 0) {
                item.withBorderCorners(true, false, false, true).withBorderEdges(true, true, true, true);
            } else if (ix == itemsLen - 1) {
                item.withBorderCorners(false, true, true, false).withBorderEdges(true, true, true, false);
            } else {
                item.withBorderCorners(false, false, false, false).withBorderEdges(true, true, true, false);
            }
            final effectiveDisabled = disabled || item.disabledProp;
            item.disabled(effectiveDisabled)
                .withSize(size)
                .withVariant(variantValue)
                .onClick((_, _, cx) -> {
                    clickedIndex[0] = ix;
                    cx.propagate();
                });
            row.child(item);
        }

        final group = glaze.kit.base.ToggleGroup.component(id).axis(Axis.Horizontal).child(row);
        final onClick = this.onClick;
        if (!disabled && onClick != null) {
            group.onClick((_, window, cx) -> {
                final ix = clickedIndex[0];
                clickedIndex[0] = null;
                if (ix == null) return;
                final next = checks.copy();
                next[ix] = !next[ix];
                onClick(next, window, cx);
            });
        }
        return group;
    }

}
