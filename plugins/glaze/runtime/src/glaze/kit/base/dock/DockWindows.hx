// New code for the Haxe port of gpui-kit (no gpui-kit origin): a port addition
// to the dock of crates/base/src/dock (Longbridge, Apache-2.0), KIT-063 in
// docs/DEVIATIONS.md. See NOTICE.md.
package glaze.kit.base.dock;

import glaze.AnyView;
import glaze.App;
import glaze.Bounds;
import glaze.Context;
import glaze.Entity;
import glaze.IntoElement;
import glaze.Model;
import glaze.PlatformDisplay;
import glaze.Point;
import glaze.Render;
import glaze.Size;
import glaze.Subscription;
import glaze.WeakEntity;
import glaze.Window;
import glaze.kit.base.dock.DockWindowsOptions;
import glaze.kit.base.dock.DockWindowsState;

import glaze.Prelude.*;

/**
 * A family of dock areas: the main area of an application and the OS
 * windows its panels can go to, each with a dock area of its own (port
 * addition, KIT-063). gpui-kit has one area in one window.
 *
 * The family opens a window for a panel (`moveToNewWindow`), brings a panel
 * back (`moveToMainWindow`), moves one between windows (`moveToWindow`,
 * `movePanel`), closes a window its last panel left, and writes and reads
 * the whole (`dump`, `load`). A panel that changes windows is the same
 * `PanelView`: nothing is built again, and what it is told from then on
 * comes with its new window (see `DockArea.takePanelFrom`, KIT-062).
 *
 * The area of a window is a centre only, tabs and splits. What is drawn
 * around it, the title bar first, is the application's
 * (`DockWindowsOptions.buildRoot`), and so are the options of the OS window
 * (`DockWindowsOptions.windowOptions`).
 *
 * The moves are called from outside an update of the areas they touch: an
 * action, a menu, a callback of the application.
 */
class DockWindows extends Model {

    final mainValue:Entity<DockArea>;

    final mainWindowValue:Window;

    final options:DockWindowsOptions;

    final self:WeakEntity<DockWindows>;

    /** The windows of the family, in the order they were opened. */
    final members:Array<DockWindow> = [];

    /** Windows the family let go whose OS window is not gone yet. */
    final leaving:Array<DockWindow> = [];

    /** Where each panel that left the main area was in it, by the key of its id. */
    final origins:Map<Int, PanelOrigin> = new Map();

    /** The window that was active last, or null for the main one. */
    var activeMember:Null<DockWindow> = null;

    var serial:Int = 0;

    var closedSubscription:Null<Subscription> = null;

    var dragSubscription:Null<Subscription> = null;

    /**
     * `main` is the area of the main window of the application,
     * `mainWindow` the window it is drawn in. Create it with
     * `DockWindows.create`, or `DockSkin.dockWindows` for areas that draw
     * as the main one does.
     */
    public function new(main:Entity<DockArea>, mainWindow:Window, options:Null<DockWindowsOptions>, cx:Context<DockWindows>) {
        super();
        this.mainValue = main;
        this.mainWindowValue = mainWindow;
        this.options = options != null ? options : {};
        this.self = cx.weakEntity();

        final weak = self;
        cx.subscribe(main, DockEvent, (windows, _, event, cx) -> switch event {
            case LayoutChanged: cx.emit(DockWindowsEvent.LayoutChanged);
            case DragDrop(_, _):
        });
        cx.subscribe(main, PanelDragEnded, (windows, area, event, cx) ->
            cx.emit(DockWindowsEvent.DragEnded(event.panel(), area, windows.mainWindowValue, event.position())));
        cx.observeWindowActivation(mainWindow, (windows, window, cx) -> {
            if (window.isWindowActive()) windows.setActiveMember(null, cx);
        });
        final focus = mainWindow.newFocusListener((_, window, cx) -> {
            final live = weak.upgrade();
            if (live == null) return false;
            // (remembers the group the focus is in)
            (live : DockWindows).mainValue.read(cx).activePanel(window, cx);
            return true;
        });
        focus.activate();
        final focusSubscription = focus.subscription;
        closedSubscription = cx.app.onWindowClosed(cx -> weak.tryUpdate(cx, (windows, cx) -> windows.windowsClosed(cx)));
        // The tabs of the family go from window to window (KIT-066)
        join(main, mainWindow);
        dragSubscription = cx.app.onDragEnded((drag, cx) -> weak.tryUpdate(cx, (windows, cx) -> windows.dragEnded(drag, cx)));
        // The family does not outlive its main area
        cx.observeRelease(main, (windows, _, cx) -> {
            for (member in windows.members.copy()) windows.letGo(member, true, cx);
        });
        cx.onRelease((windows, cx) -> {
            focusSubscription.dispose();
            if (windows.closedSubscription != null) windows.closedSubscription.dispose();
            windows.closedSubscription = null;
            if (windows.dragSubscription != null) windows.dragSubscription.dispose();
            windows.dragSubscription = null;
            if (!(main : DockArea).destroyed) (main : DockArea).setFamily(null, null, false);
            for (member in windows.members.copy()) windows.letGo(member, true, null);
        });
    }

