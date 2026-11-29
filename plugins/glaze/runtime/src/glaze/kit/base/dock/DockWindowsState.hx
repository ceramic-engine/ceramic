// New code for the Haxe port of gpui-kit (no gpui-kit origin): a port addition
// to the persisted state of crates/base/src/dock/state.rs (Longbridge,
// Apache-2.0), KIT-063 in docs/DEVIATIONS.md. See NOTICE.md.
package glaze.kit.base.dock;

import glaze.Bounds;
import glaze.Point;
import glaze.Size;
import glaze.kit.base.dock.JsonValue;

using glaze.kit.base.dock.JsonValue.JsonValueTools;

/**
 * The persisted layout of a family of dock areas (port addition, KIT-063):
 * the main area as `DockAreaState` writes it, and each window of the family.
 *
 * ```json
 * {"main": {"version": null, "center": {...}}, "windows": [{"x": 80.0, "y": 60.0, "width": 640.0, "height": 480.0, "display": 0, "area": {...}}]}
 * ```
 *
 * `fromJsonValue` also reads what `DockAreaState.toJson` wrote: a layout
 * saved before the application had windows is one with no window.
 */
class DockWindowsState {

    public var main:DockAreaState;

    public var windows:Array<DockWindowState>;

    public function new(?main:DockAreaState, ?windows:Array<DockWindowState>) {
        this.main = main != null ? main : DockAreaState.defaultValue();
        this.windows = windows != null ? windows : [];
    }

    public function clone():DockWindowsState {
        return new DockWindowsState(main.clone(), [for (window in windows) window.clone()]);
    }

    public function equals(other:DockWindowsState):Bool {
        if (!main.equals(other.main) || windows.length != other.windows.length) return false;
        for (ix in 0...windows.length) if (!windows[ix].equals(other.windows[ix])) return false;
        return true;
    }

    public function toJsonValue():JsonValue {
        final object = new JsonObject();
        object.set('main', main.toJsonValue());
        object.set('windows', JArray([for (window in windows) window.toJsonValue()]));
        return JObject(object);
    }

    public static function fromJsonValue(value:JsonValue):DockWindowsState {
        final object = DockStateJson.struct(value, 'struct DockWindowsState');
        // What a lone area wrote
        if (object.get('main') == null && object.get('center') != null) {
            return new DockWindowsState(DockAreaState.fromJsonValue(value));
        }
        final main = DockAreaState.fromJsonValue(DockStateJson.field(object, 'main'));
        final windows = switch object.get('windows') {
            case null | JNull: [];
            case v: [for (item in DockStateJson.array(v)) DockWindowState.fromJsonValue(item)];
        }
        return new DockWindowsState(main, windows);
    }

    public static function fromJson(text:String):DockWindowsState {
        return fromJsonValue(JsonValueTools.parse(text));
    }

    public function toJson():String {
        return toJsonValue().stringify();
    }

    public function toJsonPretty():String {
        return toJsonValue().stringifyPretty();
    }

}

/**
 * One window of a persisted family: where it was on the desktop and what
 * its area held.
 */
class DockWindowState {

    /** The bounds of the content of the window, in desktop coordinates. */
    public var bounds:Bounds;

    /** The display the window was on (`PlatformDisplay.id`), or null when the platform did not tell. */
    public var display:Null<Int>;

    public var area:DockAreaState;

    /**
     * The region of the main area each panel came from, in the order of
     * the panels of `area`, by the name `DockPlacement` is written with.
     * Empty when unknown.
     */
    public var origins:Array<String>;

    public function new(bounds:Bounds, ?display:Int, ?area:DockAreaState, ?origins:Array<String>) {
        this.bounds = bounds;
        this.display = display;
        this.area = area != null ? area : DockAreaState.defaultValue();
        this.origins = origins != null ? origins : [];
    }

    public function clone():DockWindowState {
        return new DockWindowState(new Bounds(new Point(bounds.origin.x, bounds.origin.y), new Size(bounds.size.width, bounds.size.height)), display,
            area.clone(), origins.copy());
    }

    public function equals(other:DockWindowState):Bool {
        return bounds.origin.x == other.bounds.origin.x && bounds.origin.y == other.bounds.origin.y
            && bounds.size.width == other.bounds.size.width && bounds.size.height == other.bounds.size.height
            && display == other.display && area.equals(other.area) && origins.join(',') == other.origins.join(',');
    }

    public function toJsonValue():JsonValue {
        final object = new JsonObject();
        object.set('x', JFloat32(bounds.origin.x));
        object.set('y', JFloat32(bounds.origin.y));
        object.set('width', JFloat32(bounds.size.width));
        object.set('height', JFloat32(bounds.size.height));
        if (display != null) object.set('display', JInt(display));
        object.set('area', area.toJsonValue());
        if (origins.length > 0) object.set('origins', JArray([for (origin in origins) JString(origin)]));
        return JObject(object);
    }

    public static function fromJsonValue(value:JsonValue):DockWindowState {
        final object = DockStateJson.struct(value, 'struct DockWindowState');
        final x:Float = DockStateJson.pixels(DockStateJson.field(object, 'x'));
        final y:Float = DockStateJson.pixels(DockStateJson.field(object, 'y'));
        final width:Float = DockStateJson.pixels(DockStateJson.field(object, 'width'));
        final height:Float = DockStateJson.pixels(DockStateJson.field(object, 'height'));
        final display:Null<Int> = switch object.get('display') {
            case null | JNull: null;
            case v: DockStateJson.usize(v);
        }
        final origins = switch object.get('origins') {
            case null | JNull: [];
            case v: [for (item in DockStateJson.array(v)) DockStateJson.string(item)];
        }
        return new DockWindowState(new Bounds(new Point(x, y), new Size(width, height)), display,
            DockAreaState.fromJsonValue(DockStateJson.field(object, 'area')), origins);
    }

}
