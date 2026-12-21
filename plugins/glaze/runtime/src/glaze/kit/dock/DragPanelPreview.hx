// Ported from gpui-kit 0.8.1: crates/component/src/dock/tab_panel.rs
// Original code Copyright 2024-2026 Longbridge, licensed under Apache-2.0.
// Modified: translated from Rust to Haxe for Ceramic. See NOTICE.md.
package glaze.kit.dock;

import glaze.AnyElement;
import glaze.App;
import glaze.Context;
import glaze.IntoElement;
import glaze.Model;
import glaze.Render;
import glaze.Window;
import glaze.kit.base.dock.PanelId;
import glaze.kit.theme.Theme;

import glaze.Prelude.*;

/**
 * The preview that follows the cursor while a panel is dragged.
 *
 * `glaze.kit.base.dock.DragPanel` is the payload and draws nothing; this is the
 * appearance half.
 */
class DragPanelPreview extends Model implements Render {

    final panel:glaze.kit.base.dock.PanelView;

    /** The drag this preview follows and the area it started in, when the preview reports its end (KIT-064). */
    final drag:Null<glaze.kit.base.dock.DragPanel>;

    final area:Null<glaze.WeakEntity<glaze.kit.base.dock.DockArea>>;

    @:allow(glaze.kit.dock)
    function new(panel:glaze.kit.base.dock.PanelView, ?drag:glaze.kit.base.dock.DragPanel, ?area:glaze.WeakEntity<glaze.kit.base.dock.DockArea>) {
        super();
        this.panel = panel;
        this.drag = drag;
        this.area = area;
    }

    public function render(window:Window, cx:Context<Dynamic>):IntoElement {
        final theme = Theme.global(cx.app);
        // Modified for Glaze: the preview is opaque, with the outline and the shadow of a popup,
        // so that its title is not read through what is under it. It is dimmed over a group that
        // keeps the panel out, and written plain otherwise (KIT-101): the colour of an inactive
        // tab read as dimmed too.
        final refused = drag != null && drag.isRefused();
        return div()
            .id('drag-panel')
            .cursorGrab()
            .py1()
            .px3()
            .w24()
            .overflowHidden()
            .whitespaceNowrap()
            .rounded(theme.radius)
            .textColor(refused ? theme.mutedForeground.opacity(0.6) : theme.foreground)
            .bg(theme.popover)
            .shadow(glaze.kit.ThemeStyled.popoverShadow(glaze.kit.ThemeStyled.popoverRing(cx.app), 1., glaze.kit.ThemeStyled.popoverInk(cx.app)))
            .child(panelTitle(panel, window, cx.app))
            // Paints nothing: tells the area when the drag ends over no group (KIT-064)
            .when(drag != null && area != null, el -> el.child(new glaze.kit.base.dock.DragEndTracker(drag, area)));
    }

    /**
     * Panels already warned about. `panelTitle` sits on the render path, so
     * an unguarded warning would repeat at frame rate and bury the very
     * signal it exists to give. Keyed by panel so a second wrongly installed
     * panel is still named.
     */
    static final warnedUnwrapped:Map<Int, Bool> = new Map();

    /**
     * A panel's title, or its registered name when it reached base without
     * this crate's handle and so carries no presentation. See
     * `PanelHandle.of`.
     */
    @:allow(glaze.kit.dock)
    static function panelTitle(panel:glaze.kit.base.dock.PanelView, window:Window, cx:App):AnyElement {
        final handle = PanelHandle.of(panel);
        if (handle == null) {
            final name = panel.panelName(cx);
            warnUnwrappedOnce(panel.panelId(cx), name);
            return (name : IntoElement).intoAnyElement();
        }
        return handle.title(window, cx);
    }

    /**
     * Say once, per panel, that a panel reached the skin without its
     * presentation handle. Silent otherwise, and visual-only: the panel
     * docks, drags and persists, it just has no title.
     */
    static function warnUnwrappedOnce(panel:PanelId, name:String):Void {
        final key:Int = panel.asU64();
        if (warnedUnwrapped.exists(key)) return;
        warnedUnwrapped.set(key, true);
        ceramic.Shortcuts.log.warning('dock panel `$name` reached the skin without its presentation handle, so it '
            + 'draws its panel name instead of its title; install it with '
            + '`PanelHandle.panelHandle(..)` and `DockLayout.panelView` / `DockArea.addPanelView` rather than '
            + '`DockLayout.panel` / `DockArea.addPanel`');
    }

}
