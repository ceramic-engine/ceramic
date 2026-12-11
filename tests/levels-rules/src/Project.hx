package;

import ceramic.App;
import ceramic.Assets;
import ceramic.Entity;
import ceramic.InitSettings;
import ceramic.Level;
import ceramic.LevelLayer;
import ceramic.LevelRuleRunner;
import ceramic.Levels;
import haxe.DynamicAccess;
import ldtk.rules.RuleDef;

/**
 * Checks that the rule engine gives the auto tiles stored in a file written
 * by the LDtk editor (see `check.sh`).
 *
 * Each auto layer of each level ends in one of these cases:
 *
 * - identical: same tiles, in the same order;
 * - reordered: same tiles in each cell, written in another order;
 * - random: the cells that differ all hold a tile of a rule that draws
 *   something at random. The stored tiles may come from an older way of
 *   drawing, so this is reported and is not a failure;
 * - different: a cell differs and no random rule explains it. A failure.
 */
class Project extends Entity {

    var layers = 0;

    var identical = 0;

    var reordered = 0;

    var random = 0;

    var failures = 0;

    /**
     * The auto layers the engine computes as stored, by `world/level/layer` indexes
     */
    var identicalLayers = new Map<String,Bool>();

    var exportedLayers = 0;

    var exportFailures = 0;

    var assets:Assets;

    function new(settings:InitSettings) {

        super();

        settings.targetWidth = 320;
        settings.targetHeight = 240;

        App.app.onceReady(this, ready);

    }

    function ready() {

        assets = new Assets();
        assets.add('text:reference');
        assets.onceComplete(this, success -> {
            try {
                if (!success) fail('file not loaded');
                else compare(assets.text('reference'));
            }
            catch (e:Dynamic) {
                fail('uncaught: $e');
            }
            finish();
        });
        assets.load();

        // Never hangs: a load that does not end is a failure
        ceramic.Timer.delay(this, 60.0, () -> {
            fail('timed out');
            finish();
        });

    }

    function compare(text:String):Void {

        final json:DynamicAccess<Dynamic> = haxe.Json.parse(text);
        // The plugin reads levels files: the project is converted, and what its rules give is compared with what the project stores
        final levels = new Levels(ceramic.LevelsFormat.fromLdtk(ceramic.LevelsJson.parse(text)));

        final rawWorlds:Array<Dynamic> = json.get('worlds');
        final multipleWorlds = rawWorlds != null && rawWorlds.length > 0;

        for (w in 0...levels.worlds.length) {
            final world = levels.worlds[w];
            final rawLevels:Array<Dynamic> = multipleWorlds ? rawWorlds[w].levels : json.get('levels');
            for (l in 0...world.levels.length) {
                final level = world.levels[l];
                final rawLayers:Array<Dynamic> = rawLevels[l].layerInstances;
                if (level.layerInstances == null || rawLayers == null) {
                    fail('${level.identifier}: no layers in the file (external level?)');
                    continue;
                }
                for (i in 0...level.layerInstances.length) {
                    final layer = level.layerInstances[i];
                    if (!LevelRuleRunner.canRun(layer)) continue;
                    final before = identical;
                    compareLayer(level, layer, rawLayers[i].autoLayerTiles);
                    if (identical > before) identicalLayers.set('$w/$l/$i', true);
                }
                partialSameAsFull(level);
            }
        }

        exportedSameAsStored(text, json, levels);

    }

    /**
     * The file converted to a `.levels` document, then written back as an
     * LDtk project: an auto layer the engine computes as stored comes back
     * with the tiles of the file, each with its rule, in the same order.
     */
    function exportedSameAsStored(text:String, json:DynamicAccess<Dynamic>, levels:Levels):Void {

        if (json.get('externalLevels') == true) {
            App.app.logger.info('rules: export not checked (levels in files of their own)');
            return;
        }

        final doc = ceramic.LevelsFormat.fromLdtk(ceramic.LevelsJson.parse(text));
        final exportedDoc = ceramic.LevelsExport.toLdtk(doc, levels);
        // The project written back, kept when a path is given: an LDtk project a game runs on
        #if (sys || nodejs)
        final keptAt = Sys.getEnv('LEVELS_RULES_EXPORT');
        if (keptAt != null && keptAt != '') {
            sys.io.File.saveContent(keptAt, ceramic.LevelsJson.print(exportedDoc));
            App.app.logger.info('rules: export written to ' + keptAt);
        }
        #end
        final exported:DynamicAccess<Dynamic> = ceramic.LevelsJson.toDynamic(exportedDoc);

        final rawWorlds:Array<Dynamic> = json.get('worlds');
        final multipleWorlds = rawWorlds != null && rawWorlds.length > 0;
        final outWorlds:Array<Dynamic> = exported.get('worlds');

        for (w in 0...levels.worlds.length) {
            final rawLevels:Array<Dynamic> = multipleWorlds ? rawWorlds[w].levels : json.get('levels');
            final outLevels:Array<Dynamic> = multipleWorlds ? outWorlds[w].levels : exported.get('levels');
            for (l in 0...rawLevels.length) {
                final rawLayers:Array<Dynamic> = rawLevels[l].layerInstances;
                final outLayers:Array<Dynamic> = outLevels[l].layerInstances;
                for (i in 0...rawLayers.length) {
                    if (!identicalLayers.exists('$w/$l/$i')) continue;
                    exportedLayers++;
                    final stored:Array<Dynamic> = rawLayers[i].autoLayerTiles;
                    final written:Array<Dynamic> = outLayers[i].autoLayerTiles;
                    var same = written != null && stored.length == written.length;
                    if (same) {
                        for (n in 0...stored.length) {
                            final a = stored[n];
                            final b = written[n];
                            final alphaA:Null<Float> = a.a;
                            final alphaB:Null<Float> = b.a;
                            if (a.px[0] != b.px[0] || a.px[1] != b.px[1] || a.src[0] != b.src[0] || a.src[1] != b.src[1] || a.f != b.f || a.t != b.t
                                || a.d[0] != b.d[0] || a.d[1] != b.d[1]
                                || Math.round((alphaA != null ? alphaA : 1.0) * 4096) != Math.round((alphaB != null ? alphaB : 1.0) * 4096)) {
                                same = false;
                                break;
                            }
                        }
                    }
                    if (!same) {
                        exportFailures++;
                        fail('export: ${rawLevels[l].identifier}.${rawLayers[i].__identifier}: the tiles written are not the tiles of the file');
                    }
                }
            }
        }

    }

