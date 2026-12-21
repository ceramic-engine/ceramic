// Ported from gpui-kit 0.8.1: crates/component/src/tab/tab_bar.rs
// Original code Copyright 2024-2026 Longbridge, licensed under Apache-2.0.
// Modified: translated from Rust to Haxe for Ceramic. See NOTICE.md.
// Also modified during the initial port: deviation DEV-014 (no indicator under a disabled selected tab). See docs/DEVIATIONS.md.
// Additions without upstream equivalent (KIT-001, KIT-002 in docs/DEVIATIONS.md): `custom`, `labelMaxWidth`, `revealSelected`.
// KIT-033: `revealMode`. KIT-094: `rewindWhenAllFit`.
package glaze.kit.tab;

import glaze.Anchor;
import glaze.AnyElement;
import glaze.App;
import glaze.Bounds;
import glaze.ClickEvent;
import glaze.Component;
import glaze.Edges;
import glaze.ElementId;
import glaze.ElementIdArg;
import glaze.Entity;
import glaze.IntoBackground;
import glaze.IntoElement;
import glaze.Pixels;
import glaze.ScrollHandle;
import glaze.Window.StateModel;
import glaze.StyleRefinement;
import glaze.Styled;
import glaze.Window;
import glaze.kit.base.ScrollableMask;
import glaze.kit.base.motion.Motion;
import glaze.kit.base.motion.TransitionId;
import glaze.kit.I18n;
import glaze.kit.Icon;
import glaze.kit.Sizable;
import glaze.kit.Size;
import glaze.kit.button.Button;
import glaze.kit.menu.PopupMenu.PopupMenuItem;
import glaze.kit.tab.TabVariant.FolderTabConstants;
import glaze.kit.tab.TabVariant.FolderTabMetrics;
import glaze.kit.theme.Theme;

import glaze.Prelude.*;
import glaze.kit.base.Prelude.*;

using glaze.kit.base.ElementExt;
using glaze.kit.base.InteractiveElementExt;
using glaze.kit.base.StyledExt;
using glaze.kit.ThemeStyled;
using glaze.kit.menu.DropdownMenu;

/**
 * The measured bounds the sliding indicator is placed from (Rust
 * `Rc<RefCell<TabIndicatorBounds>>`: written in prepaint without notifying).
 */
private class TabIndicatorBounds {

    public var container:Bounds = new Bounds();

    public final tabs:Array<Bounds>;

    /**
     * Where the last render placed the indicator: its left edge from the
     * first tab's, and its width (zero before the tabs were measured).
     */
    public var placedLeft:Float = 0.;

    public var placedWidth:Float = 0.;

    public function new(numTabs:Int) {
        tabs = [for (_ in 0...numTabs) new Bounds()];
    }

    public function resize(numTabs:Int):Void {
        while (tabs.length > numTabs) tabs.pop();
        while (tabs.length < numTabs) tabs.push(new Bounds());
    }

}

/** The indicator animation parameters: `(to_left, to_width, epoch)`. */
private typedef AnimParams = {left:Float, width:Float, epoch:Int};

/**
 * A TabBar element that contains multiple `Tab` items.
 */
class TabBar extends Component implements Styled implements Sizable {

    final id:ElementIdArg;

    final idString:String;

    final base:glaze.kit.base.Tabs;

    final tabBarStyle:StyleRefinement = new StyleRefinement();

    /**
     * Track the scroll of the TabBar.
     *
     * Clicking a tab scrolls it into view along with part of the next tab,
     * but changing the selection, the tabs or the layout does not. Use the
     * tracked `ScrollHandle` to request an explicit reveal when needed.
     */
    @prop var trackScroll:Null<ScrollHandle> = null;

    @prop var prefix:Null<AnyElement> = null;

    @prop var suffix:Null<AnyElement> = null;

    final childTabs:Array<Tab> = [];

    @prop var lastEmptySpace:AnyElement;

    /** The caller set `lastEmptySpace` (KIT-011). */
    var lastEmptySpaceSet:Bool = false;

    /** Set the selected index of the TabBar. */
    @prop var selectedIndex:Null<Int> = null;

    var variant:TabVariant = TabVariant.defaultValue();

    var size:Size = Medium;

    /** Set whether to show the menu button when tabs overflow, default is false. */
    @prop var menu:Bool = false;

