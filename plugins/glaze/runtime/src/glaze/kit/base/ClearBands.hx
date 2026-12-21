// Port addition (KIT-096), without upstream equivalent.
package glaze.kit.base;

import glaze.Bounds;
import glaze.Model;
import glaze.ParentElement;
import glaze.Window;

/**
 * The parts of a window that tooltips keep clear of (addition, KIT-096):
 * the bars an application wants readable while the pointer rests on a
 * button near them (a top bar, the tab bars of a dock, a status bar).
 *
 * A tooltip keeps its preferred side unless it would cover one of these
 * bands; it then goes to the other side of its trigger when it fits there,
 * and when both sides cover a band, to the side that covers the least
 * (`Positioner.clearOfBands`). A band that holds the trigger itself does not
 * count: a tooltip of a button of a tab bar can only cover its own bar.
 *
 * A band is marked on the element that draws it (`mark`) and lasts as long
 * as that element is drawn: its bounds are kept in the element state of the
 * element, which the window drops after a frame without it. Nothing is
 * marked by default, and without bands tooltips are placed as before.
 */
class ClearBands {

    static final bandsOfWindows:Map<Window, Array<ClearBand>> = new Map();

    /**
     * Marks `element` as a band tooltips keep clear of. `key` tells it apart
     * from the other bands marked under the same parent element.
     */
    public static function mark<T:ParentElement>(element:T, key:String):T {
        return ElementExt.onPrepaint(element, (bounds, window, _) -> {
            final id = window.withGlobalId(key, (id, _) -> id);
            final band = window.withElementState(id, ClearBand, (state, _) -> {
                if (state.value == null) {
                    state.value = new ClearBand();
                }
                return state.value;
            });
            band.bounds = bounds;
            var bands = bandsOfWindows.get(window);
            if (bands == null) {
                bands = [];
                bandsOfWindows.set(window, bands);
            }
            if (bands.indexOf(band) == -1) bands.push(band);
        });
    }

    /** The bounds of the bands of `window` drawn in its last frames, or null when it has none. */
    public static function of(window:Window):Null<Array<Bounds>> {
        final bands = bandsOfWindows.get(window);
        if (bands == null) return null;
        var kept = 0;
        for (i in 0...bands.length) {
            if (!bands[i].destroyed) bands[kept++] = bands[i];
        }
        bands.resize(kept);
        if (kept == 0 || window.isDestroyed()) {
            bandsOfWindows.remove(window);
            return null;
        }
        return [for (band in bands) band.bounds];
    }

}

/** The element state of a band: its bounds, as last drawn. */
private class ClearBand extends Model {

    public var bounds:Bounds = new Bounds();

    public function new() {
        super();
    }

}
