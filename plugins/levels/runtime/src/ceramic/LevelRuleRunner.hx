package ceramic;

import ldtk.rules.ArrayRuleSource;
import ldtk.rules.AutoTileSink;
import ldtk.rules.RuleDef;
import ldtk.rules.RuleConst;
import ldtk.rules.RuleEngine;
import ldtk.rules.RuleOutside;
import ldtk.rules.RuleSource;
import ldtk.rules.RuleTarget;
import ldtk.rules.RuleTileset;

/**
 * Recomputes the auto tiles of an LDtk layer instance at runtime, with the same rule engine as the LDtk editor
 * (`ldtk.rules`), so that a modified IntGrid produces exactly the tiles the editor would produce.
 *
 * One runner per layer instance, kept on `LevelLayer.ruleRunner`. The engine, the IntGrid source,
 * the tile store and the rule list are created once and reused: recomputing does not allocate.
 *
 * When `incremental` is `true` (default), `compute()` only recomputes the cells around the IntGrid changes
 * made since the previous compute (the dirty rect tracked by `LevelLayer.setIntGrid()`, expanded by the
 * maximum rule radius), which gives exactly the same tiles as a full recompute. A full recompute happens when the
 * rules, the seed or the killing layer changed, or when the dirty rect cannot be trusted: several runners may read
 * the same IntGrid, so the rect is only cleared by `refreshAutoLayersUsingSource()` once every reader was refreshed.
 *
 * Typical use:
 * ```haxe
 * intGridLayer.setIntGrid(cx, cy, 1);
 * LevelRuleRunner.refreshAutoLayersUsingSource(level, intGridLayer, tilemapVisual);
 * ```
 *
 * ## The edge of a level
 *
 * A rule whose pattern goes out of the layer gets its `outOfBoundsValue` there, as in the LDtk editor. When the
 * world of the level has `rulesReadNeighbours` (default for a `.levels` file, not for a file that comes from LDtk),
 * it gets the real values of the same layer in the level that is there instead, if the two levels are on the same
 * grid: the tiles then match from a level to the next one. Where there is no level, or one that is not on the
 * same grid, `outOfBoundsValue` is used.
 *
 * A change next to the edge of a level changes the tiles of its neighbours: `refreshAutoLayersUsingSource()`
 * refreshes them too, and `refreshAutoLayersOfWorld()` does it for a whole world, after a level was moved or
 * resized for instance.
 */
class LevelRuleRunner implements RuleTarget {

    /**
     * The auto layer computed by this runner
     */
    public var layer(default, null):LevelLayer;

    /**
     * The layer providing the IntGrid values (the layer itself, or its auto source layer)
     */
    public var sourceLayer(default, null):LevelLayer;

    /**
     * Last computed tiles, indexed by cell (`ldtk.rules.CellTileBuffer`)
     */
    public var store(default, null):CellTileBuffer;

    /**
     * When `true`, `compute()` recomputes only the area of the IntGrid modified since the previous compute when possible
     */
    public var incremental:Bool = true;

    /**
     * `true` if the last `compute()` was a partial recompute (`false` after a full one)
     */
    public var lastComputeWasPartial(default, null):Bool = false;

    /**
     * Number of cells evaluated by the last `compute()` (0 when nothing had changed)
     */
    public var lastComputeCells(default, null):Int = 0;

    var engine:RuleEngine;
    var source:ArrayRuleSource;
    var around:LevelRuleAround;
    var lastAroundSignature:Int = 0;
    var tileset:LevelRuleTileset;
    var rulesEval:Array<RuleDef> = [];

    /** Whether one of the rules of `rulesEval` draws with a tileset of its own. */
    var rulesOwnTilesets:Bool = false;