    public static function create(main:Entity<DockArea>, mainWindow:Window, options:Null<DockWindowsOptions>, cx:App):Entity<DockWindows> {
        return cx.newEntity((wcx:Context<DockWindows>) -> new DockWindows(main, mainWindow, options, wcx));
    }

/// The family

    public inline function mainArea():Entity<DockArea> {
        return mainValue;
    }

    public inline function mainWindow():Window {
        return mainWindowValue;
    }

    /** The windows of the family besides the main one, in the order they were opened. */
    public function windows():Array<DockWindow> {
        return members.copy();
    }

    /** Every area of the family, the main one first. */
    public function areas():Array<Entity<DockArea>> {
        final all = [mainValue];
        for (member in members) all.push(member.area);
        return all;
    }

    /** The window of the family that shows `area`, or null: the main window for the main area. */
    public function windowOfArea(area:Entity<DockArea>):Null<Window> {
        if (area.entityId() == mainValue.entityId()) return mainWindowValue;
        for (member in members) if (member.area.entityId() == area.entityId()) return member.window;
        return null;
    }

    /** The window of the family shown in `window`, or null: for the main window too. */
    public function dockWindowOf(window:Window):Null<DockWindow> {
        for (member in members) if (member.window == window) return member;
        return null;
    }

    /** The area that holds `panel`, or null when no area of the family does. */
    public function areaOf(panel:PanelId, cx:App):Null<Entity<DockArea>> {
        if (mainValue.read(cx).panel(panel) != null) return mainValue;
        final member = memberOf(panel, cx);
        return member != null ? member.area : null;
    }

    /** The window `panel` is shown in, or null when no area of the family holds it. */
    public function windowOf(panel:PanelId, cx:App):Null<Window> {
        final area = areaOf(panel, cx);
        return area != null ? windowOfArea(area) : null;
    }

    /** The window of the family, besides the main one, that holds `panel`, or null. */
    public function dockWindowOfPanel(panel:PanelId, cx:App):Null<DockWindow> {
        return memberOf(panel, cx);
    }

    /** The live view of a panel, whichever area of the family holds it. */
    public function panel(panel:PanelId, cx:App):Null<PanelView> {
        final area = areaOf(panel, cx);
        return area != null ? area.read(cx).panel(panel) : null;
    }

    /** Whether the family can open windows here. Where it cannot, `moveToNewWindow` does nothing and `load` puts every panel in the main area. */
    public function canOpenWindows(cx:App):Bool {
        return options.supported != null ? options.supported(cx) : cx.supportsNativeWindows();
    }

    /** Whether `moveToNewWindow` would do something for `panel`: not for one that is already alone in its window. */
    public function canMoveToNewWindow(panel:PanelId, cx:App):Bool {
        if (!canOpenWindows(cx)) return false;
        if (mainValue.read(cx).panel(panel) != null) return true;
        final member = memberOf(panel, cx);
        return member != null && member.area.read(cx).panelIds().length > 1;
    }

    /** Whether `panel` is in a window it can come back from. */
    public function canMoveToMainWindow(panel:PanelId, cx:App):Bool {
        return memberOf(panel, cx) != null;
    }

    function memberOf(panel:PanelId, cx:App):Null<DockWindow> {
        for (member in members) if (member.area.read(cx).panel(panel) != null) return member;
        return null;
    }

/// Moves

    /**
     * Open a window for `panel` and move it there, as its first tab.
     * `bounds` is where the content of the window goes on the desktop; the
     * system chooses when it is not given. Answers the window, or null when
     * nothing was opened: windows cannot be opened here, no area of the
     * family holds the panel. A panel that is already alone in its window
     * stays in it, moved to `bounds`.
     */
    public function moveToNewWindow(panel:PanelId, ?bounds:Bounds, cx:Context<DockWindows>):Null<DockWindow> {
        if (!canOpenWindows(cx.app)) return null;
        final source = areaOf(panel, cx.app);
        if (source == null) return null;
        final current = memberOf(panel, cx.app);
        if (current != null && current.area.read(cx.app).panelIds().length == 1) {
            if (bounds != null) current.window.setBounds(bounds);
            return current;
        }
        final view = source.read(cx.app).panel(panel);

        final member = openWindow(new DockWindowRequest(view, bounds, false), cx);
        if (member == null) return null;
        if (!transfer(panel, member.area, member.window, null, DockPlacement.Center, cx)) {
            letGo(member, true, cx);
            return null;
        }
        // A window opens with the focus in its panel
        view.focusHandle(cx.app).focus(member.window, cx.app);
        updateTitle(member, cx);
        cx.emit(DockWindowsEvent.WindowOpened(member));
        cx.emit(DockWindowsEvent.LayoutChanged);
        return member;
    }