    function compareLayer(level:Level, layer:LevelLayer, rawTiles:Array<Dynamic>):Void {

        layers++;
        final name = '${level.identifier}.${layer.def.identifier}';

        // What the project holds, as seven numbers a tile (the way the plugin keeps tiles) and cell by cell
        final stored:Array<Int> = [];
        if (rawTiles != null) {
            for (tile in rawTiles) {
                final a:Null<Float> = tile.a;
                stored.push(Std.int(tile.t));
                stored.push(Std.int(tile.f));
                stored.push(Std.int(tile.px[0]));
                stored.push(Std.int(tile.px[1]));
                stored.push(Std.int(tile.src[0]));
                stored.push(Std.int(tile.src[1]));
                stored.push(Math.round((a != null ? a : 1.0) * 4096));
            }
        }
        final storedByCell = new Map<Int,Array<String>>();
        final storedRulesByCell = new Map<Int,Array<Int>>();
        if (rawTiles != null) {
            for (tile in rawTiles) {
                final d:Array<Int> = tile.d;
                final a:Null<Float> = tile.a;
                push(storedByCell, d[1], tileKey(tile.t, tile.f, tile.px[0], tile.px[1], tile.src[0], tile.src[1], Math.round((a != null ? a : 1.0) * 4096)));
                pushInt(storedRulesByCell, d[1], d[0]);
            }
        }

        // What the engine gives
        final runner = LevelRuleRunner.get(layer);
        runner.incremental = false;
        final store = runner.compute();
        final computed = runner.writeAutoLayerTiles().copy();

        if (sameInts(stored, computed)) {
            identical++;
            return;
        }

        final rules:Array<RuleDef> = @:privateAccess runner.rulesEval;
        final rulesByUid = new Map<Int,RuleDef>();
        for (rule in rules) rulesByUid.set(rule.uid, rule);

        final computedByCell = new Map<Int,Array<String>>();
        final computedRulesByCell = new Map<Int,Array<Int>>();
        for (cell in 0...store.cellCount) {
            var i = store.cellHead(cell);
            while (i >= 0) {
                final r = store.records;
                push(computedByCell, cell, tileKey(r[i + 1], r[i + 2], r[i + 3], r[i + 4], r[i + 5], r[i + 6], r[i + 7]));
                pushInt(computedRulesByCell, cell, rules[r[i]].uid);
                i = store.recordNext(i);
            }
        }

        var differing = 0;
        var unexplained = 0;
        final examples:Array<String> = [];
        final cells = new Map<Int,Bool>();
        for (cell in storedByCell.keys()) cells.set(cell, true);
        for (cell in computedByCell.keys()) cells.set(cell, true);
        for (cell in cells.keys()) {
            final a = sorted(storedByCell.get(cell));
            final b = sorted(computedByCell.get(cell));
            if (a.join('|') == b.join('|')) continue;
            differing++;
            if (!hasRandomRule(storedRulesByCell.get(cell), rulesByUid) && !hasRandomRule(computedRulesByCell.get(cell), rulesByUid)) {
                unexplained++;
                final cx = cell % layer.cWid;
                final cy = Std.int(cell / layer.cWid);
                examples.push('cell $cx,$cy stored [${a.join(' ')}] rules ${storedRulesByCell.get(cell)} computed [${b.join(' ')}] rules ${computedRulesByCell.get(cell)}');
            }
        }

        if (differing == 0) {
            reordered++;
            App.app.logger.info('rules: $name: reordered (same tiles in each cell, ${Std.int(stored.length / 7)} tiles)');
        }
        else if (unexplained == 0) {
            random++;
            App.app.logger.info('rules: $name: random ($differing cells differ, all with a rule that draws at random)');
        }
        else {
            fail('rules: $name: different ($unexplained cells differ without a random rule, $differing in all)');
            for (example in examples) App.app.logger.info('rules:     $name $example');
        }

    }