    /** How many tiles each rule of `rulesEval` gave: only used to fill `autoLayerTilesets`. */
    var tilesByRule:Array<Int> = null;
    var rulesDirty:Bool = true;
    var optionalRules:Map<Int,Bool> = new Map();
    var lastIntGridVersion:Int = -1;
    var lastSeed:Int = 0;
    var killedDirty:Bool = false;
    var computedOnce:Bool = false;

    var killerLayer:LevelLayer = null;
    var killed:haxe.ds.Vector<Bool> = null;

    /**
     * Get (or create) the runner of a layer
     */
    public static function get(layer:LevelLayer):LevelRuleRunner {

        if (layer.ruleRunner == null) {
            layer.ruleRunner = new LevelRuleRunner(layer);
        }
        return layer.ruleRunner;

    }

    /**
     * Computes the tiles of every auto layer of every level: a `.levels` file does not store them.
     * Returns the number of layers computed.
     */
    public static function computeAll(levels:Levels):Int {

        var n = 0;
        if (levels == null || levels.worlds == null)
            return n;
        for (w in 0...levels.worlds.length) {
            var world = levels.worlds[w];
            if (world.levels == null)
                continue;
            for (l in 0...world.levels.length) {
                var level = world.levels[l];
                if (level.layerInstances == null)
                    continue;
                for (i in 0...level.layerInstances.length) {
                    var layer = level.layerInstances[i];
                    if (canRun(layer)) {
                        var runner = get(layer);
                        runner.compute();
                        runner.writeAutoLayerTiles();
                        n++;
                    }
                }
            }
        }
        return n;

    }

    /**
     * `true` if this layer has rules that can be computed at runtime
     */
    public static function canRun(layer:LevelLayer):Bool {

        var def = layer.def;
        if (def == null || def.ruleLayerDef == null || !def.ruleLayerDef.rulesCanBeUsed())
            return false;
        if (layer.tileset == null || layer.level == null)
            return false;
        var sourceLayer = resolveSourceLayer(layer);
        return sourceLayer != null && sourceLayer.intGrid != null && sourceLayer.def != null && sourceLayer.def.ruleLayerDef != null;

    }

    static function resolveSourceLayer(layer:LevelLayer):LevelLayer {

        if (layer.def.autoSourceLayerDefUid == -1)
            return layer;
        return findLayerByDefUid(layer.level, layer.def.autoSourceLayerDefUid);

    }

    static function findLayerByDefUid(level:Level, defUid:Int):LevelLayer {

        if (level == null || level.layerInstances == null)
            return null;
        for (i in 0...level.layerInstances.length) {
            var li = level.layerInstances[i];
            if (li.def != null && li.def.uid == defUid)
                return li;
        }
        return null;

    }

    function new(layer:LevelLayer) {

        this.layer = layer;
        sourceLayer = resolveSourceLayer(layer);
        source = new ArrayRuleSource(sourceLayer.intGrid, sourceLayer.cWid, sourceLayer.cHei, sourceLayer.def.ruleLayerDef.valueGroupUids);
        lastIntGridVersion = sourceLayer.intGridVersion;
        tileset = new LevelRuleTileset(layer.tileset);
        around = new LevelRuleAround(source, sourceLayer);
        engine = new RuleEngine(around, this, tileset);
        engine.outside = around;
        store = new CellTileBuffer();
        lastSeed = layer.seed;

        if (layer.def.autoTilesKilledByOtherLayerUid != -1) {
            killerLayer = findLayerByDefUid(layer.level, layer.def.autoTilesKilledByOtherLayerUid);
            updateKilledCells();
        }

    }

    /**
     * Call this when the optional rule groups of the layer or the level biome field changed
     */
    public function invalidateRules():Void {

        rulesDirty = true;

    }

