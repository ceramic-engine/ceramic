// New tests for the Haxe port of gpui-kit (no gpui-kit origin): the kit additions without upstream
// equivalent (KIT-nnn in docs/DEVIATIONS.md). See NOTICE.md.
package tests.kit;

import glaze.Anchor;
import glaze.AvailableSpace;
import glaze.Bounds;
import glaze.Context;
import glaze.Edges;
import glaze.Entity;
import glaze.Hsla;
import glaze.Point;
import glaze.Size;
import glaze.SizeOf;
import glaze.kit.ThemeStyled;
import glaze.kit.audio.TimeRuler;
import glaze.kit.base.Positioner;
import glaze.kit.base.Positioner.PositionerStrategy;
import glaze.kit.command.Command;
import glaze.kit.command.CommandItem;
import glaze.kit.command.CommandItem.CommandEntry;
import glaze.kit.command.CommandState;
import glaze.kit.command.CommandState.CommandModel;
import glaze.kit.menu.PopupMenu;
import glaze.kit.menu.PopupMenu.PopupMenuItem;
import glaze.kit.popover.Popover;
import glaze.kit.theme.Theme;
import testing.VisualTestContext;

import glaze.Prelude.*;

using glaze.kit.menu.ContextMenu.ContextMenuExt;

/**
 * The look of popup surfaces and of menus a theme can set (KIT-076), a
 * popover that opens on the other side of its trigger when it does not fit
 * (KIT-077), the label and the line of a command (KIT-078), the names of
 * a time ruler that follow its width (KIT-080), the ground of a key cap
 * (KIT-081), the ground of the names of a time ruler (KIT-082), and a
 * context menu that opens under its element (KIT-084), the color of the
 * ring of a popover (KIT-108), and a context menu without an item that
 * does not open (KIT-109).
 */
@:access(glaze.kit.command.CommandState)
@:access(glaze.kit.command.Command)
class KitPopupLookAdditionsTest extends KitAdditionsTestCase {

    static final MARKER = hsla(0.55, 0.8, 0.5, 1.);

    override function setup() {
        super.setup();
        app.update(cx -> glaze.kit.Kit.init(cx));
    }

    static function sameColor(a:Hsla, b:Hsla):Bool {
        return Math.abs(a.h - b.h) < 0.0001 && Math.abs(a.s - b.s) < 0.0001 && Math.abs(a.l - b.l) < 0.0001 && Math.abs(a.a - b.a) < 0.0001;
    }

    /** How many quads of the frame drawn last have a border of `color`. */
    function bordered(cx:VisualTestContext, color:Hsla):Int {
        var count = 0;
        for (entry in quads(cx)) {
            final quad = entry.quad;
            if (Math.abs(quad.borderColorH - color.h) < 0.0001 && Math.abs(quad.borderColorS - color.s) < 0.0001
                && Math.abs(quad.borderColorL - color.l) < 0.0001 && Math.abs(quad.borderColorA - color.a) < 0.0001) count++;
        }
        return count;
    }

/// KIT-076

    function testTheRingAndTheShadowOfAPopupSurfaceAreThoseOfTheOriginalUntilTheThemeSetsThem() {
        app.update(cx -> {
            final theme = Theme.global(cx);
            assertNull(theme.popoverRing);
            assertNull(theme.popoverShadowInk);
            assertNull(theme.menuTextSize);
            assertNull(theme.menuItemHeight);
            assertNull(theme.menuSeparatorInset);
            // Null: a tenth of the foreground, and a tenth of black
            assertTrue(sameColor(theme.foreground.alpha(0.1), ThemeStyled.popoverRing(cx)));
            assertEquals(0.1, ThemeStyled.popoverInk(cx));

            Theme.update(cx, theme -> {
                theme.popoverRing = MARKER;
                theme.popoverShadowInk = 0.5;
                return null;
            });
            assertTrue(sameColor(MARKER, ThemeStyled.popoverRing(cx)));
            assertEquals(0.5, ThemeStyled.popoverInk(cx));
        });
    }

