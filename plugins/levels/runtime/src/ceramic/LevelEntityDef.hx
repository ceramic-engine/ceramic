package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

/**
 * An LDtk entity definition
 */
/**
 * Defines an entity type that can be placed in levels.
 *
 * Entities are game objects like players, enemies, items, triggers, etc.
 * This definition describes the entity's appearance, fields, and behavior rules.
 */
class LevelEntityDef {

    /**
     * The `LevelDefinitions` object this entity def belongs to
     */
    public var defs:LevelDefinitions;

    /**
     * Base entity color
     */
    public var color:Color;

    /**
     * Pixel width
     */
    public var width:Int;

    /**
     * Pixel height
     */
    public var height:Int;

    /**
     * User defined unique identifier
     */
    public var identifier:String;

    /**
     * An array of 4 dimensions for the up/right/down/left borders (in this order) when using 9-slice mode for `tileRenderMode`.
     * If the tileRenderMode is not NineSlice, then this array is empty.
     * @see https://en.wikipedia.org/wiki/9-slice_scaling
     */
    public var nineSliceBorders:Array<Int>;

    /**
     * Pivot X coordinate (from 0 to 1.0)
     */
    public var pivotX:Float;

    /**
     * Pivot Y coordinate (from 0 to 1.0)
     */
    public var pivotY:Float;

    /**
     * Render mode
     */
    public var renderMode:LevelRenderMode;

    /**
     * An object representing a rectangle from an existing Tileset (can be `null`)
     */
    public var tileRect:LevelTilesetRectangle;

    /**
     * An enum describing how the the Entity tile is rendered inside the Entity bounds.
     */
    public var tileRenderMode:LevelTileRenderMode;

    /**
     * The corresponding Tileset definition, if any, for optional tile display
     */
    public var tileset:LevelTileset = null;

    /**
     * Unique Int identifier
     */
    public var uid:Int;

    /**
     * An array of strings that classifies this entity
     */
    public var tags:Array<String>;

    /**
     * An array of field definitions that belong to this entity definition
     */
    public var fieldDefs:Array<LevelFieldDef>;

    public function new(?defs:LevelDefinitions, ?json:DynamicAccess<Dynamic>) {

        this.defs = defs;

        if (json != null) {
            color = Color.fromString(json.get('color'));
            width = Std.int(json.get('width'));
            height = Std.int(json.get('height'));
            identifier = json.get('identifier');
            nineSliceBorders = LevelsHelpers.toIntArray(json.get('nineSliceBorders'));
            pivotX = json.get('pivotX');
            pivotY = json.get('pivotY');
            renderMode = LevelRenderMode.fromString(json.get('renderMode'));
            tileRect = new LevelTilesetRectangle(
                defs != null ? defs.levelsData : null,
                json.get('tileRect')
            );
            tileRenderMode = LevelTileRenderMode.fromString(json.get('tileRenderMode'));
            if (defs != null && defs.levelsData != null)
                tileset = defs.levelsData.findTilesetDef(Std.int(json.get('tilesetId')));
            uid = Std.int(json.get('uid'));
            tags = LevelsHelpers.toStringArray(json.get('tags'));
            var fieldDefsJson:Array<Dynamic> = json.get('fieldDefs');
            fieldDefs = fieldDefsJson != null ? [for (i in 0...fieldDefsJson.length) {
                new LevelFieldDef(defs, fieldDefsJson[i]);
            }] : [];
        }

    }

    /**
     * Returns `true` if entities instances having this entity definition
     * can be rendered with the given `renderMode`. Will also check that
     * the definition is not using internal icons as well, as they should not be rendered anyway.
     * @param renderMode The render mode we want to test
     * @return Bool
     */
    public function isRenderable(renderMode:LevelRenderMode):Bool {

        var result = false;
        if (this.renderMode == renderMode) {
            if (tileset != null) {
                var ceramicTileset = tileset.ceramicTileset;
                if (ceramicTileset != null) {
                    var texture = ceramicTileset.texture;
                    if (texture != null) {
                        result = true;
                    }
                }
            }
        }

        return result;

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelEntityDef' + LevelsHelpers.objectToString({
                color: ''+color,
                width: ''+width,
                height: ''+height,
                identifier: ''+identifier,
                nineSliceBorders: ''+nineSliceBorders,
                pivotX: ''+pivotX,
                pivotY: ''+pivotY,
                tileRect: ''+tileRect,
                tileRenderMode: ''+tileRenderMode,
                tileset: ''+tileset,
                uid: ''+uid
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        return LevelsHelpers.HIDDEN_VALUE;

    }

    public function fieldDef(identifier:String):LevelFieldDef {

        if (this.fieldDefs != null) {
            for (i in 0...this.fieldDefs.length) {
                var fieldDef = this.fieldDefs[i];
                if (fieldDef.identifier == identifier) {
                    return fieldDef;
                }
            }
        }

        return null;

    }

}