    /**
     * Set the maximum width of each tab. Labels longer than this width are
     * truncated with an ellipsis. Does not apply to icon-only tabs. The
     * overflow menu still shows the full label.
     */
    @prop var maxWidth:Null<Pixels> = null;

    /**
     * Set the maximum width of the label of each tab, leaving the tab's
     * prefix, suffix and paddings at their size (`maxWidth` caps the whole
     * tab). A tab's own `labelMaxWidth` wins. Does not apply to icon-only
     * tabs.
     */
    @prop var labelMaxWidth:Null<Pixels> = null;

    /**
     * Set whether the bar scrolls the selected tab into view when the
     * selected index changes without a click (by code: a file opened from a
     * tree, a tab restored), and on its first frame. Default false: only a
     * click reveals a tab.
     */
    @prop var revealSelected:Bool = false;

    /**
     * Set how a clicked tab, or a selected one with `revealSelected`, is
     * scrolled into view (addition, KIT-033). `Peek` by default, as in
     * gpui-kit: part of the neighbouring tabs stays visible, and the last
     * tab scrolls the strip to its end (`lastEmptySpace` included).
     * `Nearest` scrolls only when the tab itself is cut, by the least
     * distance that shows it whole.
     */
    @prop var revealMode:TabRevealMode = Peek;

    /**
     * Set whether a strip whose tabs all fit goes back to its start
     * (addition, KIT-094): after a tab is closed, the bar widened or a
     * reveal that showed the empty space after the last tab, no tab stays
     * cut while there is room for all of them. On by default; gpui-kit
     * leaves the strip where it was.
     */
    @prop var rewindWhenAllFit:Bool = true;

    var appearanceValue:Null<TabAppearance> = null;

    var onClickHandler:Null<(Int, Window, App) -> Void> = null;

    /** Create a new TabBar. */
    public function new(id:ElementIdArg) {
        super();
        this.id = id;
        this.idString = Std.string((id : ElementId));
        this.base = glaze.kit.base.Tabs.component(id).px(glaze.Prelude.px(-1.));
        this.lastEmptySpace = div().w3().intoAnyElement();
    }

    /** Set the Tab variant, all children will inherit the variant. */
    public function withVariant(variant:TabVariant):TabBar {
        this.variant = variant;
        return this;
    }

    public function pill():TabBar {
        variant = Pill;
        return this;
    }

    public function outline():TabBar {
        variant = Outline;
        return this;
    }

    /** Set the Tab variant to Segmented, all children will inherit the variant. */
    public function segmented():TabBar {
        variant = Segmented;
        return this;
    }

    public function underline():TabBar {
        variant = Underline;
        return this;
    }

    public function folder():TabBar {
        variant = Folder;
        return this;
    }

    /**
     * Set the Tab variant to `TabVariant.Custom`, all children will inherit
     * the variant, and `appearance` unless they have their own.
     */
    public function custom(?appearance:TabAppearance):TabBar {
        variant = Custom;
        if (appearance != null) appearanceValue = appearance;
        return this;
    }

    /** Set the prefix element of the TabBar */
    public function prefix(prefix:IntoElement):TabBar {
        this.prefix = prefix;
        return this;
    }

    /** Set the suffix element of the TabBar */
    public function suffix(suffix:IntoElement):TabBar {
        this.suffix = suffix;
        return this;
    }

    /** Add children of the TabBar, all children will inherit the variant. */
    public function children(children:Array<Tab>):TabBar {
        for (child in children) if (child != null) childTabs.push(child);
        return this;
    }

    /** Add child of the TabBar, tab will inherit the variant. */
    public function child(child:Tab):TabBar {
        if (child != null) childTabs.push(child);
        return this;
    }

    /**
     * Set the last empty space element of the TabBar, drawn after the last
     * tab inside the scrolling row. The default one (12px wide) is drawn
     * only next to a suffix or the menu button, as in gpui-kit; one set
     * here is always drawn (addition, KIT-011), so it can hold a button
     * that follows the last tab.
     */
    public function lastEmptySpace(lastEmptySpace:IntoElement):TabBar {
        this.lastEmptySpace = lastEmptySpace;
        lastEmptySpaceSet = true;
        return this;
    }