    /** The bounds of a menu of three items drawn in a window, with a separator before the last one or not. */
    function menuBounds(separator:Bool):{bounds:Bounds, cx:VisualTestContext} {
        var held:Null<Entity<PopupMenu>> = null;
        final cx = open((_, _) -> div().p(px(20.)).flex().itemsStart().child(held != null ? probe('menu', held) : null), 800, 600, true);
        held = cx.update((window, app) -> PopupMenu.build(window, app, (menu, _, _) -> {
            menu.item(PopupMenuItem.create('The first item of a menu that is wide')).item(PopupMenuItem.create('Two'));
            if (separator) menu.separator();
            return menu.item(PopupMenuItem.create('Three'));
        }));
        rerender(cx);
        draw(cx);
        return {bounds: boundsOf(cx, 'menu'), cx: cx};
    }

    function testAThemeSetsTheHeightAndTheTextSizeOfMenuItems() {
        final plain = menuBounds(false).bounds;
        assertNotNull(plain);

        // Three items of 40 pixels in place of three of 26
        app.update(cx -> Theme.update(cx, theme -> {
            theme.menuItemHeight = 40.;
            return null;
        }));
        final tall = menuBounds(false).bounds;
        assertEquals((plain.size.height : Float) + 3 * 14., (tall.size.height : Float));
        assertEquals((plain.size.width : Float), (tall.size.width : Float));

        // A larger text makes a wider menu
        app.update(cx -> Theme.update(cx, theme -> {
            theme.menuItemHeight = null;
            theme.menuTextSize = 28.;
            return null;
        }));
        final large = menuBounds(false).bounds;
        assertEquals((plain.size.height : Float), (large.size.height : Float));
        assertTrue((large.size.width : Float) > (plain.size.width : Float));
    }

    function testAThemeMakesTheSeparatorOfAMenuAThinLineOfTheColorOfTheRing() {
        app.update(cx -> Theme.update(cx, theme -> {
            theme.popoverRing = MARKER;
            return null;
        }));
        // The separator of the original: no line in the color of the ring
        final original = menuBounds(true);
        final without = menuBounds(false);
        assertEquals(bordered(without.cx, MARKER), bordered(original.cx, MARKER));

        app.update(cx -> Theme.update(cx, theme -> {
            theme.menuSeparatorInset = 10.;
            return null;
        }));
        final thin = menuBounds(true);
        assertEquals(bordered(without.cx, MARKER) + 1, bordered(thin.cx, MARKER));
        assertTrue((thin.bounds.size.height : Float) != (original.bounds.size.height : Float));
    }

/// KIT-077

    static final VIEWPORT = new Size(px(800.), px(600.));

    static final MARGIN = new Edges(8., 8., 8., 8.);

    static function describe(strategy:PositionerStrategy):String {
        return switch strategy {
            case Corner(anchor, position): '$anchor ${(position.x : Float)},${(position.y : Float)}';
            case _: 'other';
        }
    }

    static function flippedFor(anchor:Anchor, triggerTop:Float, popupHeight:Float, ?viewport:Size):String {
        final trigger = new Bounds(new Point(100., triggerTop), new Size(px(80.), px(24.)));
        final position = new Point(100., anchor == TopLeft || anchor == TopRight ? triggerTop + 24. + 4. : triggerTop - 4.);
        return describe(Positioner.flipped(Corner(anchor, position), trigger, 4., new Size(px(200.), px(popupHeight)),
            viewport != null ? viewport : VIEWPORT, MARGIN));
    }

    function testAPopupThatFitsOnTheSideAskedForStaysThere() {
        assertEquals('TopLeft 100,128', flippedFor(TopLeft, 100., 150.));
        assertEquals('BottomLeft 100,396', flippedFor(BottomLeft, 400., 150.));
    }

    function testAPopupThatDoesNotFitBelowGoesAboveItsTrigger() {
        // 64 pixels under the trigger, 488 above it: its bottom corner goes right above the trigger
        assertEquals('BottomLeft 100,496', flippedFor(TopLeft, 500., 150.));
        assertEquals('BottomRight 100,496', flippedFor(TopRight, 500., 150.));
    }

