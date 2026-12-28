package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;
import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

/**
 * Defines a layer type that can be used in levels.
 *
 * Layers can be:
 * - IntGrid: Integer grid for collision maps, zones, etc.
 * - Entities: Container for entity instances
 * - Tiles: Manual tile placement
 * - AutoLayer: Rule-based automatic tile placement
 */
class LevelLayerDef {

    /**
     * The `LevelDefinitions` object this layer def belongs to
     */
    public var defs:LevelDefinitions;

    /**
     * Type of the layer (IntGrid, Entities, Tiles or AutoLayer)
     */
    public var type:LevelLayerType;

    /**
     * Only auto-layers
     */
    @:allow(ceramic)
    var autoSourceLayerDefUid:Int;

    /**
     * Opacity of the layer (0 to 1.0)
     */
    public var displayOpacity:Float;

    /**
     * How an editor draws the cells of an IntGrid layer while it is the layer being edited:
     * any of `Fill`, `Hatch` and `Outline` (see `LevelsFormat.LAYER_DISPLAYS`). Not used to render a level.
     */
    public var display:Array<String> = LevelsFormat.DEFAULT_LAYER_DISPLAY.copy();

    /**
     * The same while another layer is the one being edited: empty, the cells are not shown then.
     */
    public var inactiveDisplay:Array<String> = [];

    /**
     * Whether the layer collides: the `collides` of the file. A tilemap that is given a
     * level adds the layer to its `collidableLayers`, the list a game can still change.
     * Each tile the layer draws then collides with the shape its tileset gives it
     * (`LevelTileset.collisionOfTile()`), and the cells of an IntGrid layer that has no
     * rule are the shapes themselves (see `TileCollision.ofCellValue()` and
     * `TilemapLayerData.collisionSource`).
     */
    public var collides:Bool = false;

    /**
     * Width and height of the grid in pixels
     */
    public var gridSize:Int;

    /**
     * User defined unique name
     */
    public var name:String;

    /**
     * An array that defines extra optional info for each IntGrid value.
     * WARNING: the array order is not related to actual IntGrid values!
     * As user can re-order IntGrid values freely, you may value "2" before value "1" in this array.
     */
    public var intGridValues:Array<LevelIntGridValue>;

    /**
     * Parallax horizontal factor (from -1 to 1, defaults to 0) which affects the scrolling speed of this layer, creating a fake 3D (parallax) effect.
     */
    public var parallaxFactorX:Float = 0;

    /**
     * Parallax vertical factor (from -1 to 1, defaults to 0) which affects the scrolling speed of this layer, creating a fake 3D (parallax) effect.
     */
    public var parallaxFactorY:Float = 0;

    /**
     * If true (default), a layer with a parallax factor will also be scaled up/down accordingly.
     */
    public var parallaxScaling:Bool = true;

    /**
     * X offset of the layer, in pixels (IMPORTANT: this should be added to the `LevelLayer` optional offset)
     */
    public var pxOffsetX:Int;

    /**
     * Y offset of the layer, in pixels (IMPORTANT: this should be added to the `LevelLayer` optional offset)
     */
    public var pxOffsetY:Int;

    /**
     * Reference to the default Tileset UID being used by this layer definition.
     * WARNING: some layer instances might use a different tileset. So most of the time, you should probably use the `tilesetDefUid` value found in layer instances.
     * Note: since version 1.0.0, the old `autoTilesetDefUid` was removed and merged into this value.
     */
    @:allow(ceramic)
    var tilesetDefUid:Int;

    /**
     * The identifier of the definition in its file (`"def-0001"`): what
     * the levels and the other definitions designate it by.
     */
    public var id:String = null;

    /**
     * Unique Int name
     */
    @:allow(ceramic)
    var uid:Int;

    /**
     * Contains all the auto-layer rule definitions.
     */
    public var autoRuleGroups:Array<LevelAutoLayerRuleGroup>;

    /**
     * If the tiles are smaller or larger than the layer grid,
     * the anchor value will be used to position the tile relatively its grid cell.
     */
    public var tileAnchorX:Float;

    /**
     * If the tiles are smaller or larger than the layer grid,
     * the anchor value will be used to position the tile relatively its grid cell.
     */
    public var tileAnchorY:Float;

    /**
     * Uid of the level custom field (an enum) used as biome to filter rule groups, or -1 if none
     * (added in LDtk 1.5.0)
     */
    @:allow(ceramic)
    var biomeFieldUid:Int = -1;

    /**
     * Uid of a Tiles layer: auto tiles are not rendered where that layer has a tile, or -1 if none
     */
    @:allow(ceramic)
    var autoTilesKilledByOtherLayerUid:Int = -1;

    /**
     * This layer definition as used by the LDtk rule engine (`ldtk.rules`).
     * Shares the same `ldtk.rules.RuleDef` instances as `autoRuleGroups[].rules[].rule`.
     */
    public var ruleLayerDef:ldtk.rules.RuleLayerDef = null;