    /**
     * Sets the last empty space element with gpui-kit's rule: drawn only
     * next to a suffix or the menu button (the dock's tab groups).
     */
    @:allow(glaze.kit)
    function lastEmptySpaceNextToSuffix(lastEmptySpace:IntoElement):TabBar {
        this.lastEmptySpace = lastEmptySpace;
        return this;
    }

    /**
     * Set the on_click callback of the TabBar, the first parameter is the index of the clicked tab.
     *
     * When this is set, the children's on_click will be ignored.
     */
    public function onClick(onClick:(Int, Window, App) -> Void):TabBar {
        onClickHandler = onClick;
        return this;
    }

    public inline function style():StyleRefinement {
        return tabBarStyle;
    }

    public function withSize(size:IntoSize):TabBar {
        this.size = size;
        return this;
    }

    public function setSize(size:Size):Void {
        this.size = size;
    }

    /**
     * Render the sliding indicator element for animated tab switching.
     *
     * Returns the indicator element together with the current animation
     * `epoch`, which increments on every tab switch. Tabs key their own
     * transitions (e.g. text color fade) on this epoch so they restart in sync
     * with the indicator slide.
     */
    function renderIndicator(boundsRc:Null<TabIndicatorBounds>, window:Window, cx:App):Null<{element:AnyElement, epoch:Int}> {
        final hasIndicator = variant == Segmented || variant == Pill || variant == Underline;
        final numTabs = childTabs.length;
        final selectedIx = selectedIndex != null ? selectedIndex : 0x7FFFFFFF;

        if (!(hasIndicator && numTabs > 0 && selectedIx < numTabs)) {
            return null;
        }

        final prevKey = '$idString-tab-prev';
        final animKey = '$idString-tab-anim';
        final initKey = '$idString-tab-init';

        final prevSelected = window.useKeyedState(prevKey, cx, _ -> new KeyedCell(selectedIx)).read(cx).value;
        final animParams = window.useKeyedState(animKey, cx, _ -> new KeyedCell(({left: 0., width: 0., epoch: 0} : AnimParams))).read(cx).value;
        final initialized = window.useKeyedState(initKey, cx, _ -> new KeyedCell(false)).read(cx).value;

        // First frame: trigger re-render to capture bounds via on_prepaint
        if (!initialized.value) {
            initialized.value = true;
        }

        updateAnimParams(selectedIx, boundsRc, prevSelected, animParams, cx);

        final params = animParams.value;
        if (boundsRc != null) {
            boundsRc.placedLeft = params.left;
            boundsRc.placedWidth = params.width;
        }
        if (params.width <= 0.) {
            return null;
        }

        final theme = Theme.global(cx);
        // The springs hold the indicator's own position and velocity, so a tab
        // switched again mid-slide is redirected from where the indicator
        // actually is rather than restarted from the tab it left.
        final indicatorKey = '$idString-tab-indicator';
        final left = Motion.spring(TransitionId.named(indicatorKey, 'left'), params.left, theme.motionTokens().springMove, window, cx);
        final width = Motion.spring(TransitionId.named(indicatorKey, 'width'), params.width, theme.motionTokens().springMove, window, cx);

        final innerHeight = variant.innerHeight(size);
        final innerRadius = variant.innerRadius(size, cx);

        final indicator = div()
            .absolute()
            .top0()
            .bottom0()
            .left(glaze.Prelude.px(left))
            .w(glaze.Prelude.px(width));
        switch variant {
            case Segmented:
                indicator.flex().itemsCenter().child(div()
                    .wFull()
                    .h(innerHeight)
                    .bg(theme.tokens.background.background)
                    .rounded(innerRadius)
                    .shadow(ThemeStyled.raisedShadow()));
            case Pill:
                indicator.flex().itemsCenter().child(div()
                    .sizeFull()
                    .bg(theme.tokens.primary.background)
                    .rounded(theme.radiusFull()));
            case Underline:
                indicator.child(div()
                    .absolute()
                    .left0()
                    .right0()
                    .bottom0()
                    .h(glaze.Prelude.px(2.))
                    .bg(theme.tokens.primary.background));
            case _:
        }

        return {element: indicator.intoAnyElement(), epoch: params.epoch};
    }