    /**
     * Bring `panel` back from its window to the main area: into the group
     * it left, at the place it had, when that group is still there;
     * otherwise where `DockWindowsOptions.returnTarget` says, or in the
     * first group of the region it left, or of the centre. A window left
     * empty closes. Answers whether the panel moved.
     */
    public function moveToMainWindow(panel:PanelId, cx:Context<DockWindows>):Bool {
        final member = memberOf(panel, cx.app);
        if (member == null) return false;
        return returnToMain(member, panel, cx);
    }

    /**
     * Move `panel` to another window of the family: at `target`, a place
     * in the area of that window, or as a tab of its first group.
     */
    public function moveToWindow(panel:PanelId, window:DockWindow, ?target:InsertTarget, cx:Context<DockWindows>):Bool {
        if (!members.contains(window)) return false;
        return transfer(panel, window.area, window.window, target, DockPlacement.Center, cx);
    }

    /**
     * Move `panel` to `target`, a place in `area`, whichever areas of the
     * family the panel is in and goes to. The drop policy of `area` is
     * asked.
     */
    public function movePanel(panel:PanelId, area:Entity<DockArea>, target:InsertTarget, cx:Context<DockWindows>):Bool {
        final window = windowOfArea(area);
        if (window == null) return false;
        return transfer(panel, area, window, target, DockPlacement.Center, cx);
    }

    /**
     * Close `panel` in whichever area of the family holds it, whatever its
     * group allows (see `DockArea.closePanel`).
     */
    public function closePanel(panel:PanelId, cx:Context<DockWindows>):Void {
        final area = areaOf(panel, cx.app);
        final window = area != null ? windowOfArea(area) : null;
        if (area == null || window == null) return;
        area.update(cx, (area, acx) -> area.closePanel(panel, window, acx));
    }

    /**
     * Close a window of the family as the user would: its panels go back
     * to the main window or are closed, as `DockWindowsOptions.userClose`
     * says. Panels that are closed are asked for through the close handler
     * of the main area first. Answers whether the window closes.
     */
    public function closeWindow(window:DockWindow, cx:Context<DockWindows>):Bool {
        if (!members.contains(window)) return false;
        return window.window.requestClose();
    }

    /**
     * One move: out of the area that holds the panel, into `area`, at
     * `target` or in `placement`.
     */
    function transfer(panel:PanelId, area:Entity<DockArea>, window:Window, target:Null<InsertTarget>, placement:DockPlacement,
            cx:Context<DockWindows>):Bool {
        final source = areaOf(panel, cx.app);
        final sourceWindow = source != null ? windowOfArea(source) : null;
        if (source == null || sourceWindow == null) return false;
        final fromMain = source.entityId() == mainValue.entityId();
        final toMain = area.entityId() == mainValue.entityId();
        final origin = fromMain && !toMain ? originOf(panel, cx.app) : null;

        final moved = area.update(cx, (area, acx) -> target != null
            ? area.takePanelFrom(source, sourceWindow, panel, target, window, acx)
            : area.takePanelFromInto(source, sourceWindow, panel, placement, null, window, acx));
        if (!moved) return false;

        if (origin != null) origins.set(panel.asU64(), origin);
        if (toMain) origins.remove(panel.asU64());
        // The window the panel left may be empty now. Not left to the event
        // of its area, which comes later: a window that holds nothing is not
        // one of the family.
        final left = fromMain ? null : dockWindowOfArea(source);
        if (left != null && left.area.read(cx.app).panelIds().length == 0) letGo(left, true, cx);
        return true;
    }

    function dockWindowOfArea(area:Entity<DockArea>):Null<DockWindow> {
        for (member in members) if (member.area.entityId() == area.entityId()) return member;
        return null;
    }

    function originOf(panel:PanelId, cx:App):Null<PanelOrigin> {
        final main = mainValue.read(cx);
        final placement = main.placementOf(panel);
        final node = main.groupOf(panel);
        if (placement == null || node == null) return null;
        final tree = main.layout(placement);
        final found = tree != null ? tree.findNode(node) : null;
        final ix = found == null ? 0 : switch found.kind() {
            case Tabs(panels, _): panels.indexOf(panel);
            case Split(_, _, _): 0;
        }
        return new PanelOrigin(placement, node, ix < 0 ? 0 : ix);
    }