    public function new(?defs:LevelDefinitions, ?node:LevelsJsonObject, ?reading:LevelsReading) {

        this.defs = defs;

        if (node != null && reading != null) {
            type = LevelLayerType.fromString(node.get('type'));
            // What a grid layer names as its source is the layer its cells are made from, not one its rules read
            autoSourceLayerDefUid = type == IntGrid ? -1 : reading.uidOf('layer', reading.layerUids, node.get('source'));
            displayOpacity = reading.float(node, 'opacity', 1);
            if (node.exists('display')) display = displayOf(node.get('display'));
            inactiveDisplay = displayOf(node.get('inactiveDisplay'));
            collides = reading.bool(node, 'collides', false);
            gridSize = Std.int(node.get('gridSize'));
            name = node.get('name');
            intGridValues = [for (item in LevelsFormat.items(node.get('intGridValues'))) new LevelIntGridValue(item)];
            parallaxFactorX = reading.float(node, 'parallaxFactorX', 0);
            parallaxFactorY = reading.float(node, 'parallaxFactorY', 0);
            parallaxScaling = reading.bool(node, 'parallaxScaling', true);
            pxOffsetX = reading.int(node, 'offsetX', 0);
            pxOffsetY = reading.int(node, 'offsetY', 0);
            tilesetDefUid = reading.tilesetUid(node.get('tileset'));
            id = node.get('id');
            uid = reading.layerUids.get(node.get('id'));
            autoRuleGroups = [for (group in LevelsFormat.items(node.get('ruleGroups'))) new LevelAutoLayerRuleGroup(group, reading)];
            tileAnchorX = reading.float(node, 'tileAnchorX', 0);
            tileAnchorY = reading.float(node, 'tileAnchorY', 0);
            final biomeField:String = node.get('biomeField');
            biomeFieldUid = biomeField != null && reading.fieldUids.exists('/' + biomeField) ? reading.fieldUids.get('/' + biomeField) : -1;
            autoTilesKilledByOtherLayerUid = reading.uidOf('layer', reading.layerUids, node.get('hiddenBy'));
            ruleLayerDef = buildRuleLayerDef();
        }

    }

    /** The ways of drawing cells a list of the file names, in the order of `LevelsFormat.LAYER_DISPLAYS`. */
    static function displayOf(list:Dynamic):Array<String> {

        final given:Array<Dynamic> = (list is Array) ? list : [];
        return [for (way in LevelsFormat.LAYER_DISPLAYS) if (given.indexOf(way) != -1) way];

    }

    public function autoRuleGroup(name:String):LevelAutoLayerRuleGroup {

        if (this.autoRuleGroups != null) {
            for (i in 0...this.autoRuleGroups.length) {
                var autoRuleGroup = this.autoRuleGroups[i];
                if (autoRuleGroup.name == name) {
                    return autoRuleGroup;
                }
            }
        }

        return null;

    }

    public function findRule(uid:Int):LevelAutoLayerRule {

        var ruleGroups = this.autoRuleGroups;
        if (ruleGroups != null) {
            for (i in 0...ruleGroups.length) {
                var ruleGroup = ruleGroups[i];
                if (ruleGroup != null && ruleGroup.rules != null) {
                    var rules = ruleGroup.rules;
                    for (j in 0...rules.length) {
                        var rule = rules[j];
                        if (rule.uid == uid) {
                            return rule;
                        }
                    }
                }
            }
        }

        return null;

    }

    function buildRuleLayerDef():ldtk.rules.RuleLayerDef {

        var ld = new ldtk.rules.RuleLayerDef(uid);
        ld.identifier = name;
        ld.isIntGrid = (type == IntGrid);
        ld.isAutoLayer = (type == AutoLayer);
        ld.gridSize = gridSize;
        ld.tilePivotX = tileAnchorX;
        ld.tilePivotY = tileAnchorY;
        ld.tilesetDefUid = tilesetDefUid != -1 ? tilesetDefUid : null;
        ld.autoSourceLayerDefUid = autoSourceLayerDefUid != -1 ? autoSourceLayerDefUid : null;
        ld.biomeFieldUid = biomeFieldUid != -1 ? biomeFieldUid : null;
        ld.autoTilesKilledByOtherLayerUid = autoTilesKilledByOtherLayerUid != -1 ? autoTilesKilledByOtherLayerUid : null;
        ld.valueGroupUids = ldtk.rules.ArrayRuleSource.makeGroupTable(
            intGridValues != null ? [for (i in 0...intGridValues.length) { value: intGridValues[i].value, groupUid: intGridValues[i].groupUid }] : []
        );
        if (autoRuleGroups != null) {
            for (i in 0...autoRuleGroups.length) {
                ld.groups.push(autoRuleGroups[i].ruleGroupDef);
            }
        }
        return ld;

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelLayerDef' + LevelsHelpers.objectToString({
                type: ''+type,
                autoSourceLayerDefUid: ''+autoSourceLayerDefUid,
                displayOpacity: ''+displayOpacity,
                gridSize: ''+gridSize,
                name: ''+name,
                intGridValues: ''+intGridValues,
                parallaxFactorX: ''+parallaxFactorX,
                parallaxFactorY: ''+parallaxFactorY,
                parallaxScaling: ''+parallaxScaling,
                pxOffsetX: ''+pxOffsetX,
                pxOffsetY: ''+pxOffsetY,
                autoRuleGroups: ''+autoRuleGroups,
                biomeFieldUid: ''+biomeFieldUid,
                autoTilesKilledByOtherLayerUid: ''+autoTilesKilledByOtherLayerUid,
                tileAnchorX: ''+tileAnchorX,
                tileAnchorY: ''+tileAnchorY
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}