    /** Update animation parameters based on current and previous selection. */
    function updateAnimParams(selectedIx:Int, boundsRc:Null<TabIndicatorBounds>, prevSelected:KeyedCell<Int>, animParams:KeyedCell<AnimParams>, cx:App):Void {
        if (boundsRc == null) {
            return;
        }
        final prevIx = prevSelected.value;
        final bounds = boundsRc;
        final container = bounds.container;

        if (container.size.width == 0.) {
            if (prevIx != selectedIx) {
                prevSelected.value = selectedIx;
            }
            return;
        }

        // The indicator is nested in the first tab wrapper, so its position is
        // relative to that wrapper rather than the scroll container.
        final firstTabOrigin = bounds.tabs.length > 0 ? bounds.tabs[0].origin.x : container.origin.x;

        if (prevIx != selectedIx) {
            if (selectedIx < bounds.tabs.length) {
                final toB = bounds.tabs[selectedIx];
                final left = f32(toB.origin.x - firstTabOrigin);
                final width = toB.size.width;
                // Only a switch away from a tab that still exists restarts the
                // tabs' own epoch-keyed transitions.
                var epoch = animParams.value.epoch;
                if (prevIx >= 0 && prevIx < bounds.tabs.length) {
                    epoch = epoch + 1;
                }
                animParams.value = {left: left, width: width, epoch: epoch};
            }
            prevSelected.value = selectedIx;
            return;
        }

        if (selectedIx < bounds.tabs.length) {
            final toB = bounds.tabs[selectedIx];
            final left = f32(toB.origin.x - firstTabOrigin);
            final width = toB.size.width;
            final params = animParams.value;

            if (left != params.left || width != params.width) {
                animParams.value = {left: left, width: width, epoch: params.epoch};
            }
        }
    }

    static inline function f32(value:Float):Float {
        return glaze.SpringMath.f32(value);
    }