    function returnToMain(member:DockWindow, panel:PanelId, cx:Context<DockWindows>):Bool {
        final main = mainValue.read(cx.app);
        final view = member.area.read(cx.app).panel(panel);
        if (view == null) return false;
        final origin = origins.get(panel.asU64());

        // The group it left, at the place it had
        var target:Null<InsertTarget> = null;
        if (origin != null && origin.node != null) {
            final node:NodeId = origin.node;
            for (placement in ALL_PLACEMENTS) {
                final tree = main.layout(placement);
                final found = tree != null ? tree.findNode(node) : null;
                if (found == null) continue;
                switch found.kind() {
                    case Tabs(panels, _): target = InsertTarget.Tabs(node, origin.ix < panels.length ? origin.ix : null, true);
                    case Split(_, _, _):
                }
            }
        }
        if (target == null && options.returnTarget != null) target = options.returnTarget(view, main, cx.app);
        if (target != null && transfer(panel, mainValue, mainWindowValue, target, DockPlacement.Center, cx)) return true;

        // The region it left, then the others: the first one the drop policy lets it in
        final placements:Array<DockPlacement> = origin != null ? [origin.placement] : [];
        for (placement in ALL_PLACEMENTS) if (!placements.contains(placement)) placements.push(placement);
        for (placement in placements) {
            if (placement != DockPlacement.Center && !main.hasDock(placement)) continue;
            if (transfer(panel, mainValue, mainWindowValue, null, placement, cx)) return true;
        }
        return false;
    }

    static final ALL_PLACEMENTS:Array<DockPlacement> = [DockPlacement.Center, DockPlacement.Left, DockPlacement.Right, DockPlacement.Bottom];

/// Windows

    function openWindow(request:DockWindowRequest, cx:Context<DockWindows>):Null<DockWindow> {
        final app = cx.app;
        final options = this.options;
        var windowOptions:glaze.Window.WindowOptions = options.windowOptions != null ? options.windowOptions(request, app) : {};
        if (windowOptions == null) windowOptions = {};
        if (windowOptions.platformWindow == null && windowOptions.ceramicWindow == null) {
            if (windowOptions.nativeWindow == null) windowOptions.nativeWindow = {};
            final native = windowOptions.nativeWindow;
            final bounds = request.bounds;
            if (bounds != null) {
                native.x = Math.round(bounds.origin.x);
                native.y = Math.round(bounds.origin.y);
                native.width = bounds.size.width;
                native.height = bounds.size.height;
            }
            else {
                if (native.width == null) native.width = options.defaultWidth;
                if (native.height == null) native.height = options.defaultHeight;
            }
            windowOptions.width = native.width;
            windowOptions.height = native.height;
        }

        final rank = ++serial;
        final main = mainValue.read(app);
        final id = '${main.areaId()}-window-$rank';
        final version = main.version();
        var member:Null<DockWindow> = null;
        try {
            Window.open(app, windowOptions, (window:Window, app:App) -> {
                final area = options.buildArea != null
                    ? options.buildArea(id, version, window, app)
                    : app.newEntity((acx:Context<DockArea>) -> new DockArea(id, version, window, acx));
                // The last panel of a window can leave it: the window then closes
                area.update(app, (area, acx) -> area.setCenterEmptiable(true, window, acx));
                final opened = new DockWindow(rank, window, area);
                member = opened;
                final root:AnyView = options.buildRoot != null
                    ? options.buildRoot(opened, window, app)
                    : app.newEntity((_:Context<DockWindowRoot>) -> new DockWindowRoot(area));
                return root;
            });
        }
        catch (e:haxe.Exception) {
            ceramic.Shortcuts.log.warning('dock: a window could not be opened (${e.message})');
            return null;
        }
        if (member == null) return null;
        final opened:DockWindow = member;
        final window = opened.window;
        final area = opened.area;

        // What closes a panel in the main area closes it here
        final mainArea = mainValue;
        area.read(app).setCloseHandler((view, window, cx) -> mainArea.read(cx).asksToClose(view, window, cx));
        join(area, window);
        if (options.configure != null) options.configure(opened, app);

        final weak = self;
        opened.subscriptions.push(cx.subscribe(area, DockEvent, (windows, _, event, cx) -> switch event {
            case LayoutChanged: windows.areaChanged(opened, cx);
            case DragDrop(_, _):
        }));
        opened.subscriptions.push(cx.subscribe(area, PanelDragEnded, (windows, area, event, cx) ->
            cx.emit(DockWindowsEvent.DragEnded(event.panel(), area, opened.window, event.position()))));
        opened.subscriptions.push(cx.observeWindowActivation(window, (windows, window, cx) -> {
            if (window.isWindowActive()) windows.setActiveMember(opened, cx);
        }));
        opened.subscriptions.push(cx.observeWindowBounds(window, (windows, _, cx) -> {
            if (opened.isOpen()) cx.emit(DockWindowsEvent.LayoutChanged);
        }));
        final focus = window.newFocusListener((_, _, cx) -> {
            if (!opened.isOpen()) return false;
            weak.tryUpdate(cx, (windows, cx) -> windows.updateTitle(opened, cx));
            return true;
        });
        focus.activate();
        opened.subscriptions.push(focus.subscription);
        window.onWindowShouldClose(app, (_, cx) -> {
            final live = weak.upgrade();
            if (live == null || !opened.isOpen()) return true;
            return live.update(cx, (windows, cx) -> windows.userCloses(opened, cx));
        });

        members.push(opened);
        if (window.isWindowActive()) setActiveMember(opened, cx);
        return opened;
    }

