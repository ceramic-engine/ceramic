package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

/**
 * This complex section isn't meant to be used by game devs according to LDtk documentation,
 * but Ceramic auto-tiling rules can be generated from these so they may still be useful for us
 * if we want to edit a map in game while still fully working auto-layer rules from LDtk.
 * The use of this is opt-in. Default map loading is using already resolved tiles.
 */
class LevelAutoLayerRule {

    /**
     * If `false`, the rule effect isn't applied, and no tiles are generated.
     */
    public var active:Bool;

    /**
     * When `true`, the rule will prevent other rules to be applied in the same cell if it matches (`true` by default).
     */
    public var breakOnMatch:Bool = true;

    /**
     * Chances for this rule to be applied (0 to 1)
     */
    public var chance:Float;

    /**
     * Checker mode
     */
    public var checker:LevelCheckerMode;

    /**
     * If `true`, allow rule to be matched by flipping its pattern horizontally
     */
    public var flipX:Bool;

    /**
     * If `true`, allow rule to be matched by flipping its pattern vertically
     */
    public var flipY:Bool;

    /**
     * Default IntGrid value when checking cells outside of level bounds
     */
    public var outOfBoundsValue:Int;

    /**
     * Rule pattern (size x size). Each cell holds its first condition:
     * 0 = ignored, +v = IntGrid value v required, -v = value v forbidden (see `patternAlt` for extra conditions).
     */
    public var pattern:Array<Int>;

    /**
     * Extra conditions per pattern cell (same size and order as `pattern`, same value encoding).
     * Each entry is an empty array when the cell has a single condition.
     * A cell matches if (it has no required value, or the cell value is one of the required values)
     * AND (the cell value is none of the forbidden values).
     * (added in LDtk 1.5.4)
     */
    public var patternAlt:Array<Array<Int>>;

    /**
     * If `true`, enable Perlin filtering to only apply rule on specific random area
     */
    public var perlinActive:Bool;

    public var perlinOctaves:Float;

    public var perlinScale:Float;

    public var perlinSeed:Float;

    /**
     * X pivot of a tile stamp (0-1)
     */
    public var pivotX:Float;

    /**
     * Y pivot of a tile stamp (0-1)
     */
    public var pivotY:Float;

    /**
     * Pattern width & height. Should only be 1,3,5 or 7.
     */
    public var size:Int;

    /**
     * Array of all the tile IDs, flattened from `tileRectsIds`.
     * Deprecated in LDtk 1.5.0 in favor of `tileRectsIds`, but still filled for convenience.
     */
    public var tileIds:Array<Int>;

    /**
     * Array containing all the possible tile IDs rectangles (picked randomly).
     * Each entry is a list of tile IDs: a single tile in `Single` tile mode, or a rectangle of tiles in `Stamp` tile mode.
     * (added in LDtk 1.5.0, replaces `tileIds`)
     */
    public var tileRectsIds:Array<Array<Int>>;

    /**
     * If `true`, the tile(s) rendered by this rule can be randomly flipped horizontally.
     * This doesn't affect the pattern matching (see `flipX` for that).
     * The resulting flips are already baked in the `autoLayerTiles` flip bits.
     * (added in LDtk 1.5.4)
     */
    public var tileRandomFlipX:Bool = false;

    /**
     * If `true`, the tile(s) rendered by this rule can be randomly flipped vertically.
     * This doesn't affect the pattern matching (see `flipY` for that).
     * The resulting flips are already baked in the `autoLayerTiles` flip bits.
     * (added in LDtk 1.5.4)
     */
    public var tileRandomFlipY:Bool = false;

    /**
     * Defines how `tileRectsIds` array is used
     */
    public var tileMode:LevelTileMode;

    /**
     * Unique Int identifier
     */
    public var uid:Int;

    /**
     * X cell coord modulo
     */
    public var xModulo:Int;

    /**
     * X cell start offset
     */
    public var xOffset:Int;

    /**
     * Y cell coord modulo
     */
    public var yModulo:Int;

    /**
     * Y cell start offset
     */
    public var yOffset:Int;

    /**
     * This rule as used by the LDtk rule engine (`ldtk.rules.RuleEngine`), to recompute auto-layer tiles at runtime.
     */
    public var rule:ldtk.rules.RuleDef = null;