    public function render(window:Window, cx:App):IntoElement {
        final theme = Theme.global(cx);
        final defaultGap:Float = switch size {
            case Small | XSmall: 8.;
            case Large: 16.;
            case _: 12.;
        }
        var bg:IntoBackground;
        var paddings:Edges;
        var gap:Float;
        switch variant {
            case Tab:
                bg = theme.tokens.tabBar.background;
                paddings = new Edges(0., 0., 0., 0.);
                gap = 0.;
            case Outline:
                bg = theme.transparent;
                paddings = new Edges(0., 0., 0., 0.);
                gap = defaultGap;
            case Pill:
                bg = theme.transparent;
                paddings = new Edges(0., 0., 0., 0.);
                gap = 4.;
            case Segmented:
                final paddingX:Float = switch size {
                    case XSmall: 2.;
                    case Small: 3.;
                    case _: 4.;
                }
                bg = theme.tokens.tabBarSegmented.background;
                paddings = new Edges(0., paddingX, 0., paddingX);
                gap = 2.;
            case Underline:
                // This gap is same as the tab inner_paddings
                gap = switch size {
                    case XSmall: 10.;
                    case Small: 12.;
                    case Large: 20.;
                    case _: 16.;
                }
                bg = theme.transparent;
                paddings = new Edges(0., 0., 0., 0.);
            case Folder:
                bg = theme.tokens.tabBar.background;
                paddings = new Edges(0., 0., 0., 0.);
                gap = @:privateAccess FolderTabConstants.FOLDER_TAB_GAP;
            case Custom:
                bg = theme.tokens.tabBar.background;
                paddings = new Edges(0., 0., 0., 0.);
                gap = appearanceValue != null ? appearanceValue.gapValue : 0.;
        }
        final overhang = variant.overhang(size, cx);
        // Inside the tabs rather than on the bar, so the bar's prefix and
        // suffix center on the full height like the tabs' content does.
        final tabsTopPadding:Float = variant == Folder ? new FolderTabMetrics(size, cx).topPadding : 0.;

        final hasIndicator = variant == Segmented || variant == Pill || variant == Underline;
        final numTabs = childTabs.length;

        // Bounds tracking for tab indicator animation, written in prepaint
        // without triggering re-renders.
        var boundsRc:Null<TabIndicatorBounds> = null;
        if (hasIndicator && numTabs > 0) {
            boundsRc = window.useKeyedState('$idString-tab-bounds', cx, _ -> new TabIndicatorBounds(numTabs)).read(cx).value;
            boundsRc.resize(numTabs);
        }

        // Without a tracked handle the bar still needs one to reveal a clicked tab.
        final scrollHandle = this.trackScroll != null ? this.trackScroll : window.useKeyedState('$idString-scroll', cx, _ -> new ScrollHandle()).read(cx).value;
        final reveal = new TabReveal(
            '$idString-reveal',
            window.useKeyedState('$idString-reveal', cx, _ -> new KeyedCell((null : Null<RevealTarget>))).read(cx).value,
            scrollHandle,
            window.currentView(),
            switch size {
                case XSmall | Small: 24.;
                case Large: 40.;
                case _: 32.;
            },
            numTabs,
            revealMode == Nearest,
            rewindWhenAllFit
        );
        if (revealSelected) {
            // A selection changed by code is revealed one frame later, when
            // the layout knows the tabs of this render (a tab added with the
            // change has no bounds yet).
            final pending = window.useKeyedState('$idString-reveal-selected', cx, _ -> new KeyedCell(({last: null, pending: null} : RevealSelected))).read(cx).value;
            final selected = this.selectedIndex;
            if (pending.value.pending != null) {
                final ix = pending.value.pending;
                pending.value = {last: pending.value.last, pending: null};
                if (ix < numTabs) reveal.reveal(ix, null);
            }
            if (selected != pending.value.last) {
                pending.value = {last: selected, pending: selected};
                if (selected != null) {
                    final view = window.currentView();
                    window.onNextFrame((_, cx) -> cx.notify(view));
                }
            }
        }
        reveal.advance(window, cx);
        // KIT-094: no tab cut while they all fit
        if (rewindWhenAllFit) reveal.rewindWhenAllFit();

        final paddingX = paddings.left;
        final indicator = renderIndicator(boundsRc, window, cx);
        final indicatorEpoch = indicator != null ? indicator.epoch : 0;
        var indicatorElement:Null<AnyElement> = indicator != null ? indicator.element : null;
        final indicatorReady = indicatorElement != null;
        // Deviation DEV-014: no sliding indicator under a disabled selected
        // tab, which paints its own dimmed selected style.
        if (this.selectedIndex != null && this.selectedIndex >= 0 && this.selectedIndex < childTabs.length
            && childTabs[this.selectedIndex].disabledProp) {
            indicatorElement = null;
        }

        final hasSuffixOrMenu = suffix != null || this.menu;
        final view = window.currentView();
        final itemMetas:Array<{label:Null<String>, icon:Null<Icon>, disabled:Bool, onClick:Null<(ClickEvent, Window, App) -> Void>}> = [];
        final selectedIndex = this.selectedIndex;
        final tabs = base;
        final renderedTabs:Array<AnyElement> = [];
        final maxWidth = this.maxWidth;
        // A hovered folder tab shows its fill and hides the separators beside
        // it, one of which belongs to its neighbor, so the bar tracks the hover.
        final hoveredTab:Null<Entity<StateModel<Null<Int>>>> = variant == Folder ? window.useKeyedState('$idString-tab-hovered', cx, _ -> (null : Null<Int>)) : null;
        final hoveredIx:Null<Int> = hoveredTab != null ? hoveredTab.read(cx).value : null;
        final hasShape = (ix:Int) -> selectedIndex == ix || hoveredIx == ix;

        for (ix in 0...childTabs.length) {
            final child = childTabs[ix];
            itemMetas.push({label: child.labelProp, icon: child.iconProp, disabled: child.disabledProp, onClick: null});
            final tabBarPrefix = child.tabBarPrefixValue != null ? child.tabBarPrefixValue : true;
            final tab = child
                .withIx(ix)
                .tabBarPrefix(tabBarPrefix)
                .maxWidth(maxWidth)
                .withVariant(variant)
                .withSize(size);
            if (tab.appearanceValue == null) tab.appearanceValue = appearanceValue;
            if (tab.labelMaxWidthValue == null) tab.labelMaxWidthValue = labelMaxWidth;
            tab.indicatorActive = hasIndicator;
            tab.indicatorReady = indicatorReady;
            tab.indicatorEpoch = indicatorEpoch;
            tab.hovered = hoveredIx == ix;
            tab.separator = variant == Folder && ix + 1 < numTabs && !hasShape(ix) && !hasShape(ix + 1);
            final disabled = tab.disabledProp;
            if (selectedIndex != null) {
                tab.selected(selectedIndex == ix);
            }
            // The bar's callback replaces the tab's own.
            final barOnClick = onClickHandler;
            final onClick:Null<(ClickEvent, Window, App) -> Void> = barOnClick != null ? (_, window, cx) -> barOnClick(ix, window, cx) : tab.onClickHandler;
            tab.onClickHandler = onClick != null ? (event, window, cx) -> {
                reveal.reveal(ix, cx);
                onClick(event, window, cx);
            } : null;
            // The overflow menu item runs the same handler as the visible tab:
            // the bar's callback when set, otherwise the tab's own.
            itemMetas[itemMetas.length - 1].onClick = tab.onClickHandler;
            // The wrapper below is the flex item the bar lays out, so a tab's
            // own `flex_grow` / `flex_basis` (e.g. `flex_1()`) must size it.
            final flexGrow = tab.style().flexGrow;
            final flexBasis = tab.style().flexBasis;

            if (boundsRc != null) {
                final rc = boundsRc;
                final selected = selectedIndex == ix;
                // `tabs-inner` is tracked by `ScrollHandle`, which indexes its
                // direct children. Keep the indicator inside the first tab so
                // only logical tabs occupy those indices.
                final wrapper = div().flexShrink0();
                wrapper.style().flexGrow = flexGrow;
                wrapper.style().flexBasis = flexBasis;
                wrapper.onPrepaint((bounds, window, _) -> {
                    final measured = rc;
                    if (ix < measured.tabs.length) {
                        measured.tabs[ix] = bounds;
                    }
                    // Render places the indicator from the bounds an
                    // earlier frame measured, and a view that nothing
                    // changed may not render again. When the selected tab
                    // is measured elsewhere than its indicator (on the
                    // bar's first frame above all), render the view again
                    // on the next frame. Not while the bar has no width:
                    // render leaves the indicator where it was then.
                    if (selected && measured.container.size.width > 0.) {
                        final first = measured.tabs.length > 0 ? measured.tabs[0].origin.x : bounds.origin.x;
                        if (f32(bounds.origin.x - first) != measured.placedLeft || bounds.size.width != measured.placedWidth) {
                            window.onNextFrame((_, cx) -> cx.notify(view));
                        }
                    }
                });
                wrapper.relative();
                if (ix == 0 && indicatorElement != null) {
                    wrapper.child(indicatorElement);
                    indicatorElement = null;
                }
                renderedTabs.push(wrapper.child(tab).intoAnyElement());
            } else if (hoveredTab != null) {
                final state = hoveredTab;
                final wrapper = div().id(ElementId.NamedInteger('folder-tab', ix)).flexShrink0();
                wrapper.style().flexGrow = flexGrow;
                wrapper.style().flexBasis = flexBasis;
                if (!disabled) {
                    wrapper.onHover((hovered, _, cx) -> {
                        state.update(cx, (state, cx) -> {
                            final next:Null<Int> = if (hovered) ix else if (state.value == ix) null else state.value;
                            if (next != state.value) {
                                state.value = next;
                                cx.notify();
                            }
                        });
                    });
                }
                renderedTabs.push(wrapper.child(tab).intoAnyElement());
            } else {
                renderedTabs.push((tab : IntoElement).intoAnyElement());
            }
        }

        tabs.group('tab-bar')
            .relative()
            .flex()
            .itemsCenter()
            .bg(bg)
            .textColor(theme.tabForeground);
        if (variant == Underline || variant == Tab || (variant == Custom && (appearanceValue == null || appearanceValue.bottomBorderValue))) {
            tabs.child(div()
                .id('border-b')
                .absolute()
                .left0()
                .bottom0()
                .sizeFull()
                .borderB1()
                .borderColor(theme.border));
        }
        tabs.rounded(variant.tabBarRadius(size, cx))
            .paddingsEdges(paddings)
            .refineStyle(tabBarStyle);
        if (prefix != null) tabs.child(prefix);

        final tabsInner = hFlex()
            .id('tabs-inner')
            // Fill the bar so tabs can grow into the free space;
            // as a scroll container it still shrinks below its content.
            .flex1()
            // Keep the scroll viewport inside the wrapper padding so
            // explicit reveals leave space at both ends of the bar.
            .relative()
            // Room for the end tabs' curves inside the viewport.
            .px(glaze.Prelude.px(overhang))
            .pt(glaze.Prelude.px(tabsTopPadding))
            .gap(glaze.Prelude.px(gap))
            .overflowXScroll()
            .lockScrollAxis()
            .trackScroll(scrollHandle)
            .children([for (tab in renderedTabs) (tab : IntoElement)]);
        if (hasSuffixOrMenu || lastEmptySpaceSet) tabsInner.child(lastEmptySpace);

        final tabsElement = hFlex()
            .id('tabs')
            .flex1()
            .minW0()
            .mx(glaze.Prelude.px(-paddingX))
            .px(glaze.Prelude.px(paddingX))
            .overflowXHidden();
        // `on_prepaint` adds a canvas child. Keep that helper on
        // the non-scrolling wrapper so it cannot shift tab indices.
        if (boundsRc != null) {
            final rc = boundsRc;
            tabsElement.onPrepaint((bounds, _, _) -> {
                rc.container = bounds;
            });
        }
        tabsElement.child(tabsInner)
            // Outside the tracked children so tab indices stay unchanged.
            .child(ScrollableMask.verticalWheel(scrollHandle));
        tabs.child(tabsElement);

        if (this.menu) {
            final metas = itemMetas;
            tabs.child(Button.component('more')
                .xsmall()
                .ghost()
                .dropdownCaret(true)
                .dropdownMenu((menu, _, _) -> {
                    var menu = menu.scrollable(true);
                    for (ix in 0...metas.length) {
                        final meta = metas[ix];
                        final item = if (meta.label != null) {
                            PopupMenuItem.create(meta.label);
                        } else if (meta.icon != null) {
                            final icon = meta.icon;
                            PopupMenuItem.element((_, _) -> icon);
                        } else {
                            PopupMenuItem.create(I18n.t('Dock.Unnamed'));
                        }
                        item.checked(selectedIndex == ix).disabled(meta.disabled);
                        final onClick = meta.onClick;
                        if (onClick != null) {
                            item.onClick((event, window, cx) -> onClick(event, window, cx));
                        }
                        menu = menu.item(item);
                    }
                    return menu;
                })
                .anchor(Anchor.TopRight));
        }
        if (suffix != null) tabs.child(suffix);
        return tabs;
    }

}