    /** The layout of the area of a window changed. */
    function areaChanged(member:DockWindow, cx:Context<DockWindows>):Void {
        if (!member.isOpen()) return;
        if (member.area.read(cx.app).panelIds().length == 0) {
            // Its last panel was closed
            letGo(member, true, cx);
            return;
        }
        pruneOrigins(cx.app);
        updateTitle(member, cx);
        cx.emit(DockWindowsEvent.LayoutChanged);
    }

    function pruneOrigins(cx:App):Void {
        for (key in [for (key in origins.keys()) key]) {
            var held = false;
            for (member in members) if (member.area.read(cx).panel(PanelId.fromU64(key)) != null) held = true;
            if (!held) origins.remove(key);
        }
    }

    function updateTitle(member:DockWindow, cx:Context<DockWindows>):Void {
        if (!member.isOpen() || member.window.isDestroyed()) return;
        final panel = member.area.read(cx.app).activePanel(member.window, cx.app);
        final title = options.title != null ? options.title(panel, cx.app) : (panel != null ? panel.panelName(cx.app) : '');
        if (title == member.titleValue) return;
        member.titleValue = title;
        member.window.setWindowTitle(title);
        cx.emit(DockWindowsEvent.TitleChanged(member));
        cx.notify();
    }

    /**
     * The user asks the OS window of `member` to close. The panels that
     * are going to be closed (`ClosePanels`) are asked for through the close
     * handler of the main area first; panels that go back to the main
     * window are not closing, and nobody is asked (KIT-067).
     */
    function userCloses(member:DockWindow, cx:Context<DockWindows>):Bool {
        final app = cx.app;
        final ids = member.area.read(app).panelIds();

        switch options.userClose {
            case MoveToMain:
                // Nothing is closed: nobody is asked (KIT-067)
                for (id in ids) returnToMain(member, id, cx);
            case ClosePanels:
                // Each panel is asked for through the close handler of the main area first
                final refused:Array<PanelId> = [];
                for (id in ids) {
                    final view = member.area.read(app).panel(id);
                    if (view != null && !mainValue.read(app).asksToClose(view, member.window, app)) refused.push(id);
                }
                for (id in ids) {
                    if (refused.contains(id)) continue;
                    member.area.update(cx, (area, acx) -> area.closePanel(id, member.window, acx));
                }
        }
        if (member.area.read(app).panelIds().length > 0) return false;
        // (already let go when its last panel went back)
        letGo(member, false, cx);
        return true;
    }

    /**
     * Take a window out of the family. `close` closes its OS window too;
     * without it the OS window is closing by itself.
     */
    function letGo(member:DockWindow, close:Bool, cx:Null<Context<DockWindows>>):Void {
        if (member.closed) {
            if (close && !member.window.isDestroyed()) member.window.removeWindow();
            return;
        }
        member.closed = true;
        members.remove(member);
        for (subscription in member.subscriptions) subscription.dispose();
        member.subscriptions.resize(0);
        if (member.window.isDestroyed()) {
            disposeWindow(member);
        }
        else {
            leaving.push(member);
            if (close) member.window.removeWindow();
        }
        if (cx != null) {
            if (activeMember == member) setActiveMember(null, cx);
            pruneOrigins(cx.app);
            cx.emit(DockWindowsEvent.WindowClosed(member));
            cx.emit(DockWindowsEvent.LayoutChanged);
            cx.notify();
        }
    }

    /** The area of a window that is gone is nobody's any more. */
    function disposeWindow(member:DockWindow):Void {
        leaving.remove(member);
        final area:DockArea = member.area;
        if (area.destroyed) return;
        area.discard();
        area.destroy();
    }

    /** A window of the application closed: the main one takes the family along, another one may be ours. */
    function windowsClosed(cx:Context<DockWindows>):Void {
        if (mainWindowValue.isDestroyed()) {
            for (member in members.copy()) letGo(member, true, cx);
        }
        for (member in members.copy()) {
            if (!member.window.isDestroyed()) continue;
            // Gone without asking: its panels are not lost with it
            for (id in member.area.read(cx.app).panelIds()) returnToMain(member, id, cx);
            letGo(member, false, cx);
        }
        for (member in leaving.copy()) {
            if (member.window.isDestroyed()) disposeWindow(member);
        }
    }

/// The active area

    function setActiveMember(member:Null<DockWindow>, cx:Context<DockWindows>):Void {
        if (activeMember == member) return;
        activeMember = member;
        cx.emit(DockWindowsEvent.ActiveChanged);
        cx.notify();
    }

    /** The area of the window of the family that was active last: the main one before any other was. */
    public function activeArea():Entity<DockArea> {
        return activeMember != null ? activeMember.area : mainValue;
    }

