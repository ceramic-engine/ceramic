package ceramic;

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
    public var autoSourceLayerDefUid:Int;

    /**
     * Opacity of the layer (0 to 1.0)
     */
    public var displayOpacity:Float;

    /**
     * Width and height of the grid in pixels
     */
    public var gridSize:Int;

    /**
     * User defined unique identifier
     */
    public var identifier:String;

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
    public var tilesetDefUid:Int;

    /**
     * Unique Int identifier
     */
    public var uid:Int;

    /**
     * Contains all the auto-layer rule definitions.
     */
    public var autoRuleGroups:Array<LevelAutoLayerRuleGroup>;

    /**
     * If the tiles are smaller or larger than the layer grid,
     * the pivot value will be used to position the tile relatively its grid cell.
     */
    public var tilePivotX:Float;

    /**
     * If the tiles are smaller or larger than the layer grid,
     * the pivot value will be used to position the tile relatively its grid cell.
     */
    public var tilePivotY:Float;

    /**
     * Uid of the level custom field (an enum) used as biome to filter rule groups, or -1 if none
     * (added in LDtk 1.5.0)
     */
    public var biomeFieldUid:Int = -1;

    /**
     * Uid of a Tiles layer: auto tiles are not rendered where that layer has a tile, or -1 if none
     */
    public var autoTilesKilledByOtherLayerUid:Int = -1;

    /**
     * This layer definition as used by the LDtk rule engine (`ldtk.rules`).
     * Shares the same `ldtk.rules.RuleDef` instances as `autoRuleGroups[].rules[].rule`.
     */
    public var ruleLayerDef:ldtk.rules.RuleLayerDef = null;

    public function new(?defs:LevelDefinitions, ?json:DynamicAccess<Dynamic>) {

        this.defs = defs;

        if (json != null) {
            type = LevelLayerType.fromString(json.get('__type'));
            autoSourceLayerDefUid = json.get('autoSourceLayerDefUid') != null ? Std.int(json.get('autoSourceLayerDefUid')) : -1;
            displayOpacity = json.get('displayOpacity');
            gridSize = Std.int(json.get('gridSize'));
            identifier = json.get('identifier');

            var intGridValuesJson:Array<Dynamic> = json.get('intGridValues');
            intGridValues = intGridValuesJson != null ? [for (i in 0...intGridValuesJson.length) {
                new LevelIntGridValue(intGridValuesJson[i]);
            }] : [];

            parallaxFactorX = json.get('parallaxFactorX');
            parallaxFactorY = json.get('parallaxFactorY');
            parallaxScaling = json.get('parallaxScaling');
            pxOffsetX = Std.int(json.get('pxOffsetX'));
            pxOffsetY = Std.int(json.get('pxOffsetY'));
            tilesetDefUid = json.get('tilesetDefUid') != null ? Std.int(json.get('tilesetDefUid')) : -1;
            uid = Std.int(json.get('uid'));

            var autoRuleGroupsJson:Array<Dynamic> = json.get('autoRuleGroups');
            autoRuleGroups = autoRuleGroupsJson != null ? [for (i in 0...autoRuleGroupsJson.length) {
                new LevelAutoLayerRuleGroup(autoRuleGroupsJson[i]);
            }] : [];

            tilePivotX = json.get('tilePivotX');
            tilePivotY = json.get('tilePivotY');
            biomeFieldUid = json.get('biomeFieldUid') != null ? Std.int(json.get('biomeFieldUid')) : -1;
            autoTilesKilledByOtherLayerUid = json.get('autoTilesKilledByOtherLayerUid') != null ? Std.int(json.get('autoTilesKilledByOtherLayerUid')) : -1;

            ruleLayerDef = buildRuleLayerDef();
        }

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
        ld.identifier = identifier;
        ld.isIntGrid = (type == IntGrid);
        ld.isAutoLayer = (type == AutoLayer);
        ld.gridSize = gridSize;
        ld.tilePivotX = tilePivotX;
        ld.tilePivotY = tilePivotY;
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
                identifier: ''+identifier,
                intGridValues: ''+intGridValues,
                parallaxFactorX: ''+parallaxFactorX,
                parallaxFactorY: ''+parallaxFactorY,
                parallaxScaling: ''+parallaxScaling,
                pxOffsetX: ''+pxOffsetX,
                pxOffsetY: ''+pxOffsetY,
                autoRuleGroups: ''+autoRuleGroups,
                biomeFieldUid: ''+biomeFieldUid,
                autoTilesKilledByOtherLayerUid: ''+autoTilesKilledByOtherLayerUid,
                tilePivotX: ''+tilePivotX,
                tilePivotY: ''+tilePivotY
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}