    /**
     * Call this when the tiles of the layer killing auto tiles changed
     */
    public function updateKilledCells():Void {

        killedDirty = true;
        if (killerLayer == null || killerLayer.gridTiles == null) {
            killed = null;
            return;
        }
        var n = killerLayer.cWid * killerLayer.cHei;
        if (killed == null || killed.length != n)
            killed = new haxe.ds.Vector(n);
        for (i in 0...n)
            killed[i] = false;
        var gridSize = killerLayer.def.gridSize;
        var tiles = killerLayer.gridTiles;
        var i = 0;
        while (i + 6 < tiles.length) {
            var cx = Std.int(tiles[i + 2] / gridSize);
            var cy = Std.int(tiles[i + 3] / gridSize);
            if (cx >= 0 && cy >= 0 && cx < killerLayer.cWid && cy < killerLayer.cHei)
                killed[cx + cy * killerLayer.cWid] = true;
            i += 7;
        }

    }

    function updateRules():Void {

        optionalRules.clear();
        if (layer.optionalRules != null) {
            for (i in 0...layer.optionalRules.length)
                optionalRules.set(layer.optionalRules[i], true);
        }
        layer.def.ruleLayerDef.rulesInEvalOrder(biomeValues(), optionalRules, rulesEval);
        var reach = 1;
        rulesOwnTilesets = false;
        for (i in 0...rulesEval.length) {
            if (rulesEval[i].radius > reach) reach = rulesEval[i].radius;
            if (rulesEval[i].tileset != null) rulesOwnTilesets = true;
        }
        around.reach = reach;
        rulesDirty = false;

    }

    function biomeValues():Null<Array<String>> {

        var uid = layer.def.biomeFieldUid;
        if (uid == -1 || layer.level == null || layer.level.fieldInstances == null)
            return null;
        for (i in 0...layer.level.fieldInstances.length) {
            var fi = layer.level.fieldInstances[i];
            if (fi.defUid == uid) {
                var v:Dynamic = fi.value;
                if (v == null)
                    return null;
                if (Std.isOfType(v, Array)) {
                    var arr:Array<Dynamic> = v;
                    return [for (k in 0...arr.length) arr[k] == null ? null : Std.string(arr[k])];
                }
                return [Std.string(v)];
            }
        }
        return null;

    }

    /**
     * Compute the tiles of the layer into `store`: everything, or only the cells around the IntGrid changes made
     * since the previous compute when `incremental` is `true` and the dirty rect of the source layer can be used.
     * Does nothing if nothing changed since the previous compute.
     */
    public function compute():CellTileBuffer {

        var seed = layer.seed;
        var versionChanged = (sourceLayer.intGridVersion != lastIntGridVersion);
        var needFull = !computedOnce || !incremental || rulesDirty || killedDirty || seed != lastSeed;

        if (rulesDirty)
            updateRules();

        // What is around the layer, in the levels next to it
        around.update();
        var aroundChanged = around.signature != lastAroundSignature;
        lastAroundSignature = around.signature;

        if (!needFull && !versionChanged && !aroundChanged) {
            lastComputeCells = 0;
            lastComputeWasPartial = true;
            return store;
        }

        var partial = !needFull
            && (!versionChanged || (sourceLayer.intGridDirtyLeft >= 0
            && sourceLayer.intGridDirtySinceVersion <= lastIntGridVersion));

        if (partial) {
            lastComputeCells = 0;
            if (versionChanged) {
                var left = sourceLayer.intGridDirtyLeft;
                var top = sourceLayer.intGridDirtyTop;
                var wid = sourceLayer.intGridDirtyRight - left + 1;
                var hei = sourceLayer.intGridDirtyBottom - top + 1;
                source.recountRect(left, top, wid, hei);
                lastComputeCells += engine.computeRect(store, rulesEval, left, top, wid, hei);
            }
            if (aroundChanged) {
                // Only the cells a pattern can reach the outside from
                var reach = around.reach;
                var wid = layer.cWid;
                var hei = layer.cHei;
                if (reach * 2 >= wid || reach * 2 >= hei) {
                    lastComputeCells += engine.computeRect(store, rulesEval, 0, 0, wid, hei);
                }
                else {
                    lastComputeCells += engine.computeRect(store, rulesEval, 0, 0, wid, reach);
                    lastComputeCells += engine.computeRect(store, rulesEval, 0, hei - reach, wid, reach);
                    lastComputeCells += engine.computeRect(store, rulesEval, 0, reach, reach, hei - reach * 2);
                    lastComputeCells += engine.computeRect(store, rulesEval, wid - reach, reach, reach, hei - reach * 2);
                }
            }
        }
        else {
            if (versionChanged)
                source.recount();
            lastComputeCells = engine.computeFull(store, rulesEval);
        }

        lastComputeWasPartial = partial;
        lastIntGridVersion = sourceLayer.intGridVersion;
        lastSeed = seed;
        killedDirty = false;
        computedOnce = true;
        return store;

    }