    /** The window of the family that was active last. */
    public function activeWindow():Window {
        return activeMember != null ? activeMember.window : mainWindowValue;
    }

    /** That window when it is not the main one, or null. */
    public function activeDockWindow():Null<DockWindow> {
        return activeMember;
    }

    /**
     * The active panel of the family: the one that has the focus, or had
     * it last, in the area of the window that was active last (see
     * `DockArea.activePanel`).
     */
    public function activePanel(cx:App):Null<PanelView> {
        return activeArea().read(cx).activePanel(activeWindow(), cx);
    }

/// Tabs dragged from window to window, and out of every window (KIT-066)

    /** Make `area`, drawn in `window`, one of the family: its groups take the panels of the others, and its tabs may leave their window. */
    function join(area:Entity<DockArea>, window:Window):Void {
        final weak = self;
        final live:DockArea = area;
        live.setFamily(
            (panel, cx) -> {
                final windows = weak.upgrade();
                return windows != null ? (windows : DockWindows).panel(panel, cx) : null;
            },
            (panel, target, _, cx) -> cx.defer(cx -> weak.tryUpdate(cx, (windows, wcx) -> {
                // (outside the update of the area that was told of the drop)
                if (windows.movePanel(panel, area, target, wcx)) {
                    final view = windows.panel(panel, wcx.app);
                    final window = windows.windowOfArea(area);
                    if (view != null && window != null) view.focusHandle(wcx.app).focus(window, wcx.app);
                    wcx.emit(DockWindowsEvent.LayoutChanged);
                }
            })),
            options.dragOut);
    }

    /** The area of the family whose entity id is `key`, or null. */
    function areaOfKey(key:Int):Null<Entity<DockArea>> {
        for (area in areas()) if (area.entityId() == key) return area;
        return null;
    }

    /**
     * A drag of the application is over (`App.onDragEnded`). For the tab of
     * an area of the family: the groups stop showing where it would land,
     * and a tab released over no window of the application, or over one
     * that takes no panel there and is not of the family, gets a window of
     * its own at the pointer.
     */
    function dragEnded(any:glaze.AnyDrag, cx:Context<DockWindows>):Void {
        final value:Dynamic = any.value;
        if (!Std.isOfType(value, DragPanel)) return;
        final drag:DragPanel = value;
        final source = areaOfKey(drag.sourceArea());
        if (source == null) return;
        final app = cx.app;
        if (any.cancelled) {
            for (area in areas()) (area : DockArea).clearDropIndicators(app);
            return;
        }
        // (a group that took it, or a drop target of the application, marked the panel as dropped)
        if (drag.wasDropped() || !any.mayLeaveWindow) return;
        final pointer = any.desktopPosition;
        final sourceWindow = windowOfArea(source);
        if (sourceWindow == null) return;
        final panel = drag.panel();
        final view = (source : DockArea).panel(panel);
        if (view == null) return;
        final desktop = app.platformDesktop;
        final weak = self;
        if (pointer == null) {
            // The platform does not tell where the pointer is on the desktop (Wayland): the drag stayed in
            // its window. Released outside of it, the tab gets a window where the system puts it.
            final at = any.endPosition;
            if (desktop.supportsPositions() || any.endWindow != sourceWindow || at == null) return;
            final size = sourceWindow.viewportSize();
            if (at.x >= 0 && at.y >= 0 && at.x < size.width && at.y < size.height) return;
            if (!options.dragOut || !canOpenWindows(app)) return;
            if (options.canDragOut != null && !options.canDragOut(view, app)) return;
            app.defer(cx -> weak.tryUpdate(cx, (windows, wcx) -> windows.moveToNewWindow(panel, null, wcx)));
            return;
        }
        final over = any.endWindow;
        // A window of the family took nothing: the panel stays where it is
        if (over != null && (over == mainWindowValue || dockWindowOf(over) != null)) return;

        // No window painted the preview, which is what tells the area (`DragEndTracker`)
        if (!drag.endReported()) {
            drag.markEndReported();
            final position = desktop.fromDesktop(sourceWindow, pointer);
            if (position != null) source.update(cx, (area, acx) -> area.reportDragEnded(drag, position, acx));
        }
        if (!options.dragOut || !canOpenWindows(app)) return;
        if (options.canDragOut != null && !options.canDragOut(view, app)) return;

        final bounds = dragOutBounds(drag, view, pointer, desktop.desktopScale(sourceWindow), app);
        // (once the event that ended the drag is done with)
        app.defer(cx -> weak.tryUpdate(cx, (windows, wcx) -> windows.moveToNewWindow(panel, bounds, wcx)));
    }