    function testAPopupThatDoesNotFitAboveGoesBelowItsTrigger() {
        // 38 pixels above the trigger: its top corner goes right under the trigger
        assertEquals('TopRight 100,78', flippedFor(BottomRight, 50., 150.));
    }

    function testAPopupThatFitsOnNoSideGoesWhereThereIsMoreRoom() {
        final small = new Size(px(800.), px(200.));
        // 108 pixels above, 44 below: above
        assertEquals('BottomLeft 100,116', flippedFor(TopLeft, 120., 300., small));
        // 28 pixels above, 124 below: it stays below
        assertEquals('TopLeft 100,68', flippedFor(TopLeft, 40., 300., small));
    }

    function testAPopupThatWentAboveStaysThereWhenItGetsShorter() {
        final trigger = new Bounds(new Point(100., 500.), new Size(px(80.), px(24.)));
        final asked = Corner(TopLeft, new Point(100., 528.));
        final kept = new glaze.kit.base.Popup.FlipMemory();
        // 64 pixels under the trigger: a popup of 150 opens above it
        assertEquals('BottomLeft 100,496', describe(Positioner.flippedKeeping(asked, kept, trigger, 4., new Size(px(200.), px(150.)), VIEWPORT, MARGIN)));
        assertTrue(kept.decided);
        assertTrue(kept.other);
        // Its content gets shorter and would now fit below: it stays above, where it is
        assertEquals('BottomLeft 100,496', describe(Positioner.flippedKeeping(asked, kept, trigger, 4., new Size(px(200.), px(40.)), VIEWPORT, MARGIN)));
        assertTrue(kept.other);
        // Without a memory, the same popup is placed below again
        assertEquals('TopLeft 100,528', describe(Positioner.flipped(asked, trigger, 4., new Size(px(200.), px(40.)), VIEWPORT, MARGIN)));
    }

    function testAPopupKeptOnASideLeavesItWhenItNoLongerFitsThere() {
        final trigger = new Bounds(new Point(100., 300.), new Size(px(80.), px(24.)));
        final asked = Corner(TopLeft, new Point(100., 328.));
        final kept = new glaze.kit.base.Popup.FlipMemory();
        // 264 pixels under the trigger, 288 above: a popup of 150 opens below, as asked
        assertEquals('TopLeft 100,328', describe(Positioner.flippedKeeping(asked, kept, trigger, 4., new Size(px(200.), px(150.)), VIEWPORT, MARGIN)));
        assertFalse(kept.other);
        // It grows to 280: it no longer fits below and fits above
        assertEquals('BottomLeft 100,296', describe(Positioner.flippedKeeping(asked, kept, trigger, 4., new Size(px(200.), px(280.)), VIEWPORT, MARGIN)));
        assertTrue(kept.other);
        // Back to 150: it fits where it is, above, and stays there
        assertEquals('BottomLeft 100,296', describe(Positioner.flippedKeeping(asked, kept, trigger, 4., new Size(px(200.), px(150.)), VIEWPORT, MARGIN)));
    }

    /** A popover of 200 pixels opened from a mark at the bottom (or at the top) of the window: the mark and the content. */
    function openedPopover(atBottom:Bool, ?flip:Bool):{mark:Bounds, content:Bounds} {
        final closed = hsla(0.1, 0.9, 0.5, 1.);
        final inside = hsla(0.7, 0.9, 0.5, 1.);
        final cx = open((_, _) -> {
            final popover = Popover.component('mark')
                .triggerElement((_, _, _) -> probe('mark', div().w(px(40.)).h(px(20.)).bg(closed)))
                .content((_, _, _) -> div().w(px(120.)).h(px(200.)).bg(inside));
            if (flip != null) popover.flip(flip);
            final column = div().sizeFull().p(px(20.)).flex().flexCol();
            if (atBottom) column.justifyEnd();
            return column.child(div().flex().child(popover));
        }, 800, 600, true);
        draw(cx);
        final mark = boundsOf(cx, 'mark');
        cx.simulateClick(mark.center());
        for (_ in 0...20) nextFrame(cx);
        final filled = quadsFilled(cx, inside);
        assertEquals(1, filled.length, 'the content shows');
        return {mark: boundsOf(cx, 'mark'), content: filled[0].bounds};
    }