    /**
     * Write the last computed tiles into `layer.autoLayerTiles` (same stride 7 layout as when loaded from LDtk:
     * tile id, flip bits, x, y, source x, source y, alpha * 4096), reusing the existing array.
     * When a rule draws with a tileset of its own, `layer.autoLayerTilesets` is filled beside it.
     */
    public function writeAutoLayerTiles():Array<Int> {

        var out = layer.autoLayerTiles;
        if (out == null) {
            out = [];
            layer.autoLayerTiles = out;
        }
        store.writeDisplayOrder(out);
        if (rulesOwnTilesets) writeAutoLayerTilesets();
        else layer.autoLayerTilesets = null;
        return out;

    }

    /**
     * Fills `layer.autoLayerTilesets`, in the order `autoLayerTiles` was written in: the
     * tiles of the last rule first, and all the tiles of a rule have the same tileset.
     */
    function writeAutoLayerTilesets():Void {

        if (tilesByRule == null) tilesByRule = [];
        var count = rulesEval.length;
        for (ri in 0...count) tilesByRule[ri] = 0;
        var records = store.records;
        for (cid in 0...store.cellCount) {
            var i = store.cellHead(cid);
            while (i >= 0) {
                var ri = records[i];
                if (ri >= 0 && ri < count) tilesByRule[ri]++;
                i = store.recordNext(i);
            }
        }

        var out = layer.autoLayerTilesets;
        if (out == null) {
            out = [];
            layer.autoLayerTilesets = out;
        }
        var n = 0;
        var ri = count - 1;
        while (ri >= 0) {
            var own = rulesEval[ri].tileset;
            var tileset:LevelTileset = own != null ? (cast own : LevelRuleTileset).tileset : null;
            // (the tileset of the layer is left out, as for a rule that names none)
            if (tileset == layer.tileset) tileset = null;
            for (_ in 0...tilesByRule[ri]) out[n++] = tileset;
            ri--;
        }
        if (out.length > n) out.resize(n);

    }

    /**
     * The last computed tiles, as an LDtk project stores them in the `autoLayerTiles` of a
     * layer and in the same order: each tile is given to `add` with the uid of its rule.
     */
    public function eachTileInFileOrder(add:(ruleUid:Int, coordId:Int, tileId:Int, flips:Int, x:Int, y:Int, srcX:Int, srcY:Int, alpha:Float)->Void):Void {

        var records = store.records;

        // Records of each rule, cell after cell
        var byRule:Array<Array<Int>> = [for (i in 0...rulesEval.length) null];
        for (cid in 0...store.cellCount) {
            var i = store.cellHead(cid);
            while (i >= 0) {
                var ri = records[i];
                if (ri >= 0 && ri < byRule.length) {
                    if (byRule[ri] == null) byRule[ri] = [];
                    byRule[ri].push(cid);
                    byRule[ri].push(i);
                }
                i = store.recordNext(i);
            }
        }

        // Last rule first, as tiles are displayed
        var ri = byRule.length - 1;
        while (ri >= 0) {
            var list = byRule[ri];
            if (list != null) {
                var uid = rulesEval[ri].uid;
                var n = 0;
                while (n < list.length) {
                    var i = list[n + 1];
                    add(uid, list[n], records[i + 1], records[i + 2], records[i + 3], records[i + 4], records[i + 5], records[i + 6], records[i + 7] / 4096);
                    n += 2;
                }
            }
            ri--;
        }

    }

