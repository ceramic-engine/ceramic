// New code for the Haxe port of gpui-kit (no gpui-kit origin): a port addition
// to the dock of crates/base/src/dock (Longbridge, Apache-2.0), KIT-063 in
// docs/DEVIATIONS.md. See NOTICE.md.
package glaze.kit.base.dock;

import glaze.Entity;
import glaze.Subscription;
import glaze.Window;

/**
 * One window of a family of dock areas besides the main one (port addition,
 * KIT-063): an OS window that `DockWindows` opened, and the area it shows.
 */
class DockWindow {

    /** The OS window. */
    public final window:Window;

    /** The dock area the window shows: a centre only, tabs and splits. */
    public final area:Entity<DockArea>;

    /** The rank of the window among those its family opened, from 1. Never given twice. */
    public final serial:Int;

    @:allow(glaze.kit.base.dock)
    var titleValue:String = '';

    @:allow(glaze.kit.base.dock)
    final subscriptions:Array<Subscription> = [];

    /** The family took it out of its windows: what is left to happen is the OS window going away. */
    @:allow(glaze.kit.base.dock)
    var closed:Bool = false;

    @:allow(glaze.kit.base.dock)
    function new(serial:Int, window:Window, area:Entity<DockArea>) {
        this.serial = serial;
        this.window = window;
        this.area = area;
    }

    /** The title of the window: the one of its active panel. */
    public inline function title():String {
        return titleValue;
    }

    /** Whether the window is still one of its family. */
    public inline function isOpen():Bool {
        return !closed;
    }

}