    /** How many shadows of the scene of an opened popover are in `color`, the popover being given `ring` or not. */
    function ringShadows(ring:Null<Hsla>, color:Hsla):Int {
        final closed = hsla(0.1, 0.9, 0.5, 1.);
        final cx = open((_, _) -> {
            final popover = Popover.component('ringed')
                .triggerElement((_, _, _) -> probe('ringed', div().w(px(40.)).h(px(20.)).bg(closed)))
                .content((_, _, _) -> div().w(px(120.)).h(px(60.)));
            if (ring != null) popover.ringColor(ring);
            return div().sizeFull().p(px(20.)).flex().child(popover);
        }, 800, 600, true);
        draw(cx);
        cx.simulateClick(boundsOf(cx, 'ringed').center());
        for (_ in 0...20) nextFrame(cx);
        return cx.update((window, _) -> {
            var count = 0;
            for (shadow in window.renderedScene().shadows) {
                if (sameColor(color, hsla(shadow.colorH, shadow.colorS, shadow.colorL, shadow.colorA))) count++;
            }
            return count;
        });
    }

    function testAPopoverTakesTheColorOfItsRing() {
        final green = hsla(0.36, 0.5, 0.55, 1.);
        final ofTheme = app.update(cx -> ThemeStyled.popoverRing(cx));
        // By default the hairline is the ring of the theme
        assertTrue(ringShadows(null, ofTheme) > 0);
        assertEquals(0, ringShadows(null, green));
        // Given a color, the hairline is in it and the ring of the theme is gone
        assertTrue(ringShadows(green, green) > 0);
        assertEquals(0, ringShadows(green, ofTheme));
    }

    function testAPopoverOpensAboveATriggerAtTheBottomOfTheWindow() {
        final opened = openedPopover(true);
        // Above its trigger, which it does not cover
        assertTrue((opened.content.bottom() : Float) <= (opened.mark.top() : Float));
        assertTrue((opened.content.top() : Float) >= 0.);
    }

    function testAPopoverWithRoomBelowOpensBelow() {
        final opened = openedPopover(false);
        assertTrue((opened.content.top() : Float) >= (opened.mark.bottom() : Float));
    }

    function testAPopoverToldNotToFlipIsClampedOverItsTrigger() {
        final opened = openedPopover(true, false);
        // The clamp of the original: pushed up into the window, over the trigger
        assertTrue((opened.content.bottom() : Float) > (opened.mark.top() : Float));
        assertTrue((opened.content.bottom() : Float) <= 600.);
    }

/// KIT-084

    /**
     * A mark of 60 by 20 pixels at the top (or at the bottom) of the window with a menu of three
     * items, opened by a right click in its middle: the mark and the menu.
     */
    function openedContextMenu(below:Bool, atBottom:Bool):{mark:Bounds, menu:Bounds} {
        final ground = hsla(0.1, 0.9, 0.5, 1.);
        app.update(cx -> Theme.update(cx, theme -> {
            theme.popover = MARKER;
            return null;
        }));
        final cx = open((_, _) -> {
            final menu = div().id('mark').w(px(60.)).h(px(20.)).bg(ground)
                .contextMenu((menu, _, _) -> menu.item(PopupMenuItem.create('One')).item(PopupMenuItem.create('Two')).item(PopupMenuItem.create('Three')));
            if (below) menu.below(4.);
            final column = div().sizeFull().p(px(20.)).flex().flexCol();
            if (atBottom) column.justifyEnd();
            return column.child(div().flex().child(probe('mark', menu)));
        }, 800, 600, true);
        draw(cx);
        final mark = boundsOf(cx, 'mark');
        cx.simulateMouseDown(mark.center(), Right);
        cx.simulateMouseUp(mark.center(), Right);
        for (_ in 0...20) nextFrame(cx);
        // The surface of the menu: the largest quad on the ground of a popup
        var found:Null<Bounds> = null;
        for (entry in quadsFilled(cx, MARKER)) {
            if (found == null || (entry.bounds.size.height : Float) > (found.size.height : Float)) found = entry.bounds;
        }
        assertNotNull(found, 'the menu shows');
        return {mark: boundsOf(cx, 'mark'), menu: found};
    }

