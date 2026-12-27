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
     * User defined unique name
     */
    public var name:String;

    /**
     * An array of 4 dimensions for the up/right/down/left borders (in this order) when using 9-slice mode for `tileRenderMode`.
     * If the tileRenderMode is not NineSlice, then this array is empty.
     * @see https://en.wikipedia.org/wiki/9-slice_scaling
     */
    public var nineSliceBorders:Array<Int>;

    /**
     * X anchor, from 0 to 1: the point of an entity put on its position
     */
    public var anchorX:Float;

    /**
     * Y anchor, from 0 to 1
     */
    public var anchorY:Float;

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
     * Unique Int name
     */
    @:allow(ceramic)
    var uid:Int;

    /**
     * An array of strings that classifies this entity
     */
    public var tags:Array<String>;

    /**
     * An array of field definitions that belong to this entity definition
     */
    public var fieldDefs:Array<LevelFieldDef>;

    public function new(?defs:LevelDefinitions, ?name:String, ?reading:LevelsReading) {

        this.defs = defs;

        if (name != null && reading != null) {
            final node = reading.typeNodes.get(name);
            // What places an entity of the type in a level is under `editor`
            final editor = reading.object(node.get('editor'));
            final tile = reading.object(editor.get('tile'));
            final icon = reading.object(editor.get('icon'));
            // (a type that says no color has the one a new type of entity gets)
            color = Color.fromString(editor.get('color') != null ? editor.get('color') : '#94D9B3');
            width = Std.int(editor.get('width'));
            height = Std.int(editor.get('height'));
            this.name = name;
            nineSliceBorders = LevelsHelpers.toIntArray(editor.get('nineSlice'));
            anchorX = reading.float(editor, 'anchorX', 0);
            anchorY = reading.float(editor, 'anchorY', 0);
            // An entity is drawn as its tile when it has one, as the first drawing of its icon otherwise
            var mode = 'Rectangle';
            if (tile != null) mode = 'Tile';
            else if (icon != null) {
                final parts = LevelsFormat.items(icon.get('parts'));
                final first:String = parts.length > 0 ? parts[0].get('name') : null;
                if (first == 'circle') mode = 'Ellipse';
                else if (first == 'x') mode = 'Cross';
            }
            renderMode = LevelRenderMode.fromString(mode);
            tileRect = reading.rectangle(tile);
            tileRenderMode = LevelTileRenderMode.fromString(reading.text(editor, 'tileMode', 'FitInside'));
            tileset = reading.tilesetOf(editor.get('tileset') != null ? editor.get('tileset') : (tile != null ? tile.get('tileset') : null));
            uid = reading.entityUids.get(name);
            tags = LevelsHelpers.toStringArray(editor.get('tags'));
            fieldDefs = [for (info in reading.fieldInfos.get(name)) new LevelFieldDef(defs, info)];
        }

    }

    /**
     * The texture the tile of this type is drawn from: the one of the image its rectangle
     * is in, in the tileset of the type. Null when there is none or when it is not loaded.
     */
    public var tileTexture(get, never):Texture;
    function get_tileTexture():Texture {

        if (tileset == null) return null;
        if (tileRect != null && tileRect.image != null && tileRect.tileset == tileset) return tileRect.texture;
        var ceramicTileset = tileset.ceramicTileset;
        return ceramicTileset != null ? ceramicTileset.texture : null;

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
            if (tileTexture != null) {
                result = true;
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
                name: ''+name,
                nineSliceBorders: ''+nineSliceBorders,
                anchorX: ''+anchorX,
                anchorY: ''+anchorY,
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

    public function fieldDef(name:String):LevelFieldDef {

        if (this.fieldDefs != null) {
            for (i in 0...this.fieldDefs.length) {
                var fieldDef = this.fieldDefs[i];
                if (fieldDef.name == name) {
                    return fieldDef;
                }
            }
        }

        return null;

    }

}