/** The selected index `revealSelected` last saw, and the one it has yet to reveal. */
private typedef RevealSelected = {
    last:Null<Int>,
    pending:Null<Int>,
};

/** The offset a reveal is travelling to, while one is. */
private typedef RevealTarget = {
    to:Float,
    /** The offset the previous frame set, `null` before the first frame. */
    last:Null<Float>,
};

/**
 * Scrolls a clicked tab into view, the way an `NSScrollView` reveals a
 * clicked row, and leaves part of the tab beyond it showing so the strip
 * visibly continues. Only a click starts this; selection, tab and layout
 * changes leave the offset where the user put it.
 */
private class TabReveal {

    final springId:String;

    /** The offset a reveal is travelling to, while one is. */
    final target:KeyedCell<Null<RevealTarget>>;

    final scrollHandle:ScrollHandle;

    final view:Int;

    /** How much of the neighbouring tab stays visible. */
    final peek:Float;

    final numTabs:Int;

    /** Only the tab itself is shown, and only when it is cut (KIT-033). */
    final nearest:Bool;

    /** A strip whose tabs all fit stays at its start (KIT-094). */
    final rewind:Bool;

    public function new(springId:String, target:KeyedCell<Null<RevealTarget>>, scrollHandle:ScrollHandle, view:Int, peek:Float, numTabs:Int, nearest:Bool, rewind:Bool) {
        this.springId = springId;
        this.target = target;
        this.scrollHandle = scrollHandle;
        this.view = view;
        this.peek = peek;
        this.numTabs = numTabs;
        this.nearest = nearest;
        this.rewind = rewind;
    }