    function testAContextMenuOpensAtThePointerByDefault() {
        final opened = openedContextMenu(false, false);
        // As in the original: its corner where the button went down, over the element
        assertTrue(Math.abs((opened.menu.left() : Float) - (opened.mark.center().x : Float)) < 2.);
        assertTrue((opened.menu.top() : Float) < (opened.mark.bottom() : Float));
    }

    function testAContextMenuToldSoOpensUnderItsElement() {
        final opened = openedContextMenu(true, false);
        // Lined up with the left edge of the element, four pixels under it
        assertTrue(Math.abs((opened.menu.left() : Float) - (opened.mark.left() : Float)) < 1.5, 'left ${opened.menu.left()} of ${opened.mark.left()}');
        assertTrue(Math.abs((opened.menu.top() : Float) - ((opened.mark.bottom() : Float) + 4.)) < 1.5, 'top ${opened.menu.top()} under ${opened.mark.bottom()}');
    }

    function testAContextMenuUnderAnElementAtTheBottomOfTheWindowGoesAboveIt() {
        final opened = openedContextMenu(true, true);
        assertTrue((opened.menu.bottom() : Float) <= (opened.mark.top() : Float), 'bottom ${opened.menu.bottom()} above ${opened.mark.top()}');
        assertTrue((opened.menu.top() : Float) >= 0.);
        assertTrue(Math.abs((opened.menu.left() : Float) - (opened.mark.left() : Float)) < 1.5);
    }

/// KIT-109

    /** A mark with a context menu, right clicked in its middle: whether something has the focus afterwards. */
    function focusedAfterRightClick(withItem:Bool):Bool {
        final cx = open((_, _) -> div().sizeFull().p(px(20.)).flex().flexCol().child(div().flex().child(probe('mark',
            div().id('mark').w(px(60.)).h(px(20.))
                .contextMenu((menu, _, _) -> withItem ? menu.item(PopupMenuItem.create('One')) : menu)))), 800, 600, true);
        draw(cx);
        final mark = boundsOf(cx, 'mark');
        cx.simulateMouseDown(mark.center(), Right);
        cx.simulateMouseUp(mark.center(), Right);
        for (_ in 0...20) nextFrame(cx);
        var focused = false;
        cx.update((window, cx) -> focused = window.focused(cx) != null);
        return focused;
    }

    function testAContextMenuWithoutAnItemDoesNotOpenAndLeavesTheFocus() {
        // A menu with an item opens and takes the focus, as in the original
        assertTrue(focusedAfterRightClick(true));
        // Without an item there is nothing to show: nothing takes the focus, and the keys still go where they went
        assertFalse(focusedAfterRightClick(false));
    }

/// KIT-078

    function commandState(cx:VisualTestContext, label:String):Entity<CommandState> {
        return cx.update((window, app) -> app.newEntity((c:Context<CommandState>) -> {
            final state = new CommandState(window, c);
            final model = new CommandModel();
            model.entries = [CommandEntry.Item(new CommandItem().label(label))];
            model.searchable = true;
            model.filterable = true;
            state.installModel(model, c);
            return state;
        }));
    }

    /** A command 200 pixels wide with one item, drawn in a window. `color`: the color given to the line under its field. */
    function drawnCommand(label:String, ?color:Hsla):VisualTestContext {
        var held:Null<Entity<CommandState>> = null;
        final cx = open((_, _) -> {
            if (held == null) return div().sizeFull();
            final command = new Command(held).item(new CommandItem().label(label));
            if (color != null) command.dividerColor(color);
            return div().w(px(200.)).child(command);
        }, 800, 600, true);
        held = commandState(cx, label);
        rerender(cx);
        draw(cx);
        return cx;
    }