    /**
     * Where the window of a tab released at `pointer` of the desktop goes:
     * the tab under the pointer as it was grabbed, the window whole on the
     * display the pointer is on.
     */
    function dragOutBounds(drag:DragPanel, view:PanelView, pointer:Point, scale:Float, cx:App):Bounds {
        final offset = drag.dragOffset();
        final tab = options.dragOutTabOrigin;
        final size = options.dragOutSize != null ? options.dragOutSize(view, cx) : null;
        final width = size != null ? size.width : options.defaultWidth;
        final height = size != null ? size.height : options.defaultHeight;
        // (where the tab was grabbed and where it is drawn in the new window are in units of the interface:
        // the window the tab comes from may be zoomed, and the new one is taken to have its zoom)
        final from = areaOfKey(drag.sourceArea());
        final fromWindow = from != null ? windowOfArea(from) : null;
        final zoom = fromWindow != null && !fromWindow.isDestroyed() ? fromWindow.zoom() : 1.0;
        var x = pointer.x - (offset.x + tab.x) * zoom * scale;
        var y = pointer.y - (offset.y + tab.y) * zoom * scale;
        // The display the pointer is on, the first one when it is on none
        var display:Null<Bounds> = null;
        for (candidate in displaysOf(cx)) {
            if (display == null) display = candidate.bounds;
            if (candidate.bounds.contains(pointer)) {
                display = candidate.bounds;
                break;
            }
        }
        if (display != null) {
            // (the size of the window is in its own units, the desktop may count in pixels)
            x = Math.max(display.left(), Math.min(x, display.right() - width * scale));
            y = Math.max(display.top(), Math.min(y, display.bottom() - height * scale));
        }
        return new Bounds(new Point(Math.fround(x), Math.fround(y)), new Size(width, height));
    }

/// Where a drop would land (KIT-064)

    /**
     * Where a panel released at `position` of `window`, a window of the
     * family, would land: the area of that window and the place in it, or
     * null when nothing there takes panels. `position` is in the
     * coordinates of `window`. Give the answer to `movePanel`.
     */
    public function targetAt(window:Window, position:Point, cx:App):Null<DockWindowsTarget> {
        var area:Null<Entity<DockArea>> = null;
        if (window == mainWindowValue) area = mainValue;
        else {
            final member = dockWindowOf(window);
            if (member != null) area = member.area;
        }
        if (area == null) return null;
        final target = area.read(cx).insertTargetAt(position, cx);
        return target != null ? new DockWindowsTarget(area, window, target) : null;
    }

    /**
     * `targetAt` for a position of the desktop: the frontmost window of
     * the family under it answers. Only the windows that have an OS window
     * of their own know where they are on the desktop.
     */
    public function targetAtDesktop(position:Point, cx:App):Null<DockWindowsTarget> {
        for (window in cx.windowStack()) {
            if (window != mainWindowValue && dockWindowOf(window) == null) continue;
            if (!window.hasPlatformWindow()) continue;
            final bounds = window.bounds();
            if (!bounds.contains(position)) continue;
            return targetAt(window, new Point(position.x - bounds.origin.x, position.y - bounds.origin.y), cx);
        }
        return null;
    }

/// Persistence

    /**
     * Write the layout of the family out: the main area, and each window
     * with where it is on the desktop.
     */
    public function dump(cx:App):DockWindowsState {
        final displays = displaysOf(cx);
        final state = new DockWindowsState(mainValue.read(cx).dump(cx));
        for (member in members) {
            final area = member.area.read(cx);
            final bounds = member.window.bounds();
            final tree = area.layout(DockPlacement.Center);
            final names:Array<String> = [];
            var known = false;
            if (tree != null) {
                for (panel in tree.panels()) {
                    final origin = origins.get(panel.asU64());
                    if (origin != null) known = true;
                    names.push((origin != null ? origin.placement : DockPlacement.Center).serdeName());
                }
            }
            state.windows.push(new DockWindowState(bounds, displayOf(bounds, displays), area.dump(cx), known ? names : []));
        }
        return state;
    }