    public function reveal(ix:Int, cx:Null<App>):Void {
        final to = offsetRevealing(ix);
        if (to == null) {
            return;
        }
        final running = target.value != null;
        if (!running && to == scrollHandle.offset().x) {
            return;
        }
        final current = target.value;
        // Retargeting keeps the spring's velocity.
        target.value = current != null ? {to: to, last: current.last} : {to: to, last: null};
        // Without a context the call comes from the render that steps the
        // reveal right after.
        if (cx != null) cx.notify(view);
    }

    /**
     * The horizontal offset that shows tab `ix` and `peek` of each neighbour,
     * moving as little as possible. The tab itself wins on a narrow bar.
     */
    function offsetRevealing(ix:Int):Null<Float> {
        final handle = scrollHandle;
        final viewport = handle.bounds();
        final tab = handle.boundsForItem(ix);
        if (tab == null) return null;
        // KIT-094: nothing to reveal in a strip whose tabs all fit
        if (rewind && allFit()) return 0.;
        final max = handle.maxOffset().x;
        // Child bounds are laid out unscrolled: content at x is on screen at
        // x + offset, so the visible content spans `viewport - offset`.
        final prev = ix > 0 ? handle.boundsForItem(ix - 1) : null;
        final wantLeft = prev != null ? Math.max(f32(prev.right() - peek), prev.left()) : viewport.left();
        final next = ix + 1 < numTabs ? handle.boundsForItem(ix + 1) : null;
        final wantRight = next != null ? Math.min(f32(next.left() + peek), next.right()) : f32(viewport.right() + max);

        var offset = handle.offset().x;
        function showLeft(left:Float):Void {
            if (left < f32(viewport.left() - offset)) {
                offset = f32(viewport.left() - left);
            }
        }
        function showRight(right:Float):Void {
            if (right > f32(viewport.right() - offset)) {
                offset = f32(viewport.right() - right);
            }
        }
        // Whichever is applied last wins: the neighbour the click heads
        // toward over the one behind it, and the tab over both. Addition
        // (KIT-033): `nearest` shows the tab alone, leaving the neighbours
        // and the end of the strip where they are.
        if (!nearest) {
            if (f32(tab.center().x + offset) > viewport.center().x) {
                showLeft(wantLeft);
                showRight(wantRight);
            } else {
                showRight(wantRight);
                showLeft(wantLeft);
            }
        }
        showRight(tab.right());
        showLeft(tab.left());
        return Math.max(Math.min(offset, 0.), -max);
    }