    function testALongLabelOfACommandIsTruncated() {
        final glyphs = (label:String) -> drawnCommand(label).update((window, _) -> window.renderedScene().monochromeSprites.length);
        final short = glyphs('Calendar');
        final long = glyphs('Calendar of every meeting of the whole team for the coming year and the one after');
        // The label ends with an ellipsis where its row ends: far fewer glyphs are drawn than it has letters
        assertTrue(long > short);
        assertTrue(long < short + 40, 'drawn $long glyphs, $short for a short label');
    }

    function testTheLineUnderTheFieldOfACommandTakesAColor() {
        // The border of the theme by default
        final plain = drawnCommand('Calendar');
        assertEquals(0, bordered(plain, MARKER));
        final colored = drawnCommand('Calendar', MARKER);
        assertTrue(bordered(colored, MARKER) > 0);
    }

/// KIT-081

    function testAThemeGivesTheGroundOfAKeyCap() {
        final cap = () -> {
            final cx = open((_, _) -> div().p(px(10.)).child(glaze.kit.kbd.Kbd.component(glaze.Keystroke.parse('cmd-k'))), 300, 100, true);
            draw(cx);
            return cx;
        };
        // The muted background by default
        app.update(cx -> assertNull(Theme.global(cx).kbdBackground));
        final plain = cap();
        assertEquals(0, quadsFilled(plain, MARKER).length);
        final before = quads(plain).length;

        app.update(cx -> Theme.update(cx, theme -> {
            theme.kbdBackground = MARKER;
            return null;
        }));
        final set = cap();
        assertEquals(1, quadsFilled(set, MARKER).length);
        // The cap is the same otherwise: one ground, in another color
        assertEquals(before, quads(set).length);
    }

/// KIT-080

    /** How many glyphs and marks a ruler draws in a window, after its container was given `width`. */
    function rulerSprites(startWidth:Float, width:Float):Int {
        var shown = startWidth;
        final cx = open((_, _) -> div().p(px(10.)).child(div().w(px(shown)).child(TimeRuler.component('ruler').start(0.).scale(100.))), 1000, 200, true);
        for (_ in 0...3) nextFrame(cx);
        if (width != startWidth) {
            shown = width;
            rerender(cx);
            for (_ in 0...3) nextFrame(cx);
        }
        return cx.update((window, _) -> window.renderedScene().monochromeSprites.length);
    }

    function testTheNamesOfATimeRulerFollowItsWidth() {
        final narrow = rulerSprites(200., 200.);
        final wide = rulerSprites(800., 800.);
        assertTrue(wide > narrow);
        // A ruler made narrow then widened names its marks as far as one made wide
        assertEquals(wide, rulerSprites(200., 800.));
    }

/// KIT-082

    function testTheNamesOfATimeRulerTakeAGround() {
        final ruler = (ground:Null<Hsla>) -> {
            final cx = open((_, _) -> {
                final made = TimeRuler.component('ruler').start(0.).scale(100.);
                if (ground != null) made.labelGround(ground);
                return div().p(px(10.)).child(div().w(px(400.)).child(made));
            }, 600, 200, true);
            for (_ in 0...3) nextFrame(cx);
            return cx;
        };
        // No ground by default
        assertEquals(0, quadsFilled(ruler(null), MARKER).length);
        // One behind each name: a ruler of 4 seconds names 0, 1, 2, 3 and 4
        final grounds = quadsFilled(ruler(MARKER), MARKER).length;
        assertTrue(grounds >= 4 && grounds <= 5, 'grounds: $grounds');
    }


/// KIT-089

    /** The height of a row of the list of a select (or of a combobox), drawn alone. */
    function listRowHeight():Float {
        final cx = open((_, _) -> div().p(px(20.)).flex().itemsStart()
            .child(probe('row', glaze.kit.searchablelist.SearchableListItemElement.component(0).child('Item'))));
        return (boundsOf(cx, 'row').size.height : Float);
    }

    function testTheRowsOfTheListOfASelectAreTheRowsOfAMenu() {
        final plain = listRowHeight();
        Theme.update(app, theme -> theme.menuItemHeight = 40.);
        assertEquals(40., listRowHeight());
        Theme.update(app, theme -> theme.menuItemHeight = null);
        assertEquals(plain, listRowHeight());
    }

}