    /**
     * After changes of the grid, the tiles recomputed around the changes
     * only are the ones a full recompute gives.
     */
    function partialSameAsFull(level:Level):Void {

        for (source in level.layerInstances) {
            if (source.intGrid == null || source.cWid <= 0 || source.cHei <= 0) continue;
            final readers:Array<LevelLayer> = [];
            for (layer in level.layerInstances) {
                if (LevelRuleRunner.canRun(layer) && LevelRuleRunner.get(layer).sourceLayer == source) readers.push(layer);
            }
            if (readers.length == 0) continue;

            // Values to paint: the ones of the grid, and empty
            final values:Array<Int> = [0];
            for (value in source.intGrid) {
                if (values.indexOf(value) == -1) values.push(value);
            }

            for (reader in readers) LevelRuleRunner.get(reader).incremental = true;
            LevelRuleRunner.refreshAutoLayersUsingSource(level, source);

            for (round in 0...ROUNDS) {
                // A few cells close to each other, as a stroke of the brush would give
                final cx = next(source.cWid);
                final cy = next(source.cHei);
                final value = values[next(values.length)];
                for (n in 0...1 + next(4)) {
                    final x = cx + next(3) - 1;
                    final y = cy + next(3) - 1;
                    if (x >= 0 && y >= 0 && x < source.cWid && y < source.cHei) source.setIntGrid(x, y, value);
                }
                LevelRuleRunner.refreshAutoLayersUsingSource(level, source);

                for (reader in readers) {
                    partialChecks++;
                    final runner = LevelRuleRunner.get(reader);
                    final partial = reader.autoLayerTiles.copy();
                    runner.incremental = false;
                    runner.compute();
                    final full = runner.writeAutoLayerTiles().copy();
                    runner.incremental = true;
                    if (!sameInts(partial, full)) {
                        partialFailures++;
                        if (partialFailures <= 5) fail('rules: ${level.identifier}.${reader.def.identifier}: partial recompute differs from a full one (round $round, around $cx,$cy, value $value)');
                    }
                }
            }
        }

    }

    static inline final ROUNDS = 40;

    var partialChecks = 0;

    var partialFailures = 0;

    var state = 12345;

    /** A number from 0 to `max - 1`, the same sequence at each run. */
    function next(max:Int):Int {

        state = (state * 1103515245 + 12345) & 0x7fffffff;
        return Std.int(state / 65536) % max;

    }

    /**
     * Whether one of these rules draws something at random. A rule the
     * engine does not evaluate (removed or disabled since the tiles were
     * stored) explains nothing.
     */
    function hasRandomRule(uids:Array<Int>, rulesByUid:Map<Int,RuleDef>):Bool {

        if (uids == null) return false;
        for (uid in uids) {
            final rule = rulesByUid.get(uid);
            if (rule == null) continue;
            if (rule.chance < 1 || rule.perlinActive || rule.tileRectsIds.length > 1
                || rule.tileRandomFlipX || rule.tileRandomFlipY
                || rule.tileRandomXMin != 0 || rule.tileRandomXMax != 0
                || rule.tileRandomYMin != 0 || rule.tileRandomYMax != 0) return true;
        }
        return false;

    }

    function tileKey(t:Int, f:Int, x:Int, y:Int, srcX:Int, srcY:Int, alpha:Int):String {

        return '$t:$f:$x:$y:$srcX:$srcY:$alpha';

    }

    function push(map:Map<Int,Array<String>>, cell:Int, value:String):Void {

        var list = map.get(cell);
        if (list == null) {
            list = [];
            map.set(cell, list);
        }
        list.push(value);

    }

    function pushInt(map:Map<Int,Array<Int>>, cell:Int, value:Int):Void {

        var list = map.get(cell);
        if (list == null) {
            list = [];
            map.set(cell, list);
        }
        list.push(value);

    }

    function sorted(list:Array<String>):Array<String> {

        if (list == null) return [];
        final result = list.copy();
        result.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
        return result;

    }

    function sameInts(a:Array<Int>, b:Array<Int>):Bool {

        if (a.length != b.length) return false;
        for (i in 0...a.length) {
            if (a[i] != b[i]) return false;
        }
        return true;

    }

    function fail(name:String):Void {

        failures++;
        App.app.logger.error('FAILED $name');

    }

    var finished = false;

    function finish():Void {

        if (finished) return;
        finished = true;
        App.app.logger.info('rules: $identical identical, $reordered reordered, $random random');
        App.app.logger.info('rules: partial recompute, $partialChecks checks, $partialFailures differ');
        App.app.logger.info('rules: export, $exportedLayers layers written back, $exportFailures differ');
        App.app.logger.info('rules: $layers layers, $failures failed');
        #if (headless && nodejs)
        js.Node.process.exit(failures == 0 ? 0 : 1);
        #end

    }

}