    /**
     * Addition (KIT-094): puts the strip back at its start when no reveal
     * is running and its tabs all fit in its view, as laid out by the last
     * frame. A strip that needs scrolling stays where it is.
     */
    public function rewindWhenAllFit():Void {
        if (target.value != null || numTabs == 0) return;
        final offset = scrollHandle.offset();
        if (offset.x == 0.) return;
        if (allFit()) scrollHandle.setOffset(point(0., offset.y));
    }

    /** Whether the last tab ends inside the view at offset 0, as the last frame laid them out. */
    function allFit():Bool {
        final last = numTabs > 0 ? scrollHandle.boundsForItem(numTabs - 1) : null;
        // Child bounds are laid out unscrolled: at offset 0 the view ends at its own right edge
        return last != null && last.right() <= scrollHandle.bounds().right() + 0.5;
    }

    /** Steps a running reveal by one frame. */
    public function advance(window:Window, cx:App):Void {
        final target = this.target.value;
        if (target == null) {
            return;
        }
        final offset = scrollHandle.offset();
        // A wheel or trackpad scroll since the last frame hands the strip back.
        if (target.last != null && target.last != offset.x) {
            this.target.value = null;
            return;
        }

        final policy = Theme.global(cx).motionTokens().springMove;
        if (target.last == null) {
            // Start from where the strip is, not where a previous reveal ended.
            Motion.spring(springId, offset.x, policy.withTravel(false), window, cx);
        }
        final x = Motion.spring(springId, target.to, policy, window, cx);
        scrollHandle.setOffset(point(x, offset.y));
        this.target.value = x != target.to ? {to: target.to, last: x} : null;
    }

    static inline function f32(value:Float):Float {
        return glaze.SpringMath.f32(value);
    }

}

/**
 * A keyed state written without notifying, like Rust's `entity.update(cx,
 * |v, _| ...)` without `cx.notify()`: the `StateModel` holding it never
 * changes, so writing its fields draws nothing again.
 */
private class KeyedCell<T> {

    public var value:T;

    public function new(value:T) {
        this.value = value;
    }

}

/**
 * How `TabBar` scrolls a tab into view (addition, KIT-033).
 */
enum abstract TabRevealMode(Int) {

    /** The tab and part of each neighbour; the last tab shows the end of the strip (gpui-kit). */
    var Peek = 0;

    /** Only when the tab is cut, by the least distance that shows it whole. */
    var Nearest = 1;

}