    /**
     * Recompute the auto tiles of a layer from its current IntGrid, update `autoLayerTiles`, refresh the
     * `TilemapLayerData` and mark the layers of `tilemap` displaying it as dirty.
     * Returns `false` if the layer has no usable rules.
     */
    public static function refreshAutoLayer(layer:LevelLayer, ?tilemap:Tilemap):Bool {

        if (!canRun(layer))
            return false;

        var runner = get(layer);
        runner.compute();
        runner.writeAutoLayerTiles();

        if (layer.ceramicLayer != null) {
            LevelsParser.refreshAutoLayerData(layer);
            if (tilemap != null) {
                for (i in 0...tilemap.layers.length) {
                    var tilemapLayer = tilemap.layers[i];
                    if (tilemapLayer.layerData == layer.ceramicLayer)
                        tilemapLayer.contentDirty = true;
                }
            }
        }
        return true;

    }

    /**
     * Refresh every auto layer of `level` that reads the IntGrid of `intGridLayer` (including itself if it is an auto layer),
     * then forget the pending IntGrid changes of `intGridLayer` (every reader has seen them).
     * The levels next to this one are refreshed too where their rules read it (see `refreshAutoLayersOfWorld()`).
     * @param around If given, receives the layers of the other levels whose tiles were computed again
     * @return The number of refreshed layers of `level`
     */
    public static function refreshAutoLayersUsingSource(level:Level, intGridLayer:LevelLayer, ?tilemap:Tilemap, ?around:Array<LevelLayer>):Int {

        if (level == null || level.layerInstances == null)
            return 0;
        var n = 0;
        for (i in 0...level.layerInstances.length) {
            var li = level.layerInstances[i];
            if (li.def == null)
                continue;
            var readsSource = (li == intGridLayer) || (intGridLayer.def != null && li.def.autoSourceLayerDefUid == intGridLayer.def.uid);
            if (readsSource && refreshAutoLayer(li, tilemap))
                n++;
        }
        intGridLayer.clearIntGridDirtyRect();
        // The levels next to this one read it at their edges
        if (level.world != null && level.world.rulesReadNeighbours)
            refreshAutoLayersOfWorld(level.world, level, around);
        return n;

    }

    /**
     * Computes again the auto layers of a world whose tiles depend on what changed in the levels next to them:
     * after the IntGrid of a level changed near its edge, or after a level was moved, resized, added or removed.
     * A layer that has nothing to compute again is left as it is, which costs little.
     * @param except A level to leave out: the one that was refreshed already
     * @param changed If given, receives the layers whose tiles were computed again. A visual that shows one of
     *                them without listening to its `TilemapLayerData` must be marked dirty
     * @return The number of layers computed again
     */
    public static function refreshAutoLayersOfWorld(world:LevelWorld, ?except:Level, ?changed:Array<LevelLayer>):Int {

        var n = 0;
        if (world == null || world.levels == null)
            return n;
        for (l in 0...world.levels.length) {
            var level = world.levels[l];
            if (level == except || level.layerInstances == null)
                continue;
            for (i in 0...level.layerInstances.length) {
                var layer = level.layerInstances[i];
                // Computed for the first time when its level is loaded
                if (layer.ruleRunner == null || !canRun(layer))
                    continue;
                var runner = layer.ruleRunner;
                runner.compute();
                if (runner.lastComputeCells > 0) {
                    runner.writeAutoLayerTiles();
                    if (layer.ceramicLayer != null)
                        LevelsParser.refreshAutoLayerData(layer);
                    if (changed != null)
                        changed.push(layer);
                    n++;
                }
            }
        }
        return n;

    }

