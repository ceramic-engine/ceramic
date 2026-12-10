package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

/**
 * Contains instance data for an entity referenced in the table of contents.
 * Includes location information to quickly find entities across levels.
 */
class LevelTocInstanceData {

    /**
     * The `LevelTocEntry` object this instance data belongs to
     */
    public var tocEntry:LevelTocEntry;

    /**
     * An object containing the values of all entity fields with the `exportToDoc` option enabled.
     */
    public var fields:DynamicAccess<Dynamic>;

    /**
     * Entity width in pixels as it appears in the LDtk editor
     */
    public var widPx:Int;

    /**
     * Entity height in pixels as it appears in the LDtk editor
     */
    public var heiPx:Int;

    /**
     * Entity X coordinate in world pixels (across all levels)
     */
    public var worldX:Int;

    /**
     * Entity Y coordinate in world pixels (across all levels)
     */
    public var worldY:Int;

    /**
     * Unique instance identifier for the world containing this entity
     */
    public var worldIid:String;

    /**
     * Unique instance identifier for the level containing this entity
     */
    public var levelIid:String;

    /**
     * Unique instance identifier for the layer containing this entity
     */
    public var layerIid:String;

    /**
     * Unique instance identifier for this entity instance
     */
    public var entityIid:String;

    public function new(?tocEntry:LevelTocEntry, ?json:DynamicAccess<Dynamic>) {

        this.tocEntry = tocEntry;

        if (json != null) {
            this.fields = json.get('fields');
            this.widPx = Std.int(json.get('widPx'));
            this.heiPx = Std.int(json.get('heiPx'));
            this.worldX = Std.int(json.get('worldX'));
            this.worldY = Std.int(json.get('worldY'));
            if (json.exists('iids')) {
                final iids:DynamicAccess<Dynamic> = json.get('iids');
                this.worldIid = iids.get('worldIid');
                this.levelIid = iids.get('levelIid');
                this.layerIid = iids.get('layerIid');
                this.entityIid = iids.get('entityIid');
            }
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelTocInstanceData' + LevelsHelpers.objectToString({
                fields: ''+fields,
                widPx: ''+widPx,
                heiPx: ''+heiPx,
                worldX: ''+worldX,
                worldY: ''+worldY,
                worldIid: ''+worldIid,
                levelIid: ''+levelIid,
                layerIid: ''+layerIid,
                entityIid: ''+entityIid
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        return LevelsHelpers.HIDDEN_VALUE;

    }

}
