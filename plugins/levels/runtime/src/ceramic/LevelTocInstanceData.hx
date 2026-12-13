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
    public var worldId:String;

    /**
     * Unique instance identifier for the level containing this entity
     */
    public var levelId:String;

    /**
     * Unique instance identifier for the layer containing this entity
     */
    public var layerId:String;

    /**
     * Unique instance identifier for this entity instance
     */
    public var entityId:String;

    public function new(?tocEntry:LevelTocEntry) {

        this.tocEntry = tocEntry;

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelTocInstanceData' + LevelsHelpers.objectToString({
                fields: ''+fields,
                widPx: ''+widPx,
                heiPx: ''+heiPx,
                worldX: ''+worldX,
                worldY: ''+worldY,
                worldId: ''+worldId,
                levelId: ''+levelId,
                layerId: ''+layerId,
                entityId: ''+entityId
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        return LevelsHelpers.HIDDEN_VALUE;

    }

}