    // RuleTarget implementation

    public function getSeed():Int return layer.seed;
    public function getGridSize():Int return layer.def.gridSize;
    public function getTilePivotX():Float return layer.def.tileAnchorX;
    public function getTilePivotY():Float return layer.def.tileAnchorY;
    public function getWidth():Int return layer.cWid;
    public function getHeight():Int return layer.cHei;

    public function isCellKilled(cx:Int, cy:Int):Bool {

        return killed != null && cx >= 0 && cy >= 0 && cx < killerLayer.cWid && cy < killerLayer.cHei && killed[cx + cy * killerLayer.cWid];

    }

}

/**
 * `ldtk.rules.RuleTileset` over an LDtk tileset definition.
 * Opacity uses the LDtk cached pixel data when available, for parity with the editor's break-on-match results.
 */
class LevelRuleTileset implements RuleTileset {

    public var tileset:LevelTileset;

    public function new(tileset:LevelTileset) {

        this.tileset = tileset;

    }

    /** The one shared by the rules that name this tileset: created the first time it is asked for. */
    public static function of(tileset:LevelTileset):LevelRuleTileset {

        if (tileset.ruleTileset == null) tileset.ruleTileset = new LevelRuleTileset(tileset);
        return tileset.ruleTileset;

    }

    public function getTileCx(tileId:Int):Int return tileId - tileset.cWid * Std.int(tileId / tileset.cWid);
    public function getTileCy(tileId:Int):Int return Std.int(tileId / tileset.cWid);
    public function getTileSourceX(tileId:Int):Int return tileset.padding + getTileCx(tileId) * (tileset.tileGridSize + tileset.spacing);
    public function getTileSourceY(tileId:Int):Int return tileset.padding + getTileCy(tileId) * (tileset.tileGridSize + tileset.spacing);

    public function isTileOpaque(tileId:Int):Bool {

        var opaqueTiles = tileset.opaqueTiles;
        if (opaqueTiles != null)
            return tileId >= 0 && tileId < opaqueTiles.length && opaqueTiles.charCodeAt(tileId) == '1'.code;
        return tileset.isTileOpaque(tileId);

    }

}

/**
 * The IntGrid a layer matches its rules against, with what is around it: the same layer in the levels that are
 * next to its own, when the world lets the rules read them (`LevelWorld.rulesReadNeighbours`).
 */
class LevelRuleAround implements RuleSource implements RuleOutside {

    /** How far out of the layer a pattern can reach, in cells: the biggest radius of the rules. */
    public var reach:Int = 1;

    /** Changes when what a pattern can read around the layer changes. `0` when there is nothing around. */
    public var signature(default, null):Int = 0;

    var inner:ArrayRuleSource;

    var layer:LevelLayer;

    /** The layers around, with where each one starts in the cells of this layer. */
    var layers:Array<LevelLayer> = [];

    var lefts:Array<Int> = [];

    var tops:Array<Int> = [];

    var count:Int = 0;

    /** The values, and the groups of values, a pattern can read around the layer. */
    var values:Map<Int, Bool> = new Map();

    public function new(inner:ArrayRuleSource, layer:LevelLayer) {

        this.inner = inner;
        this.layer = layer;

    }