    /**
     * Read a persisted layout: the main area is loaded as `DockArea.load`
     * does, and each window is opened again with its panels. A window
     * whose place is on no display any more is brought back onto one
     * (`fitToDisplays`). Where windows cannot be opened, the panels of the
     * windows join the main area, in the region they came from, instead of
     * being lost. The windows the family had are closed, their panels
     * told they were removed.
     */
    public function load(state:DockWindowsState, cx:Context<DockWindows>):Void {
        final app = cx.app;
        for (member in members.copy()) {
            for (id in member.area.read(app).panelIds()) {
                member.area.update(cx, (area, acx) -> area.closePanel(id, member.window, acx));
            }
            letGo(member, true, cx);
        }
        origins.clear();

        final mainWindow = mainWindowValue;
        mainValue.update(cx, (main, mcx) -> main.load(state.main, mainWindow, mcx));

        final displays = displaysOf(app);
        final opens = canOpenWindows(app);
        for (saved in state.windows) {
            final member = opens ? openWindow(new DockWindowRequest(null, fitToDisplays(saved.bounds, saved.display, displays), true), cx) : null;
            if (member == null) {
                // No window: its panels are the main area's
                final names = saved.origins;
                mainValue.update(cx, (main, mcx) -> main.addPanelsFromState(saved.area.center, (index, _) -> {
                    final placement = index < names.length ? DockPlacement.fromSerdeName(names[index]) : null;
                    return placement != null && main.hasDock(placement) ? placement : DockPlacement.Center;
                }, mainWindow, mcx));
                continue;
            }
            member.area.update(cx, (area, acx) -> area.load(saved.area, member.window, acx));
            final tree = member.area.read(app).layout(DockPlacement.Center);
            final ids = tree != null ? tree.panels() : [];
            if (ids.length == 0) {
                letGo(member, true, cx);
                continue;
            }
            if (saved.origins.length == ids.length) {
                for (index in 0...ids.length) {
                    final placement = DockPlacement.fromSerdeName(saved.origins[index]);
                    if (placement != null) origins.set(ids[index].asU64(), new PanelOrigin(placement, null, 0));
                }
            }
            updateTitle(member, cx);
            cx.emit(DockWindowsEvent.WindowOpened(member));
        }
        cx.emit(DockWindowsEvent.LayoutChanged);
        cx.notify();
    }

    function displaysOf(cx:App):Array<PlatformDisplay> {
        return options.displays != null ? options.displays(cx) : cx.displays();
    }

    /** The display most of `bounds` is on, or null when it is on none. */
    static function displayOf(bounds:Bounds, displays:Array<PlatformDisplay>):Null<Int> {
        var best:Null<Int> = null;
        var bestArea = 0.;
        for (display in displays) {
            final area = overlap(bounds.left(), bounds.right(), display.bounds.left(), display.bounds.right())
                * overlap(bounds.top(), bounds.bottom(), display.bounds.top(), display.bounds.bottom());
            if (area > bestArea) {
                bestArea = area;
                best = display.id;
            }
        }
        return best;
    }

    static inline function overlap(a0:Float, a1:Float, b0:Float, b1:Float):Float {
        final value = Math.min(a1, b1) - Math.max(a0, b0);
        return value > 0 ? value : 0;
    }

    /**
     * Where a window saved at `bounds` goes on the desktop as it is now.
     * It stays where it was when a display still shows enough of it to be
     * caught: its top edge and 120 pixels of its width. Otherwise it goes
     * to the display it was on (`display`, a `PlatformDisplay.id`) when
     * there is still one of that id, else to the first one: no larger than
     * it, and moved by the least that brings it whole inside. Unchanged
     * when the platform tells no display.
     */
    public static function fitToDisplays(bounds:Bounds, display:Null<Int>, displays:Array<PlatformDisplay>):Bounds {
        if (displays.length == 0) return bounds;
        final width:Float = bounds.size.width;
        final height:Float = bounds.size.height;
        for (candidate in displays) {
            final on = candidate.bounds;
            final shown = overlap(bounds.left(), bounds.right(), on.left(), on.right());
            if (shown >= Math.min(120., width) && bounds.top() >= on.top() && bounds.top() <= on.bottom() - 40.) return bounds;
        }
        var home = displays[0];
        if (display != null) for (candidate in displays) if (candidate.id == display) home = candidate;
        final on = home.bounds;
        final fitWidth = Math.min(width, on.size.width);
        final fitHeight = Math.min(height, on.size.height);
        final x = Math.max(on.left(), Math.min(bounds.left(), on.right() - fitWidth));
        final y = Math.max(on.top(), Math.min(bounds.top(), on.bottom() - fitHeight));
        return new Bounds(new Point(x, y), new Size(fitWidth, fitHeight));
    }

}

/**
 * Where a panel would land in a family: an area, the window it is drawn in
 * and the place in the area (KIT-064).
 */
class DockWindowsTarget {

    public final area:Entity<DockArea>;

    public final window:Window;

    public final target:InsertTarget;

    @:allow(glaze.kit.base.dock, tests)
    function new(area:Entity<DockArea>, window:Window, target:InsertTarget) {
        this.area = area;
        this.window = window;
        this.target = target;
    }

}

/**
 * Where a panel was in the main area when it left it.
 */
private class PanelOrigin {

    public final placement:DockPlacement;

    /** The group it was in, or null when that is not known: a panel of a loaded window. */
    public final node:Null<NodeId>;

    public final ix:Int;

    public function new(placement:DockPlacement, node:Null<NodeId>, ix:Int) {
        this.placement = placement;
        this.node = node;
        this.ix = ix;
    }

}

/**
 * The root of a window whose application draws nothing around its area.
 */
private class DockWindowRoot extends Model implements Render {

    final area:Entity<DockArea>;

    public function new(area:Entity<DockArea>) {
        super();
        this.area = area;
    }

    public function render(window:Window, cx:Context<Dynamic>):IntoElement {
        return div().sizeFull().child(area);
    }

}