    public function new(?json:DynamicAccess<Dynamic>) {

        if (json != null) {
            active = json.get('active');
            breakOnMatch = json.get('breakOnMatch');
            chance = json.get('chance');
            checker = LevelCheckerMode.fromString(json.get('checker'));
            flipX = json.get('flipX');
            flipY = json.get('flipY');
            outOfBoundsValue = json.get('outOfBoundsValue') != null ? Std.int(json.get('outOfBoundsValue')) : -1;
            pattern = LevelsHelpers.toIntArray(json.get('pattern'));

            var rawPatternAlt:Array<Dynamic> = json.get('patternAlt');
            if (rawPatternAlt != null) {
                patternAlt = [for (i in 0...rawPatternAlt.length) rawPatternAlt[i] != null ? LevelsHelpers.toIntArray(rawPatternAlt[i]) : []];
            }
            else {
                patternAlt = pattern != null ? [for (i in 0...pattern.length) []] : [];
            }
            perlinActive = json.get('perlinActive');
            perlinOctaves = json.get('perlinOctaves');
            perlinScale = json.get('perlinScale');
            perlinSeed = json.get('perlinSeed');
            pivotX = json.get('pivotX');
            pivotY = json.get('pivotY');
            size = Std.int(json.get('size'));
            tileMode = LevelTileMode.fromString(json.get('tileMode'));
            tileRandomFlipX = json.get('tileRandomFlipX') == true;
            tileRandomFlipY = json.get('tileRandomFlipY') == true;

            var rawTileRectsIds:Array<Dynamic> = json.get('tileRectsIds');
            var rawTileIds:Array<Dynamic> = json.get('tileIds');
            if (rawTileRectsIds != null) {
                tileRectsIds = [for (i in 0...rawTileRectsIds.length) LevelsHelpers.toIntArray(rawTileRectsIds[i])];
                if (rawTileIds != null) {
                    tileIds = LevelsHelpers.toIntArray(rawTileIds);
                }
                else {
                    // Rebuild the deprecated flat list from the rectangles
                    tileIds = [];
                    for (rect in tileRectsIds) {
                        for (tid in rect) {
                            tileIds.push(tid);
                        }
                    }
                }
            }
            else if (rawTileIds != null) {
                // Pre-1.5.0 project: derive rectangles from the flat list, depending on tile mode
                tileIds = LevelsHelpers.toIntArray(rawTileIds);
                tileRectsIds = tileMode == Stamp ? [tileIds.copy()] : [for (tid in tileIds) [tid]];
            }
            else {
                tileIds = [];
                tileRectsIds = [];
            }
            uid = Std.int(json.get('uid'));
            xModulo = Std.int(json.get('xModulo'));
            xOffset = Std.int(json.get('xOffset'));
            yModulo = Std.int(json.get('yModulo'));
            yOffset = Std.int(json.get('yOffset'));

            // The same rule, as understood by the LDtk rule engine (`ldtk.rules`)
            rule = ldtk.rules.RuleDef.fromJson(cast json);
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelAutoLayerRule' + LevelsHelpers.objectToString({
                active: ''+active,
                breakOnMatch: ''+breakOnMatch,
                chance: ''+chance,
                checker: ''+checker,
                flipX: ''+flipX,
                flipY: ''+flipY,
                outOfBoundsValue: ''+outOfBoundsValue,
                pattern: ''+pattern,
                patternAlt: ''+patternAlt,
                perlinActive: ''+perlinActive,
                perlinOctaves: ''+perlinOctaves,
                perlinScale: ''+perlinScale,
                perlinSeed: ''+perlinSeed,
                pivotX: ''+pivotX,
                pivotY: ''+pivotY,
                size: ''+size,
                tileIds: ''+tileIds,
                tileRectsIds: ''+tileRectsIds,
                tileRandomFlipX: ''+tileRandomFlipX,
                tileRandomFlipY: ''+tileRandomFlipY,
                tileMode: ''+tileMode,
                uid: ''+uid,
                xModulo: ''+xModulo,
                xOffset: ''+xOffset,
                yModulo: ''+yModulo,
                yOffset: ''+yOffset
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}