    /** Looks for the layers around, and computes `signature`. */
    public function update():Void {

        count = 0;
        var level = layer.level;
        var world = level != null ? level.world : null;
        if (world == null || !world.rulesReadNeighbours || world.levels == null
            || (world.worldLayout != Free && world.worldLayout != GridVania) || layer.def == null) {
            if (signature != 0) values.clear();
            signature = 0;
            return;
        }

        values.clear();
        var grid = layer.def.gridSize;
        var originX = level.worldX + layer.pxTotalOffsetX;
        var originY = level.worldY + layer.pxTotalOffsetY;
        var wid = layer.cWid;
        var hei = layer.cHei;
        var hash = 0;
        var far = (reach + 1) * grid + Math.abs(layer.pxTotalOffsetX) + Math.abs(layer.pxTotalOffsetY);
        for (l in 0...world.levels.length) {
            var other = world.levels[l];
            if (other == level || other.worldDepth != level.worldDepth || other.layerInstances == null)
                continue;
            // Too far for a pattern to reach it: most levels of a big world
            if (other.worldX > level.worldX + level.pxWid + far || other.worldX + other.pxWid < level.worldX - far
                || other.worldY > level.worldY + level.pxHei + far || other.worldY + other.pxHei < level.worldY - far)
                continue;
            for (i in 0...other.layerInstances.length) {
                var li = other.layerInstances[i];
                if (li.def == null || li.def.uid != layer.def.uid || li.intGrid == null)
                    continue;
                var dx = other.worldX + li.pxTotalOffsetX - originX;
                var dy = other.worldY + li.pxTotalOffsetY - originY;
                // Not on the same grid: its cells are not the ones of this layer
                if (dx % grid != 0 || dy % grid != 0)
                    break;
                var left = Std.int(dx / grid);
                var top = Std.int(dy / grid);
                // The part of it a pattern can reach
                var fromX = left > -reach ? left : -reach;
                var toX = left + li.cWid < wid + reach ? left + li.cWid : wid + reach;
                var fromY = top > -reach ? top : -reach;
                var toY = top + li.cHei < hei + reach ? top + li.cHei : hei + reach;
                if (fromX >= toX || fromY >= toY)
                    break;
                if (count < layers.length) {
                    layers[count] = li;
                    lefts[count] = left;
                    tops[count] = top;
                }
                else {
                    layers.push(li);
                    lefts.push(left);
                    tops.push(top);
                }
                count++;
                hash = (hash * 31 + left) | 0;
                hash = (hash * 31 + top) | 0;
                var grid = li.intGrid;
                for (cy in fromY...toY) {
                    for (cx in fromX...toX) {
                        // The cells of this layer are not around it
                        if (cx >= 0 && cy >= 0 && cx < wid && cy < hei)
                            continue;
                        var v = grid[(cx - left) + (cy - top) * li.cWid];
                        hash = (hash * 31 + v) | 0;
                        if (v != 0 && !values.exists(v)) {
                            values.set(v, true);
                            var groupUid = inner.getGroupUidOfValue(v);
                            if (groupUid >= 0)
                                values.set(RuleConst.ruleValueFromGroupUid(groupUid), true);
                        }
                    }
                }
                break;
            }
        }
        // Never the value of a layer with nothing around
        signature = count > 0 ? (hash == 0 ? 1 : hash) : 0;

    }

    public function getIntGridOutside(cx:Int, cy:Int):Int {

        for (i in 0...count) {
            var li = layers[i];
            var x = cx - lefts[i];
            var y = cy - tops[i];
            if (x >= 0 && y >= 0 && x < li.cWid && y < li.cHei)
                return li.intGrid[x + y * li.cWid];
        }
        return -1;

    }

    public function getWidth():Int return inner.getWidth();

    public function getHeight():Int return inner.getHeight();

    public function getIntGrid(cx:Int, cy:Int):Int return inner.getIntGrid(cx, cy);

    public function getGroupUidOfValue(v:Int):Int return inner.getGroupUidOfValue(v);

    public function containsIntGridValueOrGroup(v:Int):Bool {

        return inner.containsIntGridValueOrGroup(v) || (count > 0 && values.exists(v));

    }

    public function hasIntGridValueInArea(v:Int, cx:Int, cy:Int):Bool {

        if (inner.hasIntGridValueInArea(v, cx, cy))
            return true;
        // Asked out of the layer by a pattern that reaches there
        return count > 0 && (cx < 0 || cy < 0 || cx >= inner.cWid || cy >= inner.cHei) && values.exists(v);

    }

}
