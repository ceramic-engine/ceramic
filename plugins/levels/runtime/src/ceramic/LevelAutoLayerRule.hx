package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;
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
     * X anchor of a tile stamp (0-1): the point of the stamp put on its cell
     */
    public var anchorX:Float;

    /**
     * Y anchor of a tile stamp (0-1)
     */
    public var anchorY:Float;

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
     * Unique Int name
     */
    @:allow(ceramic)
    var uid:Int;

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

    public function new(?node:LevelsJsonObject, ?reading:LevelsReading, firstTile:Int = 0) {

        if (node != null && reading != null) {
            active = reading.bool(node, 'active', true);
            breakOnMatch = reading.bool(node, 'breakOnMatch', true);
            chance = reading.float(node, 'chance', 1);
            checker = LevelCheckerMode.fromString(reading.text(node, 'checker', 'None'));
            flipX = reading.bool(node, 'flipX', false);
            flipY = reading.bool(node, 'flipY', false);
            outOfBoundsValue = reading.int(node, 'outOfBoundsValue', -1);
            pattern = LevelsHelpers.toIntArray(node.get('pattern'));

            // Every cell has its other conditions, a list that is empty when there is none
            final rawPatternAlt:Array<Dynamic> = node.get('patternAlt');
            if (rawPatternAlt != null) {
                patternAlt = [for (i in 0...rawPatternAlt.length) rawPatternAlt[i] != null ? LevelsHelpers.toIntArray(rawPatternAlt[i]) : []];
            }
            else {
                patternAlt = pattern != null ? [for (i in 0...pattern.length) []] : [];
            }
            perlinActive = reading.bool(node, 'perlinActive', false);
            perlinOctaves = reading.float(node, 'perlinOctaves', 2);
            perlinScale = reading.float(node, 'perlinScale', 0.2);
            final ownPerlinSeed:Dynamic = node.get('perlinSeed');
            perlinSeed = ownPerlinSeed;
            anchorX = reading.float(node, 'anchorX', 0);
            anchorY = reading.float(node, 'anchorY', 0);
            size = Std.int(node.get('size'));
            final tileModeName = reading.text(node, 'tileMode', 'Single');
            tileMode = LevelTileMode.fromString(tileModeName);
            tileRandomFlipX = reading.bool(node, 'tileRandomFlipX', false);
            tileRandomFlipY = reading.bool(node, 'tileRandomFlipY', false);

            // The tiles: one tile for each choice, or a rectangle of tiles put down together (a stamp)
            // (`firstTile`: where the tiles of the rule start in the tileset of its layer, for a group of a file of
            // before that names another tileset)
            tileRectsIds = [for (rect in reading.list(node.get('tiles'))) LevelsHelpers.toIntArray(rect)];
            if (firstTile != 0) {
                for (rect in tileRectsIds) {
                    for (i in 0...rect.length) rect[i] += firstTile;
                }
            }
            tileIds = [];
            for (rect in tileRectsIds) {
                for (tid in rect) tileIds.push(tid);
            }

            uid = reading.ruleUids.get(node);
            xModulo = reading.int(node, 'xModulo', 1);
            xOffset = reading.int(node, 'xOffset', 0);
            yModulo = reading.int(node, 'yModulo', 1);
            yOffset = reading.int(node, 'yOffset', 0);

            // The rule as the engine takes it: the engine is the one of LDtk, and reads a rule under the names LDtk writes
            final given:haxe.DynamicAccess<Dynamic> = {};
            given.set('uid', uid);
            given.set('active', active);
            given.set('size', size);
            given.set('tileRectsIds', tileRectsIds);
            given.set('alpha', reading.float(node, 'alpha', 1));
            given.set('chance', chance);
            given.set('breakOnMatch', breakOnMatch);
            given.set('pattern', pattern);
            given.set('patternAlt', rawPatternAlt != null ? LevelsJson.toDynamic(rawPatternAlt) : null);
            given.set('flipX', flipX);
            given.set('flipY', flipY);
            given.set('tileRandomFlipX', tileRandomFlipX);
            given.set('tileRandomFlipY', tileRandomFlipY);
            given.set('xModulo', xModulo);
            given.set('yModulo', yModulo);
            given.set('xOffset', xOffset);
            given.set('yOffset', yOffset);
            given.set('tileXOffset', reading.int(node, 'tileXOffset', 0));
            given.set('tileYOffset', reading.int(node, 'tileYOffset', 0));
            given.set('tileRandomXMin', reading.int(node, 'tileRandomXMin', 0));
            given.set('tileRandomXMax', reading.int(node, 'tileRandomXMax', 0));
            given.set('tileRandomYMin', reading.int(node, 'tileRandomYMin', 0));
            given.set('tileRandomYMax', reading.int(node, 'tileRandomYMax', 0));
            given.set('checker', reading.text(node, 'checker', 'None'));
            given.set('tileMode', tileModeName);
            // The rule engine of LDtk names the anchor of a stamp its pivot
            given.set('pivotX', anchorX);
            given.set('pivotY', anchorY);
            given.set('outOfBoundsValue', node.get('outOfBoundsValue'));
            given.set('perlinActive', perlinActive);
            if (ownPerlinSeed != null) given.set('perlinSeed', ownPerlinSeed);
            given.set('perlinScale', perlinScale);
            given.set('perlinOctaves', reading.int(node, 'perlinOctaves', 2));
            rule = ldtk.rules.RuleDef.fromJson(cast given);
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
                anchorX: ''+anchorX,
                anchorY: ''+anchorY,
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
