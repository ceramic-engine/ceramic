package;

import ceramic.App;
import ceramic.Assets;
import ceramic.Entity;
import ceramic.InitSettings;
import ceramic.LdtkData;
import ceramic.Level;
import ceramic.Levels;

using ceramic.LevelsPlugin;
using ceramic.TilemapPlugin;

/**
 * Checks of the levels plugin (see `check.sh`): a `.levels` file is loaded
 * and gives what the same file gives through the ldtk plugin, which the
 * levels plugin started as a renamed copy of. A `LevelViewport` shows a level without
 * changing it, and shares its tiles between the ground and what stands.
 * The collision shapes of tiles are checked apart (see `Collisions`).
 */
class Project extends Entity {

    var checks = 0;

    var failures = 0;

    var assets:Assets;

    /** The text of mixed.levels, to make its document again. */
    var mixedText:ceramic.TextAsset;

    /** The text of images.levels, for the same. */
    var imagesText:ceramic.TextAsset;

    function new(settings:InitSettings) {

        super();

        settings.targetWidth = 320;
        settings.targetHeight = 240;

        App.app.onceReady(this, ready);

    }

    function ready() {

        assets = new Assets();
        assets.add('tilemap:caves');
        assets.addLevels('caves');
        assets.addLevels('things');
        assets.addLevels('mixed');
        assets.addLevels('images');
        assets.addLevels('shapes');
        assets.onceComplete(this, success -> {
            #if (web && clay)
            // In a window, only what needs one: what is drawn. The rest is checked without a window
            try {
                check('assets: loaded', success);
                ownTilesets();
                twoImages();
                layerDisplay();
            }
            catch (e) {
                fail('uncaught: $e');
            }
            tilesDrawn('mixed', 'own tilesets', () -> tilesDrawn('images', 'two images', finish));
            #else
            try {
                check('assets: loaded', success);
                sameAsLdtk();
                spawnOfALevel();
                typeOfTheProject();
                spawnFromASave();
                levelViewport();
                levelViewportWorld();
                rulesAtTheEdge();
                spawnOfAWorld();
                ownTilesets();
                twoImages();
                oldFilesAsNewOnes();
                oldFilesWithoutNamedTilesets();
                layerDisplay();
                new Collisions(check).run(assets);
            }
            catch (e:Dynamic) {
                fail('uncaught: $e');
            }
            imageLoadedAfter(finish);
            #end
        });

        // The file of a levels asset, read as text too
        final texts = new Assets();
        mixedText = new ceramic.TextAsset('mixed');
        texts.addAsset(mixedText);
        mixedText.computePath(['levels'], false, texts.runtimeAssets);
        imagesText = new ceramic.TextAsset('images');
        texts.addAsset(imagesText);
        imagesText.computePath(['levels'], false, texts.runtimeAssets);
        texts.onceComplete(this, _ -> assets.load());
        texts.load();

        // Never hangs: a load that does not end is a failure
        ceramic.Timer.delay(this, 20.0, () -> {
            if (finished) return;
            fail('timed out');
            finish();
        });

    }

    /**
     * The images of tilesets are also assets of the project, loaded one at a time after the
     * levels: the levels and the tilemap are complete with their images.
     */
    function imageLoadedAfter(done:()->Void):Void {

        final own = new Assets();
        own.scheduleMethod = SERIAL;
        own.addLevels('caves');
        own.add('tilemap:caves');
        for (tileset in assets.levels('caves').defs.tilesets) {
            if (tileset.relPath != null) own.addImage(ceramic.Path.withoutExtension(tileset.relPath));
        }
        own.onceComplete(this, success -> {
            check('image loaded after: success', success);
            var images = 0;
            if (own.levels('caves') != null) for (tileset in own.levels('caves').defs.tilesets) {
                if (tileset.relPath == null) continue;
                images++;
                check('image loaded after: tileset ${tileset.relPath}', tileset.ceramicTileset.image.texture != null);
            }
            check('image loaded after: tilesets', images > 0);
            done();
        });
        // Each asset has its images when it completes, not only at the end
        own.levelsAsset('caves').onceComplete(this, success -> {
            var there = success;
            if (success) for (tileset in own.levels('caves').defs.tilesets) {
                if (tileset.relPath != null && tileset.ceramicTileset.image.texture == null) there = false;
            }
            check('image loaded after: levels complete with their images', there);
        });
        own.load();

    }

    /**
     * The same file read by the two plugins: same worlds, levels, layers and tiles.
     */
    function sameAsLdtk():Void {

        final levels:Levels = assets.levels('caves');
        final ldtk:LdtkData = assets.ldtk('caves');
        check('levels: data', levels != null);
        check('ldtk: data', ldtk != null);
        if (levels == null || ldtk == null) return;

        check('levels: asset is linked to its data', assets.levelsAsset('caves').levels == levels && levels.asset == assets.levelsAsset('caves'));
        check('worlds: same count', levels.worlds.length == ldtk.worlds.length && levels.worlds.length > 0);
        check('definitions: same layers', levels.defs.layers.length == ldtk.defs.layers.length && levels.defs.layers.length > 0);
        check('definitions: same tilesets', levels.defs.tilesets.length == ldtk.defs.tilesets.length && levels.defs.tilesets.length > 0);
        // caves.levels writes the anchor of a stamp with the key of before (pivotX): it is read as the anchor
        var stampAnchors = 0;
        for (layer in levels.defs.layers) for (group in layer.autoRuleGroups) for (rule in group.rules) if (rule.anchorX == 0.5) stampAnchors++;
        check('definitions: the anchor of a stamp, from the old key', stampAnchors == 2);

        // A rule can stop at an opaque tile. A `.levels` file does not say which tiles are
        // opaque, the pixels of the tileset do: on a backend that cannot read them, take what
        // the LDtk file stores, so that both sides know the same thing
        if (!App.app.backend.textures.supportsFetchTexturePixels()) {
            for (t in 0...levels.defs.tilesets.length) {
                levels.defs.tilesets[t].images[0].opaqueTiles = ldtk.defs.tilesets[t].opaqueTiles;
            }
            for (world in levels.worlds) {
                for (level in world.levels) {
                    for (layer in level.layerInstances) {
                        if (!ceramic.LevelRuleRunner.canRun(layer)) continue;
                        ceramic.LevelRuleRunner.get(layer).invalidateRules();
                        ceramic.LevelRuleRunner.refreshAutoLayer(layer);
                    }
                }
            }
        }

        var compared = 0;
        var tiles = 0;
        for (w in 0...levels.worlds.length) {
            final world = levels.worlds[w];
            final ldtkWorld = ldtk.worlds[w];
            check('world $w: same levels', world.levels.length == ldtkWorld.levels.length && world.levels.length > 0);
            for (l in 0...world.levels.length) {
                final level:Level = world.levels[l];
                final ldtkLevel = ldtkWorld.levels[l];
                final name = level.name;
                check('level $name: same identifier', level.name == ldtkLevel.identifier && level.id == ldtkLevel.iid);
                check('level $name: same size', level.pxWid == ldtkLevel.pxWid && level.pxHei == ldtkLevel.pxHei);
                check('level $name: same layers', level.layerInstances.length == ldtkLevel.layerInstances.length);
                check('level $name: tilemap data', level.ceramicTilemap != null && ldtkLevel.ceramicTilemap != null);
                if (level.ceramicTilemap == null || ldtkLevel.ceramicTilemap == null) continue;
                check('level $name: tilemap is linked to its level', level.ceramicTilemap.level == level);
                final map = level.ceramicTilemap;
                final ldtkMap = ldtkLevel.ceramicTilemap;
                check('level $name: same tilemap size', map.width == ldtkMap.width && map.height == ldtkMap.height);
                check('level $name: same tilemap layers', map.layers.length == ldtkMap.layers.length && map.layers.length > 0);
                for (i in 0...map.layers.length) {
                    final layer = map.layers[i];
                    final ldtkLayer = ldtkMap.layers[i];
                    var same = layer.name == ldtkLayer.name && layer.columns == ldtkLayer.columns && layer.rows == ldtkLayer.rows;
                    same = same && sameTiles(layer.tiles, ldtkLayer.tiles) && sameTiles(layer.computedTiles, ldtkLayer.computedTiles);
                    check('level $name: layer ${layer.name} has the same tiles', same);
                    if (layer.computedTiles != null) for (tile in layer.computedTiles) if ((tile : Int) != 0) tiles++;
                    check('level $name: layer ${layer.name} is linked to its level layer', layer.levelLayer != null);
                    compared++;
                }
            }
        }
        check('levels: layers were compared', compared > 0);
        check('levels: auto layers gave tiles', tiles > 0);

    }

    static inline final LAMP_A = '1a000000-0000-11ee-0000-000000000001';

    static inline final LAMP_B = '1a000000-0000-11ee-0000-000000000002';

    static inline final LAMP_C = '1a000000-0000-11ee-0000-000000000003';

    static inline final KEEPER = '0b000000-0000-11ee-0000-000000000001';

    static inline final MARKER = '0b000000-0000-11ee-0000-000000000002';

    static inline final GHOST = '0b000000-0000-11ee-0000-000000000003';

    function entityOf(level:Level, id:String):ceramic.LevelEntity {

        for (entity in level.entities()) {
            if (entity.id == id) return entity;
        }
        return null;

    }

    /**
     * The objects of the entities of one level: created on demand, filled
     * in four steps, references followed to another level.
     */
    function spawnOfALevel():Void {

        final levels:Levels = assets.levels('things');
        check('spawn: data', levels != null && levels.worlds.length > 0 && levels.worlds[0].levels.length == 2);
        if (levels == null) return;
        final first = levels.worlds[0].levels[0];
        final second = levels.worlds[0].levels[1];
        check('spawn: entities of a level', first.entities().length == 7 && second.entities().length == 2);

        // Nothing exists until the game asks
        final lampA = entityOf(first, LAMP_A);
        check('spawn: nothing is created by loading', lampA != null && lampA.spawned == null);
        check('spawn: an entity of a type of the schema can have an object', ceramic.LevelsSpawner.canSpawn(lampA));
        check('spawn: an entity of no type cannot', !ceramic.LevelsSpawner.canSpawn(entityOf(first, GHOST)));

        // Only the lamps of the first level
        final made = first.spawnEntities(entity -> entity.def.name == 'game.Lamp');
        check('spawn: the batch gives its objects', made.length == 2);
        final a:game.Lamp = cast lampA.spawned;
        final b:game.Lamp = cast entityOf(first, LAMP_B).spawned;
        check('spawn: objects of the class of their type', a != null && b != null && Std.isOfType(a, game.Lamp));
        if (a == null || b == null) return;

        check('spawn: float field', a.power == 3.5);
        check('spawn: int field', a.range == 7);
        check('spawn: color field', a.tint == ceramic.Color.fromRGB(0xFF, 0x88, 0x00));
        check('spawn: string field', a.label == 'first');
        // A point is where the levels file says, in pixels, off the grid too: it does not go through cells
        final spot:ceramic.Point = cast lampA.fieldInstance('spot').value;
        check('levels: a point of an entity is in pixels', spot != null && spot.x == 37 && spot.y == 53);
        check('spawn: point field', a.spot != null && a.spot.x == 37 && a.spot.y == 53);
        // A tile of a field is the plain tile of the schema for an object of the game
        check('levels: a tile of an entity is a rectangle of its tileset', Std.isOfType(lampA.fieldInstance('sign').value, ceramic.LevelTilesetRectangle));
        check('spawn: tile field', a.sign != null && a.sign.x == 16 && a.sign.y == 24 && a.sign.width == 8 && a.sign.height == 8 && a.sign.tileset == 'Cavernas_by_Adam_Saltsman');
        check('spawn: a point the entity does not give stays as the class has it', b.spot == null && b.sign == null);
        check('spawn: a field the entity does not give keeps the default of the class', b.power == 1.0 && b.range == 2);

        // What tells where it comes from, added by the interface
        check('spawn: spawnEntity', a.spawnEntity == lampA);
        check('spawn: spawnLevel', a.spawnLevel == first);

        // References are the objects, and they are followed: to an entity the filter left out, and to another level
        check('spawn: array of references', a.neighbours.length == 2 && a.neighbours[0] == b);
        final c:game.Lamp = cast entityOf(second, LAMP_C).spawned;
        check('spawn: a reference creates its target in another level', c != null && a.neighbours[1] == c && c.label == 'third' && c.power == 9.0);
        check('spawn: the object of another level knows its level', c != null && c.spawnLevel == second);
        final keeper:game.Keeper = cast entityOf(second, KEEPER).spawned;
        check('spawn: a reference creates its target of another type', keeper != null && a.keeper == keeper);
        check('spawn: references in both directions', b.neighbours.length == 1 && b.neighbours[0] == a);

        // spawn() is called once, when everything is filled
        check('spawn: called once', a.spawnCalls == 1 && b.spawnCalls == 1 && c != null && c.spawnCalls == 1);
        check('spawn: references are there when it is called', a.neighboursAtSpawn == 2 && b.neighboursAtSpawn == 1);
        check('spawn: the fields of a referenced object are there too', a.keeperNameAtSpawn == 'Ada');

        // The constructor takes the field of the same name
        check('spawn: constructor argument from the field of its name', keeper != null && keeper.nameGivenToConstructor == 'Ada' && keeper.name == 'Ada');
        check('spawn: the other fields of that object', keeper != null && keeper.age == 40);

        // What the filter left out and nothing refers to is not created
        check('spawn: the filter leaves the rest alone', entityOf(first, MARKER).spawned == null);
        check('spawn: an entity of no type has no object', entityOf(first, GHOST).spawn() == null);

        // A second call creates nothing again
        final again = first.spawnEntities(entity -> entity.def.name == 'game.Lamp');
        check('spawn: a second call gives the same objects', again.length == 2 && again[0] == a && a.spawnCalls == 1);
        check('spawn: an entity gives its object', lampA.spawn() == a);

        // Visuals: placed from their entity, and put where the game says
        final parent = new ceramic.Visual();
        final visuals = first.spawnVisuals(parent);
        check('spawn: visuals alone', visuals.length == 1 && Std.isOfType(visuals[0], game.Marker));
        final marker:game.Marker = cast entityOf(first, MARKER).spawned;
        if (marker != null) {
            check('spawn: a visual is placed from its entity', marker.x == 12 * 8 + 4 && marker.y == 20 * 8 + 8 && marker.width == 16 && marker.height == 16);
            check('spawn: with the anchor of its definition', marker.anchorX == 0.5 && marker.anchorY == 1);
            check('spawn: in the parent given', marker.parent == parent);
            check('spawn: its field', marker.pace == 2.0 && marker.spawned);
            // The fields a visual has from Ceramic: the one its class exposes and one this entity alone gives
            final markerEntity = entityOf(first, MARKER);
            check('spawn: a field of Ceramic the class exposes', marker.alpha == 0.5 && markerEntity.def.fieldDef('alpha') != null);
            check('spawn: a field of Ceramic this entity gives', marker.rotation == 90);
            // An enum of Ceramic: the level writes its value by name
            check('spawn: an enum of Ceramic this entity gives, by name', marker.blending == ceramic.Blending.ADD);
            final names = [for (field in markerEntity.fieldInstances) field.def.name];
            check('spawn: an entity has the fields of Ceramic it gives, not the others', names.indexOf('alpha') != -1 && names.indexOf('rotation') != -1 && names.indexOf('scaleX') == -1 && names.indexOf('x') == -1 && names.indexOf('skewX') == -1);
            // A table: the entity holds what its file writes, its object gets a map
            final scores:Dynamic = markerEntity.fieldInstance('scores') != null ? markerEntity.fieldInstance('scores').value : null;
            check('table: an entity holds the table its file writes', scores != null && Reflect.field(scores, 'gold') == 3 && markerEntity.fieldInstance('scores').def.type == 'Table');
            check('table: its object gets a Map', marker.scores != null && marker.scores.get('gold') == 3 && marker.scores.get('silver') == 5);
            check('table: and a map of Ceramic through its converter', marker.switches != null && marker.switches.get(2) && !marker.switches.get(4) && marker.switches.exists(4));
            check('spawn: the id of its entity, and no fragment', marker.cameFrom == MARKER && marker.fragment == null);
            // An entity can be given a name: its object is found by it in its level, and by its id from anywhere
            check('name: an entity has the name its file gives it', markerEntity.name == 'flag' && entityOf(first, LAMP_A).name == null);
            check('name: the level finds the entity and its object by name', first.entity('flag') == markerEntity && first.get('flag') == marker && first.get('nope') == null && second.get('flag') == null);
            check('name: and by id when no entity has that name, in this level only', first.get(MARKER) == marker && first.entity(MARKER) == markerEntity && first.entity(LAMP_A) == entityOf(first, LAMP_A) && second.get(MARKER) == null);
            check('name: a field marked @spawnName gets it', marker.named == 'flag');
            check('id: the object of an entity is found from anywhere', ceramic.Schema.spawned(MARKER) == marker && ceramic.Schema.spawnedAll(MARKER).length == 1 && ceramic.Schema.spawned('nope') == null);
            // What the entity attaches to it: a component of the game, with its own field, there when spawn() is called
            final bob:game.Bob = cast marker.component('bob');
            check('spawn: the entity attaches a component to its object', bob != null && Std.isOfType(bob, game.Bob));
            check('spawn: the component gets its fields from the entity', bob != null && bob.height == 4.0);
            // A field of the component that holds an object: the entity writes the id of another entity
            check('spawn: a component points to the object of another entity', bob != null && bob.keeper != null && Std.isOfType(bob.keeper, game.Keeper));
            check('spawn: and to a list of them, in the order written', bob != null && bob.lamps.length == 2 && bob.lamps[0] == entityOf(first, LAMP_B).spawned && bob.lamps[1] == entityOf(first, LAMP_A).spawned);
            // An id no entity has: a list leaves it out, a field keeps what the class gives it
            final lost:game.Bob = cast marker.component('lost');
            check('spawn: a component that points to an entity that is gone gets nothing', lost != null && lost.height == 2.0 && lost.keeper == null);
            // A definition has the id its file gives it, and is found by its name or by that id
            final someLayer = first.layerInstances[0].def;
            check('defs: a layer definition has its id and is found by it', someLayer.id != null && StringTools.startsWith(someLayer.id, 'def-') && levels.findLayerDef(someLayer.id) == someLayer && levels.findLayerDef(someLayer.name) == someLayer && levels.findLayerDef('nope') == null);
            final someTileset = levels.defs.tilesets.length > 0 ? levels.defs.tilesets[0] : null;
            check('defs: a tileset too', someTileset == null || (someTileset.id != null && levels.findTilesetDef(someTileset.id) == someTileset && levels.findTilesetDef(someTileset.name) == someTileset));
            check('levels: an entity is found by its id in the whole file', levels.entity(KEEPER) == entityOf(second, KEEPER) && levels.entity('nope') == null);
            check('spawn: it is attached once the fields of the object are there', bob != null && bob.paceWhenAttached == 2.0);
            check('spawn: and before spawn() is called', marker.componentAtSpawn);
            check('levels: the components of an entity are read as they are written', entityOf(first, MARKER).components != null && entityOf(first, MARKER).components.get('bob').type == 'game.Bob');
            check('levels: an entity that attaches nothing has none', entityOf(first, LAMP_A).components == null);
            check('spawn: fields of its own for where it comes from', marker.col == 12 && marker.row == 20 && marker.levelX == 100 && marker.entityWidth == 16);
            check('spawn: a field marked @spawnEntity stands for spawnEntity', marker.sourceId() == MARKER);
        }
        check('spawn: models alone creates no visual', first.spawnEntitiesExceptVisuals().length == 5);

        // The end of a level: its objects go, those of the other level stay
        first.destroySpawned();
        check('spawn: destroyed with their level', a.destroyed && b.destroyed && lampA.spawned == null && (marker == null || marker.destroyed));
        check('id: an object that went with its level is not found anymore', ceramic.Schema.spawned(MARKER) == null && ceramic.Schema.spawnedAll(LAMP_A).length == 0 && ceramic.Schema.spawned(LAMP_C) == c);
        check('spawn: the objects of another level stay', c != null && !c.destroyed && entityOf(second, LAMP_C).spawned == c);
        parent.destroy();
        levels.destroySpawned();
        check('spawn: destroyed with everything', c != null && c.destroyed && keeper != null && keeper.destroyed);

    }

    /**
     * An entity of a type its file does not describe: the type is one of
     * the schema of the project, which says how it is placed and what its
     * fields are.
     */
    function typeOfTheProject():Void {

        final levels:Levels = assets.levels('things');
        if (levels == null) return;
        final first = levels.worlds[0].levels[0];
        final BEACON = '0b000000-0000-11ee-0000-000000000005';
        final beacon = entityOf(first, BEACON);
        check('project type: its entity is read', beacon != null && beacon.def != null && beacon.def.name == 'game.Beacon');
        if (beacon == null || beacon.def == null) return;
        check('project type: placed with the size its class gives', beacon.width == 8 && beacon.height == 12 && beacon.def.width == 8);
        check('project type: and its anchor', beacon.def.anchorX == 0.5 && beacon.def.anchorY == 1);
        check('project type: and its tags', beacon.def.tags.length == 1 && beacon.def.tags[0] == 'light');
        check('project type: its fields are those of the class', beacon.def.fieldDefs.length == 3 && beacon.def.fieldDef('power').type == 'Float');
        check('project type: a field of an enum of the project', beacon.def.fieldDef('blink').type == 'LocalEnum.game.Blink' && beacon.fieldInstance('blink').value == 'Fast');
        check('project type: a number stays within the bounds its field gives', beacon.fieldInstance('power').value == 10.0);
        check('project type: the enum came with the type', levels.defs.enumDef('game.Blink') != null && levels.defs.enumDef('game.Blink').values.length == 2);
        final made:game.Beacon = cast beacon.spawn();
        check('project type: an object of the class is created', made != null && Std.isOfType(made, game.Beacon));
        check('project type: with its fields', made != null && made.power == 10.0 && made.blink == game.Beacon.Blink.Fast && made.label == 'none');
        // A type of a schema file: its class is generated by the build, and its entry tells how it is placed
        final CRATE = '0b000000-0000-11ee-0000-000000000006';
        final crate = entityOf(first, CRATE);
        check('schema type: its entity is read', crate != null && crate.def != null && crate.def.name == 'schema.Crate');
        if (crate != null && crate.def != null) {
            check('schema type: placed with the size its entry gives', crate.width == 16 && crate.height == 8);
            // (game.schema writes the anchor with the keys of before, pivotX and pivotY)
            check('schema type: and its anchor, from the old keys', crate.def.anchorX == 0.5 && crate.def.anchorY == 0.5);
            check('schema type: a number stays within the bounds its field gives', crate.fieldInstance('weight').value == 20);
            check('schema type: a field that is not given has no value', crate.fieldInstance('label').value == null);
            final box:Dynamic = crate.spawn();
            check('schema type: an object of the generated class is created', box != null && Type.getClassName(Type.getClass(box)) == 'schema.Crate');
            check('schema type: with its field', box != null && box.weight == 20);
        }
        first.destroySpawned();

    }

    /**
     * A model created from an entity is saved, and what comes back from
     * the save is given back to its entity.
     */
    function spawnFromASave():Void {

        final levels:Levels = assets.levels('things');
        if (levels == null) return;
        final first = levels.worlds[0].levels[0];
        final CHEST = '0b000000-0000-11ee-0000-000000000004';
        first.spawnEntities(entity -> entity.id == CHEST);
        final chest:game.Chest = cast entityOf(first, CHEST).spawned;
        check('save: a model is created from its entity', chest != null && chest.gold == 30 && !chest.opened);
        if (chest == null) return;
        check('save: a new object has every field of its entity', chest.label == 'treasure' && chest.price == 5 && chest.note == 'from the level');
        check('save: a new object knows it does not come from a save', chest.spawnCalls == 1 && !chest.spawnRestored && !chest.restoredAtSpawn);
        // What tells it from another one in a save is the id of its entity
        check('save: its id in a save is the id of its entity', Reflect.field(chest, '_serializeId') == CHEST);

        // The game goes on, and saves
        chest.opened = true;
        chest.gold = 12;
        chest.price = 99;
        final save = new game.Save();
        save.chests = [chest];
        save.last = chest;
        final data = tracker.Serialize.serialize(save);
        check('save: serialized', data != null && data.indexOf(CHEST) != -1);

        // Later: the level is loaded again, nothing is created yet, and the save comes back
        first.destroySpawned();
        check('save: the object went with its level', chest.destroyed && entityOf(first, CHEST).spawned == null);
        final loaded = new game.Save();
        tracker.Serialize.deserialize(loaded, data);
        check('save: the save comes back with its chest', loaded.chests.length == 1 && loaded.chests[0] != null && loaded.chests[0] != chest && loaded.chests[0].opened);
        if (loaded.chests.length != 1 || loaded.chests[0] == null) return;
        final found = ceramic.LevelsSpawner.serializedObjects(loaded);
        check('save: the objects of a save are found by their id, each once', found.get(CHEST) == loaded.chests[0] && found.get(Reflect.field(loaded, '_serializeId')) == loaded);

        // The entity gets the object of the save, not a new one, with what the game had changed
        levels.spawnRestoreFrom(loaded);
        first.spawnEntities(entity -> entity.id == CHEST);
        final back:game.Chest = cast entityOf(first, CHEST).spawned;
        check('save: the entity gets the object of the save', back == loaded.chests[0] && back == loaded.last);
        check('save: with what the game had changed', back != null && back.opened);
        if (back != null) {
            // The level gives its fields again, but for the ones the save holds
            check('save: a field of the save keeps what the game made of it', back.gold == 12);
            check('save: a field the save does not hold is given by the level', back.label == 'treasure');
            check('save: a field marked to follow the level does, though the save holds it', back.price == 5);
            check('save: a field marked to follow the save is left alone', back.note == '');
            check('save: the object knows it came back from a save, when spawn() is called too', back.spawnRestored && back.restoredAtSpawn && back.spawnCalls == 1);
        }
        // An entity the save does not know gets a new object
        first.spawnEntities(entity -> entity.id == LAMP_A);
        check('save: an entity the save does not know gets a new object', entityOf(first, LAMP_A).spawned != null);

        levels.spawnRestore = null;
        levels.destroySpawned();

    }

    /**
     * The objects of a whole world, and the two hooks that create or give back an object.
     */
    function spawnOfAWorld():Void {

        final levels:Levels = assets.levels('things');
        if (levels == null) return;
        final world = levels.worlds[0];
        check('world: its entities are those of its levels', world.entities().length == 9);

        // An object made by the game for one entity, and one that existed before for another
        final ownKeeper = new game.Keeper('made by the game');
        final kept = new game.Lamp();
        kept.label = 'kept';
        levels.spawnCreate = entity -> entity.id == KEEPER ? ownKeeper : null;
        levels.spawnRestore = entity -> entity.id == LAMP_B ? kept : null;

        final made = world.spawnEntities();
        check('world: every entity of a type', made.length == 8);
        final first = world.levels[0];
        final second = world.levels[1];
        check('world: spawnCreate gives the object', entityOf(second, KEEPER).spawned == ownKeeper);
        // (a field the constructor takes is not assigned again: the game gave this object its name)
        check('world: and it is filled like any other', ownKeeper.age == 40 && ownKeeper.name == 'made by the game');
        check('world: spawnRestore gives the object', entityOf(first, LAMP_B).spawned == kept);
        final a:game.Lamp = cast entityOf(first, LAMP_A).spawned;
        check('world: references reach the objects given by the hooks', a != null && a.keeper == ownKeeper && a.neighbours[0] == kept);
        check('world: spawn() is called on them too', kept.spawnCalls == 1);

        levels.spawnCreate = null;
        levels.spawnRestore = null;
        world.destroySpawned();
        check('world: destroyed', a != null && a.destroyed && kept.destroyed && ownKeeper.destroyed);

        // The objects go with the asset
        final again = world.spawnEntities();
        final one:ceramic.Entity = again.length > 0 ? cast again[0] : null;
        assets.levelsAsset('things').destroy();
        check('asset: its objects are destroyed with it', one != null && one.destroyed);

        // A class of a plugin marked @schema is a type of the schema like any other: nothing lists it
        final tilemap = ceramic.Schema.type('ceramic.Tilemap');
        check('schema: a class of a plugin is a type of the schema', tilemap != null && tilemap.typeClass == ceramic.Tilemap && tilemap.field('tileScale') != null
            && tilemap.field('x') != null && tilemap.field('x').owner == 'ceramic.Visual');

    }

    /**
     * A `LevelViewport` shows a copy of the layers of a level: tiles are moved to raised
     * layers and back, and the level keeps its own.
     */
    function levelViewport():Void {

        final levels:Levels = assets.levels('things');
        check('viewport: data', levels != null);
        if (levels == null) return;
        final level = levels.worlds[0].levels[0];
        final data = level.ceramicTilemap;
        check('viewport: the level is loaded', data != null && data.layers.length == 3);
        if (data == null) return;

        // Two layers made here, under the entities: tiles (two in each cell), and marks
        final sky = data.layer('Sky');
        final grid = data.layer('IntGrid_layer');
        final cells = sky.columns * sky.rows;
        final props = new ceramic.TilemapLayerData();
        final marks = new ceramic.TilemapLayerData();
        for (made in [props, marks]) {
            made.grid(sky.columns, sky.rows);
            made.tileSize(sky.tileWidth, sky.tileHeight);
        }
        props.name = 'Props';
        props.tiles = [for (i in 0...cells * 2) (i % 3 == 0 ? 0 : i + 1 : ceramic.TilemapTile)];
        props.tilesAlpha = [for (i in 0...cells * 2) 0.5];
        marks.name = 'Marks';
        marks.shouldRenderTiles = false;
        marks.tiles = [for (i in 0...cells) (i % 5 < 2 ? 1 : 0 : ceramic.TilemapTile)];
        data.layers.insert(2, props);
        data.layers.insert(3, marks);
        final levelLayers = data.layers.copy();
        final propsTiles = props.tiles;
        final skyTiles = sky.computedTiles;
        final marked = (cell:Int) -> (marks.tiles[cell] : Int) != 0;
        final walled = (cell:Int) -> (grid.tiles[cell] : Int) != 0;

        final viewport = new ceramic.LevelViewport();
        viewport.size(160, 120);
        var created = 0;
        viewport.onCreateLayer(this, layer -> created++);
        viewport.level = level;
        final tilemap = viewport.tilemap;
        final names = () -> [for (layer in tilemap.layers) layer.layerData.name].join(',');
        final levelUnchanged = () -> {
            var same = data.layers.length == levelLayers.length && props.tiles == propsTiles && sky.computedTiles == skyTiles;
            for (i in 0...levelLayers.length) if (data.layers[i] != levelLayers[i] || levelLayers[i].destroyed) same = false;
            same;
        };

        check('viewport: layers of the level, in order (${names()})', names() == 'Sky,IntGrid_layer,Props,Marks,Things' && created == 5);
        var meshes = true;
        for (layer in tilemap.layers) if (layer.renderType != MESH) meshes = false;
        check('viewport: layers drawn as meshes', meshes);
        check('viewport: limits of the level', viewport.contentWidth == level.pxWid && viewport.contentHeight == level.pxHei);
        final things = tilemap.layer('Things');
        check('viewport: ground then actors, where the entities are (${viewport.ground.depth}, ${viewport.actors.depth})',
            viewport.ground.depth == things.depth + 0.5 && viewport.actors.depth > viewport.ground.depth && viewport.actors.depth < things.depth + 1);

        var ranges = '';
        for (layer in tilemap.layers) ranges += layer.depthRange + ' ';
        check('viewport: only the layer under the actors leaves half of its depth ($ranges)', ranges == '1 1 1 1 0.5 ');

        // Tiles of a plain layer, where there is a mark
        var raised = viewport.raiseTiles(['Props', 'Nope'], ['Marks', 'Nope']);
        check('raise: one layer created (${names()})', raised.length == 1 && raised[0] != null && raised[0].layerData.name == 'Props.raised'
            && names() == 'Sky,IntGrid_layer,Props,Marks,Things,Props.raised' && created == 6);
        check('raise: tiles shared by the marks', shared(propsTiles, tilemap.layer('Props').layerData.tiles, raised[0].layerData.tiles, cells, marked));
        check('raise: between ground and actors', raised[0].depth > viewport.ground.depth && raised[0].depth + raised[0].depthRange <= viewport.actors.depth);
        check('raise: alphas kept', raised[0].layerData.tilesAlpha == props.tilesAlpha);
        check('raise: the level is not changed', levelUnchanged() && tilemap.layer('Props').layerData != props);

        // A tile can be left on the ground
        viewport.lowerTiles();
        check('lower: the layers of the level again (${names()})', names() == 'Sky,IntGrid_layer,Props,Marks,Things' && tilemap.layer('Props').layerData == props);
        raised = viewport.raiseTiles(['Props'], ['Marks'], (layer, column, row) -> layer == props && column != 0);
        check('raise: tiles left on the ground', shared(propsTiles, tilemap.layer('Props').layerData.tiles, raised[0].layerData.tiles, cells,
            cell -> marked(cell) && cell % props.columns != 0));

        // Two calls add up, and a layer drawn by rules is shared too
        viewport.lowerTiles();
        viewport.raiseTiles(['Props'], ['Marks']);
        raised = viewport.raiseTiles(['Props', 'Sky'], ['IntGrid_layer']);
        check('raise: two calls (${names()})', raised.length == 2 && names() == 'Sky,IntGrid_layer,Props,Marks,Things,Sky.raised,Props.raised');
        final skyRaised = tilemap.layer('Sky.raised');
        final propsRaised = tilemap.layer('Props.raised');
        check('raise: two calls add up', shared(propsTiles, tilemap.layer('Props').layerData.tiles, propsRaised.layerData.tiles, cells, cell -> marked(cell) || walled(cell)));
        check('raise: tiles of rules shared', shared(skyTiles, tilemap.layer('Sky').layerData.computedTiles, skyRaised.layerData.tiles, cells, walled));
        check('raise: the grid of the rules stays whole', tilemap.layer('Sky').layerData.tiles == sky.tiles);
        check('raise: the raised layers share the place (${skyRaised.depthRange})', skyRaised.depthRange == 0.02 && propsRaised.depthRange == 0.02
            && propsRaised.depth == skyRaised.depth + 0.02);
        check('raise: raised layers in the order of the level', skyRaised.depth < propsRaised.depth && propsRaised.depth + propsRaised.depthRange <= viewport.actors.depth);

        // Collisions follow the tiles
        tilemap.collidableLayers = ['Props', 'Sky'];
        viewport.update(0);
        check('raise: collisions kept (${tilemap.collidableLayers})', tilemap.collidableLayers.original.join(',') == 'Props,Props.raised,Sky');

        // Rules computed again
        final changedTiles:Array<ceramic.TilemapTile> = [for (i in 0...skyTiles.length) (i < cells ? 7 : skyTiles[i] : ceramic.TilemapTile)];
        sky.computedTiles = changedTiles;
        viewport.update(0);
        check('raise: shared again when rules are computed again', shared(changedTiles, tilemap.layer('Sky').layerData.computedTiles, tilemap.layer('Sky.raised').layerData.tiles, cells, walled));
        sky.computedTiles = skyTiles;
        viewport.update(0);

        // Another place for the actors
        viewport.placeActors('Sky');
        check('place: over a layer', viewport.ground.depth == tilemap.layer('Sky').depth + 0.5 && tilemap.layer('Sky.raised').depth > viewport.ground.depth
            && tilemap.layer('Sky.raised').depth < viewport.actors.depth && viewport.actors.depth < tilemap.layer('IntGrid_layer').depth);
        check('place: the layer under the actors changed', tilemap.layer('Sky').depthRange == 0.5 && tilemap.layer('Things').depthRange == 1
            && tilemap.layer('Props').depthRange == 1);
        viewport.placeActors('Nope');
        check('place: over every layer when there is no such layer (${viewport.ground.depth})', viewport.ground.depth == tilemap.layer('Things').depth + 1
            && tilemap.layer('Sky').depthRange == 1 && tilemap.layer('Things').depthRange == 1 && tilemap.layer('Sky.raised').depth > viewport.ground.depth);
        viewport.placeActors();
        check('place: the default place again', viewport.ground.depth == tilemap.layer('Things').depth + 0.5);

        viewport.lowerTiles();
        viewport.update(0);
        check('lower: collisions as they were (${tilemap.collidableLayers})', tilemap.collidableLayers.original.join(',') == 'Props,Sky');

        // The camera
        final hero = new ceramic.Visual();
        viewport.actors.add(hero);
        hero.pos(120, 150);
        viewport.target = hero;
        viewport.targetOffset(0, -10);
        viewport.jump();
        check('camera: jump on the target (${viewport.visibleX}, ${viewport.visibleY})', viewport.visibleX == 40 && viewport.visibleY == 80);
        hero.pos(1000, 150);
        for (_ in 0...200) viewport.update(1 / 60);
        check('camera: follows and stops at the limit (${viewport.visibleX})', viewport.visibleX == level.pxWid - 160 && viewport.visibleWidth == 160);

        // Another level, that does not have the same layers: each layer is created for its own
        // data, and is not the one of another layer that was at the same place
        final other = levels.worlds[0].levels[1];
        check('levels: the other level is loaded', other.ceramicTilemap != null && other.ceramicTilemap.layers.length == 3);
        final hidden = new ceramic.LevelViewport();
        hidden.onCreateLayer(this, layer -> if (layer.layerData.name == 'Props') layer.renderType = NONE);
        hidden.raiseTiles(['Props'], ['Marks']);
        final renderTypes = () -> [for (layer in hidden.tilemap.layers) layer.layerData.name + ' ' + layer.renderType].join(', ');
        hidden.level = level;
        check('levels: layers set up by name (${renderTypes()})', renderTypes() == 'Sky MESH, IntGrid_layer MESH, Props NONE, Marks MESH, Things MESH, Props.raised MESH');
        hidden.level = other;
        check('levels: layers of another level set up by name (${renderTypes()})', renderTypes() == 'Sky MESH, IntGrid_layer MESH, Things MESH');
        hidden.level = null;
        check('levels: no layer without a level', hidden.tilemap.layers.length == 0);
        hidden.level = level;
        check('levels: and back (${renderTypes()})', renderTypes() == 'Sky MESH, IntGrid_layer MESH, Props NONE, Marks MESH, Things MESH, Props.raised MESH');
        hidden.destroy();

        viewport.raiseTiles(['Props'], ['Marks']);
        viewport.destroy();
        check('destroy: the level is not changed', levelUnchanged() && data.tilesets.length > 0 && !data.destroyed);
        data.layers.remove(props);
        data.layers.remove(marks);

    }

    /**
     * A level made here, with one layer of tiles: a wall all around, with openings.
     * @param open Cells without a wall, as `column,row`
     */
    function madeLevel(world:ceramic.LevelWorld, like:Level, name:String, x:Int, y:Int, columns:Int, rows:Int, open:Array<String>):Level {

        final level = new Level(world.levelsData, world);
        level.name = name;
        level.id = name;
        level.worldX = x;
        level.worldY = y;
        level.worldDepth = like.worldDepth;
        level.pxWid = columns * 8;
        level.pxHei = rows * 8;
        level.layerInstances = [];
        level.fieldInstances = [];
        level.neighbours = [];

        final walls = new ceramic.TilemapLayerData();
        walls.name = 'Walls';
        walls.grid(columns, rows);
        walls.tileSize(8, 8);
        walls.tiles = [for (i in 0...columns * rows) {
            final column = i % columns;
            final row = Std.int(i / columns);
            final edge = column == 0 || row == 0 || column == columns - 1 || row == rows - 1;
            (edge && !open.contains('$column,$row') ? 1 : 0 : ceramic.TilemapTile);
        }];
        final data = new ceramic.TilemapData();
        data.name = name;
        data.size(level.pxWid, level.pxHei);
        data.tilesets = like.ceramicTilemap.tilesets;
        data.layers = [walls];
        level.ceramicTilemap = data;
        world.levels.push(level);
        return level;

    }

    /**
     * A `LevelViewport` shows the levels of a world where they are in it, on one scale of
     * depths, changes of level with its target, and keeps its view inside what is allowed.
     */
    function levelViewportWorld():Void {

        final levels:Levels = assets.levels('things');
        if (levels == null) return;
        final world = levels.worlds[0];
        final a = world.levels[0];
        final b = world.levels[1];
        final kept = [a.worldX, a.worldY, b.worldX, b.worldY];
        final count = world.levels.length;
        a.worldX = -400;
        a.worldY = 64;
        b.worldX = a.worldX + a.pxWid;
        b.worldY = a.worldY;
        // A small level above the first one, and one below that is not on the same grid
        final c = madeLevel(world, a, 'Small', a.worldX + 16, a.worldY - 48, 8, 6, ['3,5', '4,5']);
        final d = madeLevel(world, a, 'Shifted', a.worldX + 5, a.worldY + a.pxHei, 30, 20, ['10,0', '11,0', '12,0']);
        final far = madeLevel(world, a, 'Far', 5000, 5000, 10, 10, []);
        check('world: size of the levels (${a.pxWid} x ${a.pxHei})', a.pxWid >= 200 && a.pxHei >= 150 && b.pxWid == a.pxWid);

        final viewport = new ceramic.LevelViewport();
        viewport.size(160, 120);
        viewport.fixedDensity = 1;
        final events:Array<String> = [];
        viewport.onShowLevel(this, level -> {
            events.push('show ' + level.name);
            if (viewport.tilemapOf(level) == null) events.push('no tilemap');
            viewport.tilemapOf(level).collidableLayers = ['Walls'];
        });
        viewport.onHideLevel(this, level -> {
            events.push('hide ' + level.name);
            if (viewport.tilemapOf(level) == null) events.push('no tilemap');
        });
        viewport.onLevelChange(this, (level, previous) -> events.push('change ' + previous.name + ' ' + level.name));
        final seen = () -> { final text = events.join(', '); events.resize(0); text; };
        final names = () -> [for (level in viewport.shownLevels) level.name].join(',');

        viewport.world = world;
        viewport.level = a;
        check('world: one level without the neighbours (${names()})', names() == a.name && seen() == 'show ' + a.name);
        check('world: the level is where it is in the world', viewport.levelX(a) == -400 && viewport.levelY(a) == 64
            && viewport.tilemap.layer('Sky').layerData.offsetX == -400 && viewport.tilemap.layer('Sky').layerData.offsetY == 64);
        check('world: the level is not changed', a.ceramicTilemap.layer('Sky').offsetX == 0 && a.ceramicTilemap.layer('Sky').explicitDepth == null
            && viewport.tilemap.layer('Sky').layerData != a.ceramicTilemap.layer('Sky')
            && viewport.tilemap.layer('Sky').layerData.computedTiles == a.ceramicTilemap.layer('Sky').computedTiles);
        check('world: no limit left to the viewport', viewport.contentWidth == 0 && viewport.contentHeight == 0);

        viewport.neighbours = true;
        var text = seen();
        check('world: the neighbours are shown ($text) (${names()})', text == 'show Second, show Small, show Shifted' && names() == a.name + ',Second,Small,Shifted'
            && viewport.tilemaps.length == 4 && viewport.tilemaps[0] == viewport.tilemap && viewport.tilemapOf(far) == null);
        check('world: each neighbour where it is', viewport.tilemapOf(b).layer('Sky').layerData.offsetX == b.worldX
            && viewport.tilemapOf(d).layer('Walls').layerData.offsetX == a.worldX + 5 && viewport.tilemapOf(d).layer('Walls').layerData.offsetY == a.worldY + a.pxHei);

        // One scale of depths: the layer under the actors is at the same depth in every level
        final under = (level:Level, name:String) -> viewport.tilemapOf(level).layer(name);
        check('world: depths from the place of the actors (${under(a, 'Things').depth}, ${under(c, 'Walls').depth}, ${viewport.ground.depth})',
            under(a, 'Things').depth == 100 && under(b, 'Things').depth == 100 && under(a, 'IntGrid_layer').depth == 99 && under(a, 'Sky').depth == 98
            && under(c, 'Walls').depth == 99.5 && under(d, 'Walls').depth == 99.5
            && viewport.ground.depth == 100.5 && viewport.actors.depth == 100.6);
        viewport.placeActors('Sky');
        check('world: another place for the actors in every level', under(a, 'Sky').depth == 100 && under(b, 'Sky').depth == 100 && under(a, 'Things').depth == 102
            && under(a, 'Sky').depthRange == 0.5 && under(c, 'Walls').depth == 99.5 && viewport.ground.depth == 100.5);
        viewport.placeActors();
        final raised = viewport.raiseTiles(['Sky'], ['IntGrid_layer']);
        check('world: tiles raised in every level', raised.length == 1 && under(b, 'Sky.raised') != null && under(a, 'Sky.raised').depth > 100.5
            && under(b, 'Sky.raised').depth < 100.6 && under(b, 'Sky.raised').layerData.offsetX == b.worldX && under(c, 'Walls').depth == 99.5);
        viewport.lowerTiles();
        seen();

        // The current level follows the target
        final hero = new ceramic.Visual();
        viewport.actors.add(hero);
        viewport.target = hero;
        viewport.followLevels = true;
        viewport.levelChangeTime = 0.5;
        // A camera that is exactly on its target, to check the view alone
        viewport.camera.followTarget = false;
        final step = () -> {
            viewport.camera.pos(hero.x, hero.y);
            viewport.update(1 / 60);
        };
        hero.pos(a.worldX + a.pxWid - 40, a.worldY + 100);
        viewport.jump();
        check('world: jump (${viewport.visibleX}, ${viewport.visibleY})', viewport.visibleX == a.worldX + a.pxWid - 160 && viewport.visibleY == a.worldY + 40
            && seen() == '');
        check('world: the level a point is in', viewport.levelAt(hero.x, hero.y) == a && viewport.levelAt(b.worldX, b.worldY) == b
            && viewport.levelAt(5005, 5005) == far && viewport.levelAt(a.worldX - 1, a.worldY) == null);

        // Walks to the right, into the second level: the view travels to it, as the easing says
        var biggest = 0.0;
        var backwards = 0;
        var changedAt = -1;
        var lastX = viewport.visibleX;
        final travel:Array<Float> = [];
        for (i in 0...120) {
            hero.x += 1;
            step();
            if (changedAt < 0 && viewport.level == b) changedAt = i;
            final moved = viewport.visibleX - lastX;
            if (moved > biggest) biggest = moved;
            if (moved < 0) backwards++;
            if (changedAt >= 0) travel.push(viewport.visibleX);
            lastX = viewport.visibleX;
        }
        text = seen();
        check('world: the level changes when the target enters another one ($text)', viewport.level == b && changedAt == 39
            && text == 'hide Shifted, hide Small, change ' + a.name + ' Second' && names() == 'Second,' + a.name && viewport.tilemap == viewport.tilemapOf(b));
        check('world: the view travels without a jump (at most $biggest a frame, $backwards backwards)', biggest < 13 && biggest > 1 && backwards == 0);
        check('world: the travel ends in the new level (${viewport.visibleX})', viewport.visibleX == b.worldX);
        // Half of the way at half of the time, slower at both ends
        final whole = b.worldX - (a.worldX + a.pxWid - 160);
        final at = (frame:Int) -> (travel[frame] - (a.worldX + a.pxWid - 160)) / whole;
        check('world: the travel follows the easing (${at(7)}, ${at(14)}, ${at(22)})', travel.length > 30 && at(7) < 0.2 && Math.abs(at(14) - 0.5) < 0.1 && at(22) > 0.8
            && Math.abs(at(29) - 1) < 0.01);

        // Back and forth across the edge: never a jump, and the view ends where it should
        biggest = 0;
        lastX = viewport.visibleX;
        for (i in 0...200) {
            hero.x += (i % 40 < 20) ? -3 : 3;
            if (i == 199) hero.x = a.worldX + a.pxWid - 3;
            step();
            final moved = Math.abs(viewport.visibleX - lastX);
            if (moved > biggest) biggest = moved;
            lastX = viewport.visibleX;
        }
        for (_ in 0...60) step();
        check('world: back and forth across the edge (at most $biggest a frame, ${viewport.visibleX})', biggest < 12 && viewport.level == a
            && viewport.visibleX == a.worldX + a.pxWid - 160);
        seen();

        // The margin is followed at once, by as much as it changes
        biggest = 0;
        lastX = viewport.visibleX;
        for (i in 0...40) {
            viewport.outsideMargin += 2;
            step();
            final moved = Math.abs(viewport.visibleX - lastX);
            if (moved > biggest) biggest = moved;
            lastX = viewport.visibleX;
        }
        check('world: the margin is followed as it changes (at most $biggest a frame, ${viewport.visibleX})', biggest == 2
            && viewport.visibleX == hero.x - 80);
        viewport.outsideMargin = 0;
        viewport.jump();

        // A level smaller than the view is in its middle
        hero.pos(c.worldX + 30, c.worldY + 20);
        viewport.jump();
        check('world: a small level is in the middle of the view (${viewport.visibleX}, ${viewport.visibleY})', viewport.level == c
            && viewport.visibleX == c.worldX + 32 - 80 && viewport.visibleY == c.worldY + 24 - 60);
        seen();

        // The view stays on its target from a level to the next one
        viewport.bounds = SHOWN;
        hero.pos(a.worldX + a.pxWid - 120, a.worldY + 100);
        viewport.jump();
        final outside = (margin:Float) -> {
            // How far from every level shown the worst point of the view is
            var worst = 0.0;
            var x = viewport.visibleX;
            while (x <= viewport.visibleX + 160) {
                var y = viewport.visibleY;
                while (y <= viewport.visibleY + 120) {
                    var nearest = 99999.0;
                    for (level in viewport.shownLevels) {
                        final dx = Math.max(Math.max(level.worldX - x, x - (level.worldX + level.pxWid)), 0);
                        final dy = Math.max(Math.max(level.worldY - y, y - (level.worldY + level.pxHei)), 0);
                        nearest = Math.min(nearest, Math.max(dx, dy));
                    }
                    worst = Math.max(worst, nearest);
                    y += 8;
                }
                x += 8;
            }
            worst;
        };
        var worst = 0.0;
        var slowest = 99.0;
        var fastest = 0.0;
        lastX = viewport.visibleX;
        for (i in 0...240) {
            hero.x += 1;
            step();
            worst = Math.max(worst, outside(0));
            final moved = viewport.visibleX - lastX;
            if (i > 0) { slowest = Math.min(slowest, moved); fastest = Math.max(fastest, moved); }
            lastX = viewport.visibleX;
        }
        check('shown: the view goes over the edge with its target ($slowest to $fastest a frame)', viewport.level == b && slowest == 1 && fastest == 1);
        check('shown: nothing outside of the levels is shown ($worst)', worst == 0);

        // Along the top of the two levels, where the small one is: the view does not go up
        // more than the margin allows
        for (margin in [0.0, 24.0]) {
            viewport.outsideMargin = margin;
            hero.pos(a.worldX + 100, a.worldY + 30);
            viewport.jump();
            worst = 0;
            biggest = 0;
            lastX = viewport.visibleX;
            var lastY = viewport.visibleY;
            for (i in 0...400) {
                // Into the second level and back, then up to the top, under the small level
                if (i < 150) hero.x += 2;
                else if (i < 250) hero.x -= 3;
                else if (hero.y > a.worldY + 4) hero.y -= 1;
                step();
                worst = Math.max(worst, outside(margin));
                final moved = Math.max(Math.abs(viewport.visibleX - lastX), Math.abs(viewport.visibleY - lastY));
                if (moved > biggest) biggest = moved;
                lastX = viewport.visibleX;
                lastY = viewport.visibleY;
            }
            for (_ in 0...60) {
                step();
                worst = Math.max(worst, outside(margin));
            }
            check('shown: with a margin of $margin, never more than it outside of the levels ($worst), and no jump ($biggest a frame)',
                worst <= margin && biggest < 12 && viewport.level == a);
        }
        viewport.outsideMargin = 0;
        viewport.bounds = LEVEL;
        seen();

        #if plugin_arcade
        // A body walks down from the first level into the one below, which is 5 pixels aside
        // of its grid: through the opening, and not through the wall
        hero.pos(a.worldX + 100, a.worldY + 100);
        viewport.jump();
        final physics = App.app.arcade.world;
        final body = new arcade.Body(0, 0, 6, 6);
        final walk = (fromX:Float) -> {
            body.reset(fromX, a.worldY + a.pxHei - 30, 6, 6);
            for (_ in 0...60) {
                body.prevX = body.x;
                body.prevY = body.y;
                body.y += 1.5;
                physics.collideBodyVsTilemaps(body, viewport.tilemaps, 'Walls');
            }
            body.y;
        };
        // The opening of the level below: columns 10 to 12 of a grid that starts 5 pixels aside
        final openX = d.worldX + 10 * 8 + 9;
        final through = walk(openX);
        final stopped = walk(d.worldX + 20 * 8 + 1);
        check('collisions: through the opening of a level that is not on the same grid ($through)', through == a.worldY + a.pxHei - 30 + 90);
        check('collisions: stopped by its wall ($stopped)', stopped == d.worldY - 6);
        body.destroy();
        #end

        // Without a world again: the level starts at zero, as before
        viewport.world = null;
        text = seen();
        check('world: without a world again ($text) (${names()})', names() == viewport.level.name && viewport.levelX(a) == 0
            && viewport.contentWidth == viewport.level.pxWid);
        viewport.destroy();
        check('world: nothing told when the viewport is destroyed (${seen()})', events.length == 0);

        for (made in [c, d, far]) {
            world.levels.remove(made);
            made.ceramicTilemap.tilesets = [];
            made.ceramicTilemap.destroy();
        }
        a.worldX = kept[0];
        a.worldY = kept[1];
        b.worldX = kept[2];
        b.worldY = kept[3];
        check('world: the world as it was', world.levels.length == count);

    }

    /**
     * At the edge of a level, the rules read the level that is next to it, when the world
     * says so and the two levels are on the same grid.
     */
    function rulesAtTheEdge():Void {

        final levels:Levels = assets.levels('things');
        if (levels == null) return;
        final world = levels.worlds[0];
        final a = world.levels[0];
        final b = world.levels[1];
        final kept = [a.worldX, a.worldY, b.worldX, b.worldY];
        final keptLayout = world.worldLayout;
        final keptOption = world.rulesReadNeighbours;
        world.worldLayout = Free;
        a.worldX = 0;
        a.worldY = 0;
        b.worldX = a.pxWid;
        b.worldY = 0;

        final gridA = a.layerInstance('IntGrid_layer');
        final gridB = b.layerInstance('IntGrid_layer');
        check('rules: the layers are there', gridA != null && gridB != null && gridA.intGrid != null && ceramic.LevelRuleRunner.canRun(gridA));
        if (gridA == null || gridB == null) return;
        final width = gridA.cWid;
        final height = gridA.cHei;
        final runner = ceramic.LevelRuleRunner.get(gridA);
        final tiles = () -> {
            runner.compute();
            runner.writeAutoLayerTiles().copy();
        };
        // The cells whose tiles are not the same in two results, as the smallest column found
        final firstColumn = (one:Array<Int>, other:Array<Int>) -> {
            final cells = (list:Array<Int>) -> {
                final by:Map<Int, String> = new Map();
                var i = 0;
                while (i + 6 < list.length) {
                    final cell = Std.int(list[i + 2] / 8) + Std.int(list[i + 3] / 8) * 1000;
                    by.set(cell, (by.exists(cell) ? by.get(cell) : '') + list[i] + ':' + list[i + 1] + ' ');
                    i += 7;
                }
                by;
            };
            final x = cells(one);
            final y = cells(other);
            var first = 9999;
            for (cell => text in x) if (y.get(cell) != text && cell % 1000 < first) first = cell % 1000;
            for (cell => text in y) if (x.get(cell) != text && cell % 1000 < first) first = cell % 1000;
            first;
        };
        final same = (one:Array<Int>, other:Array<Int>) -> firstColumn(one, other) == 9999;

        // What LDtk gives: nothing is read out of the level
        world.rulesReadNeighbours = false;
        final alone = tiles();
        check('rules: without the option, nothing is around (${@:privateAccess runner.around.signature})', @:privateAccess runner.around.signature == 0
            && @:privateAccess runner.around.getIntGridOutside(width, 3) == -1);

        // Walls and holes along the left edge of the second level
        final keptB = gridB.intGrid.copy();
        for (row in 0...gridB.cHei) gridB.setIntGrid(0, row, row % 4 < 2 ? 1 : 0);
        final stillAlone = tiles();
        check('rules: without the option, the level next to it changes nothing', same(alone, stillAlone));

        world.rulesReadNeighbours = true;
        final withNeighbour = tiles();
        final reach = @:privateAccess runner.around.reach;
        final first = firstColumn(alone, withNeighbour);
        check('rules: the values of the level next to it are read', @:privateAccess runner.around.getIntGridOutside(width, 0) == 1
            && @:privateAccess runner.around.getIntGridOutside(width, 2) == 0 && @:privateAccess runner.around.getIntGridOutside(width + 1, 5) == gridB.intGrid[1 + 5 * gridB.cWid]
            && @:privateAccess runner.around.getIntGridOutside(-1, 0) == -1 && @:privateAccess runner.around.getIntGridOutside(0, height) == -1);
        check('rules: the tiles change along that edge, and only there (from column $first of $width, reach $reach)', first < 9999 && first >= width - reach);
        check('rules: only these cells were computed again (${runner.lastComputeCells})', runner.lastComputeWasPartial
            && runner.lastComputeCells > 0 && runner.lastComputeCells < width * height);

        // The same tiles when everything is computed at once
        runner.incremental = false;
        final whole = tiles();
        runner.incremental = true;
        check('rules: the same tiles when the whole layer is computed', same(withNeighbour, whole) && !runner.lastComputeWasPartial);

        // A change in the level next to it refreshes this one
        tiles();
        for (row in 0...gridB.cHei) gridB.setIntGrid(0, row, row % 4 < 2 ? 0 : 1);
        final before = gridA.autoLayerTiles.copy();
        ceramic.LevelRuleRunner.refreshAutoLayersUsingSource(b, gridB);
        check('rules: a change next to the edge refreshes the neighbour', !same(before, gridA.autoLayerTiles));
        final changed:Array<ceramic.LevelLayer> = [];
        final again = ceramic.LevelRuleRunner.refreshAutoLayersOfWorld(world, null, changed);
        check('rules: nothing computed again when nothing changed ($again)', again == 0 && changed.length == 0);
        gridB.setIntGrid(Std.int(gridB.cWid / 2), 3, 1);
        ceramic.LevelRuleRunner.refreshAutoLayersUsingSource(b, gridB);
        tiles();
        check('rules: a change far from the edge computes nothing in the neighbour (${runner.lastComputeCells})', runner.lastComputeCells == 0);

        // A level that is not on the same grid is not read
        b.worldY = 3;
        final shifted = tiles();
        check('rules: a level that is not on the same grid is not read', same(alone, shifted) && @:privateAccess runner.around.signature == 0);
        // A level moved along the edge is read where it is now
        b.worldY = 16;
        tiles();
        check('rules: a level that was moved is read where it is', @:privateAccess runner.around.getIntGridOutside(width, 2) == gridB.intGrid[0]
            && @:privateAccess runner.around.getIntGridOutside(width, 1) == -1 && runner.lastComputeCells > 0);
        // Far away: nothing around
        b.worldX = a.pxWid + 800;
        final far = tiles();
        check('rules: a level that is far is not read', same(alone, far));

        for (i in 0...keptB.length) gridB.setIntGrid(i % gridB.cWid, Std.int(i / gridB.cWid), keptB[i]);
        world.worldLayout = keptLayout;
        world.rulesReadNeighbours = keptOption;
        a.worldX = kept[0];
        a.worldY = kept[1];
        b.worldX = kept[2];
        b.worldY = kept[3];
        ceramic.LevelRuleRunner.refreshAutoLayersUsingSource(b, gridB);
        ceramic.LevelRuleRunner.refreshAutoLayersOfWorld(world);
        check('rules: the levels as they were', same(alone, tiles()));

    }

    /** The gid of each tile, with `h` or `v` after it when it is flipped. */
    function gids(tiles:ceramic.ReadOnlyArray<ceramic.TilemapTile>):String {

        if (tiles == null) return 'null';
        return [for (i in 0...tiles.length) {
            final tile = tiles[i];
            (tile : Int) == 0 ? '0' : tile.gid + (tile.horizontalFlip ? 'h' : '') + (tile.verticalFlip ? 'v' : '');
        }].join(',');

    }

    /**
     * The name of the tileset each tile of a layer is drawn from, `-` for the one of the layer.
     * (A file written before a tileset had several images can name another tileset on a tile:
     * such a tile is read as a tile of the tileset of its layer, with a number above its own.)
     */
    function tilesetNames(layer:ceramic.LevelLayer, tiles:Array<Int>):String {

        if (tiles == null) return 'null';
        return [for (i in 0...Std.int(tiles.length / 7)) {
            final image = layer.tileset.imageOfTile(tiles[i * 7]);
            image == null ? '?' : (image.tileset == layer.tileset ? '-' : image.tileset.name);
        }].join(',');

    }

    /** The tiles of a layer as they are kept, the number of each one counted in its own image. */
    function tilesInImages(layer:ceramic.LevelLayer, tiles:Array<Int>):String {

        if (tiles == null) return 'null';
        return [for (i in 0...tiles.length) i % 7 == 0 ? layer.tileset.tileInImage(tiles[i]) : tiles[i]].join(',');

    }

    /**
     * mixed.levels: a layer of tiles and a layer of rules that draw with two tilesets, in
     * two levels. The second level gives its layer of tiles another tileset.
     */
    function ownTilesets():Void {

        final levels:Levels = assets.levels('mixed');
        check('own tilesets: data', levels != null);
        if (levels == null) return;
        final ground = levels.defs.tileset('ground');
        final furniture = levels.defs.tileset('furniture');
        check('own tilesets: images loaded', ground.ceramicTileset.image.texture != null && furniture.ceramicTileset.image.texture != null);
        check('own tilesets: first gids (${ground.ceramicTileset.firstGid}, ${furniture.ceramicTileset.firstGid})',
            ground.ceramicTileset.firstGid == 1 && furniture.ceramicTileset.firstGid == 9);

        final a = levels.worlds[0].levels[0];
        final b = levels.worlds[0].levels[1];
        final decorA = a.layerInstances[0];
        final wallsA = a.layerInstances[1];
        final decorB = b.layerInstances[0];
        final wallsB = b.layerInstances[1];

        // Tiles put down by hand
        check('own tilesets: tiles, with their place in their own tileset (${decorA.gridTiles})',
            tilesInImages(decorA, decorA.gridTiles) == '0,0,0,16,0,0,4096,4,0,16,16,16,16,4096,2,1,32,16,32,0,4096,5,0,48,16,16,16,4096,2,0,48,16,32,0,4096');
        check('own tilesets: tileset of each tile (${tilesetNames(decorA, decorA.gridTiles)})', tilesetNames(decorA, decorA.gridTiles) == '-,furniture,-,-,furniture');
        final decorDataA = a.ceramicTilemap.layer('Decor');
        check('own tilesets: gids of tiles (${gids(decorDataA.tiles)})', gids(decorDataA.tiles) == '0,0,0,0,1,13,3h,6,0,0,0,0,0,0,0,11');
        check('own tilesets: the tilemap has both tilesets', [for (tileset in a.ceramicTilemap.tilesets) tileset.name].join(',') == 'ground,furniture');
        final plain = assets.levels('caves').worlds[0].levels[0];
        var none = true;
        for (layer in plain.layerInstances) {
            if (layer.tileset == null) continue;
            if (tilesetNames(layer, layer.gridTiles).indexOf('C') != -1 || tilesetNames(layer, layer.autoLayerTiles).indexOf('C') != -1) none = false;
            for (i in 0...Std.int(layer.autoLayerTiles.length / 7)) if (layer.autoLayerTiles[i * 7] >= layer.tileset.endOfTiles()) none = false;
        }
        check('own tilesets: every tile of a file that has none is a tile of the tileset of its layer', none);

        // A level gives its layer another tileset: a tile can still name the one of the definition
        check('own tilesets: layer of a level with its own tileset', decorB.tileset == furniture && decorB.def.name == 'Decor');
        check('own tilesets: its tiles (${decorB.gridTiles})', tilesInImages(decorB, decorB.gridTiles) == '1,0,0,0,16,0,4096,6,0,16,0,32,16,4096,3,0,48,0,0,16,4096');
        check('own tilesets: tileset of each of its tiles (${tilesetNames(decorB, decorB.gridTiles)})', tilesetNames(decorB, decorB.gridTiles) == '-,ground,-');
        check('own tilesets: gids of its tiles (${gids(b.ceramicTilemap.layer('Decor').tiles)})', gids(b.ceramicTilemap.layer('Decor').tiles) == '10,7,0,12,0,0,0,0,0,0,0,0');

        // Groups of rules
        final wallsDef = levels.defs.layer('Walls');
        check('own tilesets: tileset of a group of rules', wallsDef.autoRuleGroup('Own').tileset == furniture && wallsDef.autoRuleGroup('Plain').tileset == null
            && wallsDef.autoRuleGroup('Same').tileset == ground);
        // (two cells of the second row have a value, and a tile of the other layer that hides what the rules give there)
        check('own tilesets: tiles of rules, with their place in their own tileset (${wallsA.autoLayerTiles})',
            tilesInImages(wallsA, wallsA.autoLayerTiles) == '3,0,48,0,48,0,4096,0,0,0,0,0,0,4096,4,0,16,0,16,16,4096,1,0,0,0,16,0,4096');
        check('own tilesets: tileset of each tile of rules (${tilesetNames(wallsA, wallsA.autoLayerTiles)})', tilesetNames(wallsA, wallsA.autoLayerTiles) == '-,furniture,furniture,-');
        final wallsDataA = a.ceramicTilemap.layer('Walls');
        check('own tilesets: gids of tiles of rules (${gids(wallsDataA.computedTiles)})', gids(wallsDataA.computedTiles) == '9,13,0,4,0,0,0,0,2,0,0,0,0,0,0,0');
        // A stamp is laid out as its tiles are in their own tileset, and a group a level turns on
        check('own tilesets: stamp and optional group (${wallsB.autoLayerTiles})',
            tilesInImages(wallsB, wallsB.autoLayerTiles) == '5,0,32,0,32,16,4096,2,0,32,16,32,0,4096,3,0,0,32,0,16,4096');
        check('own tilesets: their tilesets (${tilesetNames(wallsB, wallsB.autoLayerTiles)})', tilesetNames(wallsB, wallsB.autoLayerTiles) == 'furniture,furniture,furniture');
        check('own tilesets: their gids (${gids(b.ceramicTilemap.layer('Walls').computedTiles)})', gids(b.ceramicTilemap.layer('Walls').computedTiles) == '0,0,14,0,0,0,11,0,12,0,0,0');

        // Computed again, all at once then around a change
        wallsA.setIntGrid(2, 0, 2);
        ceramic.LevelRuleRunner.refreshAutoLayersUsingSource(a, wallsA);
        check('own tilesets: rules computed again around a change (${gids(wallsDataA.computedTiles)})', ceramic.LevelRuleRunner.get(wallsA).lastComputeWasPartial
            && gids(wallsDataA.computedTiles) == '9,13,13,4,0,0,0,0,2,0,0,0,0,0,0,0' && tilesetNames(wallsA, wallsA.autoLayerTiles) == '-,furniture,furniture,furniture,-');
        wallsA.setIntGrid(2, 0, 4);
        ceramic.LevelRuleRunner.refreshAutoLayersUsingSource(a, wallsA);
        check('own tilesets: and back', gids(wallsDataA.computedTiles) == '9,13,0,4,0,0,0,0,2,0,0,0,0,0,0,0' && tilesetNames(wallsA, wallsA.autoLayerTiles) == '-,furniture,furniture,-');

        // Tiles changed by hand: a tile is one number, whichever tileset it came from
        final kept = decorA.gridTiles[7];
        decorA.gridTiles[7] = 5;
        ceramic.LevelsParser.refreshTileLayerData(decorA);
        check('own tilesets: a tile changed by hand (${gids(decorDataA.tiles)})', gids(decorDataA.tiles).split(',')[5] == '6');
        decorA.gridTiles[7] = kept;
        ceramic.LevelsParser.refreshTileLayerData(decorA);
        check('own tilesets: and back', gids(decorDataA.tiles) == '0,0,0,0,1,13,3h,6,0,0,0,0,0,0,0,11');

        // Raised tiles keep their tileset: a tile is its gid
        final viewport = new ceramic.LevelViewport();
        viewport.size(64, 32);
        viewport.level = a;
        final raised = viewport.raiseTiles(['Decor', 'Walls'], ['Walls']);
        check('own tilesets: two raised layers', raised.length == 2);
        final stands = (cell:Int) -> (wallsA.intGrid[cell] : Int) != 0;
        final decorRaised = viewport.tilemap.layer('Decor.raised');
        final wallsRaised = viewport.tilemap.layer('Walls.raised');
        if (decorRaised != null && wallsRaised != null) {
            check('own tilesets: raised tiles (${gids(decorRaised.layerData.tiles)})', gids(decorRaised.layerData.tiles) == '0,0,0,0,0,13,0,6,0,0,0,0,0,0,0,11'
                && shared(decorDataA.tiles, viewport.tilemap.layer('Decor').layerData.tiles, decorRaised.layerData.tiles, 8, stands));
            check('own tilesets: raised tiles of rules (${gids(wallsRaised.layerData.tiles)})', gids(wallsRaised.layerData.tiles) == '9,13,0,4,0,0,0,0,2,0,0,0,0,0,0,0'
                && shared(wallsDataA.computedTiles, viewport.tilemap.layer('Walls').layerData.computedTiles, wallsRaised.layerData.tiles, 8, stands));
        }
        else fail('own tilesets: raised layers');
        viewport.destroy();

        // An LDtk project has one tileset per layer: what names another one is left out, rules included
        final text = mixedText.text;
        check('own tilesets: text of the file', text != null && text.length > 0);
        if (text == null) return;
        final doc = new ceramic.LevelsParser().readDocument(text);
        final before = ceramic.LevelsJson.print(doc);
        final ldtk = ceramic.LevelsExport.toLdtk(doc, levels);
        check('own tilesets: an export does not change the document', ceramic.LevelsJson.print(doc) == before);
        final ldtkLevels = ceramic.LevelsFormat.items(ldtk.get('levels'));
        final tilesOf = (level:Int, layer:Int, key:String) -> ceramic.LevelsFormat.items(ceramic.LevelsFormat.items(ldtkLevels[level].get('layerInstances'))[layer].get(key));
        final ids = (tiles:Array<ceramic.LevelsJson.LevelsJsonObject>) -> [for (tile in tiles) Std.string(tile.get('t'))].join(',');
        final rules = (tiles:Array<ceramic.LevelsJson.LevelsJsonObject>) -> [for (tile in tiles) Std.string((tile.get('d') : Array<Int>)[0])].join(',');
        check('own tilesets: exported tiles (${ids(tilesOf(0, 0, 'gridTiles'))} and ${ids(tilesOf(1, 0, 'gridTiles'))})',
            ids(tilesOf(0, 0, 'gridTiles')) == '0,2,5' && ids(tilesOf(1, 0, 'gridTiles')) == '1,3');
        // (a tile that was left out does not hide what the rules give in its cell anymore: one more tile there)
        check('own tilesets: exported tiles of rules (${ids(tilesOf(0, 1, 'autoLayerTiles'))} of rules ${rules(tilesOf(0, 1, 'autoLayerTiles'))})',
            ids(tilesOf(0, 1, 'autoLayerTiles')) == '3,1,1' && rules(tilesOf(0, 1, 'autoLayerTiles')) == '104,101,101' && tilesOf(1, 1, 'autoLayerTiles').length == 0);

    }

    /**
     * images.levels: the levels of mixed.levels, written with one tileset that has the two
     * images. A tile is one number, and the number says the image: the tiles of the second
     * image start at 10000.
     */
    function twoImages():Void {

        final levels:Levels = assets.levels('images');
        check('two images: data', levels != null);
        if (levels == null) return;
        final set = levels.defs.tileset('set');
        check('two images: one tileset, two images', levels.defs.tilesets.length == 1 && set.images.length == 2);
        final first = set.images[0];
        final second = set.images[1];
        check('two images: what each image says', first.relPath == 'mixed/ground.png' && first.firstId == 0 && first.cWid == 4 && first.cHei == 2
            && second.relPath == 'mixed/furniture.png' && second.firstId == 10000 && second.cWid == 3 && second.cHei == 2 && second.tileset == set);
        check('two images: found by their file', set.image('mixed/furniture.png') == second && set.image('nothing.png') == null);
        check('two images: the tileset answers for its first image', set.ceramicTileset == first.ceramicTileset && set.relPath == first.relPath && set.cWid == 4);
        check('two images: images loaded', first.ceramicTileset.image.texture != null && second.ceramicTileset.image.texture != null
            && first.ceramicTileset.image.texture != second.ceramicTileset.image.texture);
        check('two images: first gids (${first.ceramicTileset.firstGid}, ${second.ceramicTileset.firstGid})',
            first.ceramicTileset.firstGid == 1 && second.ceramicTileset.firstGid == 10001);
        check('two images: end of the tiles (${set.endOfTiles()})', set.endOfTiles() == 10006);
        check('two images: image of a tile', set.imageOfTile(5) == first && set.imageOfTile(10004) == second && set.imageOfTile(-1) == null
            && set.tileInImage(10004) == 4 && set.tileInImage(5) == 5 && set.firstIdOfImage(second) == 10000);
        check('two images: place of a tile in its image', set.tileSourceX(10004) == 16 && set.tileSourceY(10004) == 16 && set.tileSourceX(5) == 16 && set.tileSourceY(5) == 16
            && set.tileSourceX(3) == 48 && set.tileSourceY(10002) == 0);
        check('two images: gid of a tile and back', set.gidOfTile(10004) == 10005 && set.gidOfTile(0) == 1 && set.tileOfGid(10005) == 10004 && set.tileOfGid(1) == 0
            && set.tileOfGid(9) == -1 && set.gidOfTile(-1) == 0);

        final a = levels.worlds[0].levels[0];
        final b = levels.worlds[0].levels[1];
        final decorA = a.layerInstances[1];
        final wallsA = a.layerInstances[2];
        final wallsB = b.layerInstances[2];

        // Tiles put down by hand: two images in one layer
        check('two images: tiles (${decorA.gridTiles})',
            decorA.gridTiles.join(',') == '0,0,0,16,0,0,4096,10004,0,16,16,16,16,4096,2,1,32,16,32,0,4096,5,0,48,16,16,16,4096,10002,0,48,16,32,0,4096');
        final decorDataA = a.ceramicTilemap.layer('Decor');
        check('two images: gids of tiles (${gids(decorDataA.tiles)})', gids(decorDataA.tiles) == '0,0,0,0,1,10005,3h,6,0,0,0,0,0,0,0,10003');
        check('two images: the tilemap has a tileset for each image', a.ceramicTilemap.tilesets.length == 2
            && a.ceramicTilemap.tilesets.contains(first.ceramicTileset) && a.ceramicTilemap.tilesets.contains(second.ceramicTileset));
        check('two images: each one says its tileset', first.ceramicTileset.levelTileset == set && second.ceramicTileset.levelTileset == set);

        // Rules that take their tiles from the two images
        check('two images: tiles of rules (${wallsA.autoLayerTiles})',
            wallsA.autoLayerTiles.join(',') == '3,0,48,0,48,0,4096,10000,0,0,0,0,0,4096,10004,0,16,0,16,16,4096,1,0,0,0,16,0,4096');
        final wallsDataA = a.ceramicTilemap.layer('Walls');
        check('two images: gids of tiles of rules (${gids(wallsDataA.computedTiles)})', gids(wallsDataA.computedTiles) == '10001,10005,0,4,0,0,0,0,2,0,0,0,0,0,0,0');
        // A stamp is laid out as its tiles are in their own image
        check('two images: stamp and optional group (${wallsB.autoLayerTiles})',
            wallsB.autoLayerTiles.join(',') == '10005,0,32,0,32,16,4096,10002,0,32,16,32,0,4096,10003,0,0,32,0,16,4096');
        check('two images: their gids (${gids(b.ceramicTilemap.layer('Walls').computedTiles)})', gids(b.ceramicTilemap.layer('Walls').computedTiles) == '0,0,10006,0,0,0,10003,0,10004,0,0,0');
        wallsA.setIntGrid(2, 0, 2);
        ceramic.LevelRuleRunner.refreshAutoLayersUsingSource(a, wallsA);
        check('two images: rules computed again around a change (${gids(wallsDataA.computedTiles)})', ceramic.LevelRuleRunner.get(wallsA).lastComputeWasPartial
            && gids(wallsDataA.computedTiles) == '10001,10005,10005,4,0,0,0,0,2,0,0,0,0,0,0,0');
        wallsA.setIntGrid(2, 0, 4);
        ceramic.LevelRuleRunner.refreshAutoLayersUsingSource(a, wallsA);
        check('two images: and back', gids(wallsDataA.computedTiles) == '10001,10005,0,4,0,0,0,0,2,0,0,0,0,0,0,0');

        // A rectangle of the tileset says its image, and is in the first one when it says none
        final chair = levels.defs.entity('Chair');
        final stone = levels.defs.entity('Stone');
        check('two images: tile of a type', chair != null && chair.tileRect.tileset == set && chair.tileRect.image == second && chair.tileRect.x == 16 && chair.tileRect.y == 16
            && chair.tileTexture == second.ceramicTileset.image.texture && chair.tileRect.texture == chair.tileTexture);
        check('two images: tile of a type that names no image', stone != null && stone.tileRect.image == first && stone.tileTexture == first.ceramicTileset.image.texture);
        final chairs = a.layerInstances[0].entityInstances;
        check('two images: entities', chairs != null && chairs.length == 2);
        if (chairs != null && chairs.length == 2) {
            final sign:ceramic.LevelTilesetRectangle = cast chairs[0].fieldInstance('sign').value;
            final other:ceramic.LevelTilesetRectangle = cast chairs[1].fieldInstance('sign').value;
            check('two images: tile of a field', sign != null && sign.tileset == set && sign.image == second && sign.x == 32 && sign.y == 0);
            check('two images: tile of a field that names no image', other != null && other.tileset == set && other.image == first && other.x == 48);
        }

        // An LDtk project has one image per tileset: one tileset is written for each image, and a layer that has tiles
        // of two images keeps the ones of the image it uses the most. What is left out is said
        final text = imagesText.text;
        check('two images: text of the file', text != null && text.length > 0);
        if (text == null) return;
        final doc = new ceramic.LevelsParser().readDocument(text);
        final before = ceramic.LevelsJson.print(doc);
        final leftOut:Array<String> = [];
        final ldtk = ceramic.LevelsExport.toLdtk(doc, levels, leftOut);
        check('two images: an export does not change the document', ceramic.LevelsJson.print(doc) == before);
        final ldtkDefs:ceramic.LevelsJson.LevelsJsonObject = ldtk.get('defs');
        final ldtkTilesets = ceramic.LevelsFormat.items(ldtkDefs.get('tilesets'));
        final written = [for (tileset in ldtkTilesets) tileset.get('identifier') + ' ' + tileset.get('relPath') + ' ' + tileset.get('pxWid')].join(', ');
        check('two images: one LDtk tileset per image ($written)', written == 'set_ground mixed/ground.png 64, set_furniture mixed/furniture.png 48');
        final ldtkLevels = ceramic.LevelsFormat.items(ldtk.get('levels'));
        final tilesOf = (level:Int, layer:Int, key:String) -> ceramic.LevelsFormat.items(ceramic.LevelsFormat.items(ldtkLevels[level].get('layerInstances'))[layer].get(key));
        final ids = (tiles:Array<ceramic.LevelsJson.LevelsJsonObject>) -> [for (tile in tiles) Std.string(tile.get('t'))].join(',');
        check('two images: exported tiles, numbered in their image (${ids(tilesOf(0, 1, 'gridTiles'))})', ids(tilesOf(0, 1, 'gridTiles')) == '0,2,5');
        check('two images: what is left out is said (${leftOut.length})', leftOut.length > 0);

    }

    /**
     * A file written before a tileset had several images, and the same file with its tilesets
     * written as lists of images: the same tiles and the same gids.
     */
    function oldFilesAsNewOnes():Void {

        final text = mixedText.text;
        if (text == null) return;
        final parser = new ceramic.LevelsParser();
        final texts:Array<String> = [];
        for (asNew in [false, true]) {
            final doc = parser.readDocument(text);
            if (asNew) {
                ceramic.LevelsFormat.toImages(doc);
                var listed = true;
                for (tileset in ceramic.LevelsFormat.items(doc.get('tilesets'))) {
                    if (tileset.get('image') != null || ceramic.LevelsFormat.items(tileset.get('images')).length != 1) listed = false;
                }
                check('old and new: the tilesets of the file list their images', listed);
            }
            final levels = parser.levelsOfDocument(doc);
            parser.loadTilemaps(levels, null, []);
            ceramic.LevelRuleRunner.computeAll(levels);
            parser.loadLevelTilemaps(levels);
            var out = '';
            for (tileset in levels.defs.tilesets) out += tileset.name + ' ' + tileset.images.length + ' ' + tileset.ceramicTileset.firstGid + ' ' + tileset.relPath + ' ' + tileset.cWid + 'x' + tileset.cHei + '\n';
            for (level in levels.worlds[0].levels) {
                for (layer in level.layerInstances) {
                    out += layer.def.name + ' ' + layer.gridTiles + ' ' + layer.autoLayerTiles + '\n';
                    final data = level.ceramicTilemap.layer(layer.def.name);
                    out += gids(data.tiles) + ' ' + gids(data.computedTiles) + '\n';
                }
            }
            texts.push(out);
            levels.destroy();
        }
        check('old and new: the same tiles and gids (${texts[0].length} characters)', texts[0].length > 200 && texts[0] == texts[1]);

    }

    /**
     * A file written before a tileset had several images, where tiles, groups of rules and a
     * layer of a level name a tileset of their own, and the same file written as a file is
     * now (`LevelsFormat.withoutNamedTilesets`): every tile is the same tile of the same
     * image, at the same place.
     */
    function oldFilesWithoutNamedTilesets():Void {

        final text = mixedText.text;
        if (text == null) return;
        final parser = new ceramic.LevelsParser();
        final texts:Array<String> = [];
        for (asNew in [false, true]) {
            final doc = parser.readDocument(text);
            if (asNew) {
                final leftOut:Array<String> = [];
                ceramic.LevelsFormat.withoutNamedTilesets(doc, leftOut);
                check('without named tilesets: nothing is left out (${leftOut.join(' / ')})', leftOut.length == 0);
                check('without named tilesets: one tileset is left', ceramic.LevelsFormat.items(doc.get('tilesets')).length == 1 && !ceramic.LevelsFormat.namesTilesets(doc));
            }
            final levels = parser.levelsOfDocument(doc);
            parser.loadTilemaps(levels, null, []);
            ceramic.LevelRuleRunner.computeAll(levels);
            parser.loadLevelTilemaps(levels);
            var out = '';
            for (level in levels.worlds[0].levels) {
                for (layer in level.layerInstances) {
                    out += level.name + ' ' + layer.def.name + ' ' + drawnTiles(layer, layer.gridTiles) + ' | ' + drawnTiles(layer, layer.autoLayerTiles) + '\n';
                }
            }
            texts.push(out);
            levels.destroy();
        }
        check('without named tilesets: the same tiles of the same images (${texts[0].length} characters)', texts[0].length > 200 && texts[0] == texts[1]);

    }

    /** The tiles of a layer as they are drawn: the file of the image of each one, its number in that image, then where and how. */
    function drawnTiles(layer:ceramic.LevelLayer, tiles:Array<Int>):String {

        if (tiles == null || layer.tileset == null) return 'none';
        return [for (i in 0...Std.int(tiles.length / 7)) {
            final image = layer.tileset.imageOfTile(tiles[i * 7]);
            (image != null ? image.relPath : '?') + ':' + layer.tileset.tileInImage(tiles[i * 7]) + ':' + [for (n in 1...7) tiles[i * 7 + n]].join(':');
        }].join(',');

    }

    /**
     * How an editor draws the cells of an IntGrid layer (`display`, `inactiveDisplay`): read with their
     * defaults, and kept by an export to LDtk and back.
     */
    function layerDisplay():Void {

        final text = mixedText.text;
        if (text == null) return;
        final parser = new ceramic.LevelsParser();
        final doc = parser.readDocument(text);
        final defs = ceramic.LevelsFormat.items(doc.get('layers'));
        final grid = [for (def in defs) if (def.get('type') == 'IntGrid') def][0];
        check('layer display: an IntGrid layer in the file', grid != null);
        if (grid == null) return;
        final name:String = grid.get('name');

        // A layer that says nothing is filled while it is edited, and not shown otherwise
        var read = parser.levelsOfDocument(doc).defs.layer(name);
        check('layer display: defaults (${read.display}, ${read.inactiveDisplay})', read.display.join(',') == 'Fill' && read.inactiveDisplay.length == 0);

        // What it says is read in the order of the format, and what the format does not know is left out
        grid.set('display', (['Outline', 'Fill', 'Dots'] : Array<Dynamic>));
        grid.set('inactiveDisplay', (['Hatch'] : Array<Dynamic>));
        read = parser.levelsOfDocument(doc).defs.layer(name);
        check('layer display: read (${read.display}, ${read.inactiveDisplay})', read.display.join(',') == 'Fill,Outline' && read.inactiveDisplay.join(',') == 'Hatch');

        // An empty list is not the default: nothing is drawn
        grid.set('display', ([] : Array<Dynamic>));
        read = parser.levelsOfDocument(doc).defs.layer(name);
        check('layer display: empty (${read.display})', read.display.length == 0);

        // LDtk does not know the two keys: an export writes them as they are, and an import gives them back
        grid.set('display', (['Fill', 'Hatch'] : Array<Dynamic>));
        final back = ceramic.LevelsFormat.fromLdtk(ceramic.LevelsFormat.toLdtk(ceramic.LevelsFormat.withOneImagePerTileset(doc)));
        final again = [for (def in ceramic.LevelsFormat.items(back.get('layers'))) if (def.get('name') == name) def][0];
        check('layer display: kept by LDtk and back', again != null && ceramic.LevelsJson.print(again.get('display')) == ceramic.LevelsJson.print(grid.get('display'))
            && ceramic.LevelsJson.print(again.get('inactiveDisplay')) == ceramic.LevelsJson.print(grid.get('inactiveDisplay')));

    }

    #if (web && clay)

    /**
     * The first level of a file (mixed.levels, then images.levels that gives the same picture
     * from one tileset of two images) drawn in a texture, its layers as quads then as meshes:
     * each cell has the color of the tile that is expected there.
     */
    function tilesDrawn(file:String, what:String, done:()->Void):Void {

        final levels:Levels = assets.levels(file);
        if (levels == null) {
            done();
            return;
        }
        final level = levels.worlds[0].levels[0];
        final filters:Array<ceramic.Filter> = [];
        for (type in [ceramic.TilemapRenderType.QUAD, ceramic.TilemapRenderType.MESH]) {
            final filter = new ceramic.Filter();
            filter.size(64, 32);
            filter.density = 1;
            filter.textureFilter = NEAREST;
            filter.pos(filters.length * 80, 0);
            App.app.screen.add(filter);
            final tilemap = new ceramic.Tilemap();
            tilemap.onCreateLayer(this, (tilemap, layer) -> layer.renderType = type);
            tilemap.tilemapData = level.ceramicTilemap;
            filter.content.add(tilemap);
            filters.push(filter);
        }

        final background = level.ceramicTilemap.backgroundColor.rgb;
        // x, y, then the color: the middle of each cell, and a corner where a tile shows the one under it
        final expected = [
            [8, 8, 40, 200, 40], [1, 1, 250, 130, 10], [24, 8, 90, 50, 20], [40, 8, background.red, background.green, background.blue], [56, 8, 200, 200, 40],
            [8, 24, 200, 40, 40], [24, 24, 90, 50, 20], [40, 24, 40, 40, 200], [56, 24, 10, 250, 130], [49, 17, 40, 200, 200]
        ];

        var frames = 0;
        App.app.onUpdate(this, delta -> {
            frames++;
            if (frames != 6) return;
            for (f in 0...filters.length) {
                final name = f == 0 ? 'quads' : 'meshes';
                final pixels = filters[f].renderTexture.fetchPixels();
                check('$what drawn as $name: pixels', pixels != null && pixels.length == 64 * 32 * 4);
                if (pixels == null || pixels.length != 64 * 32 * 4) continue;
                var wrong = '';
                for (at in expected) {
                    final i = (at[1] * 64 + at[0]) * 4;
                    if (pixels[i] != at[2] || pixels[i + 1] != at[3] || pixels[i + 2] != at[4]) {
                        wrong += ' at ${at[0]},${at[1]}: ${pixels[i]} ${pixels[i + 1]} ${pixels[i + 2]}, expected ${at[2]} ${at[3]} ${at[4]};';
                    }
                }
                check('$what drawn as $name: every cell has its tile$wrong', wrong == '');
                var textures = 0;
                final seen:Array<ceramic.Texture> = [];
                final tilemap:ceramic.Tilemap = cast filters[f].content.children[0];
                final decor = tilemap.layer('Decor');
                if (f == 0) for (quad in decor.tileQuads) { if (!seen.contains(quad.texture)) seen.push(quad.texture); }
                else for (mesh in decor.tileMeshes) { if (!seen.contains(mesh.texture)) seen.push(mesh.texture); }
                check('$what drawn as $name: one layer, two textures (${seen.length})', seen.length == 2);
            }
            for (filter in filters) filter.destroy();
            done();
        });

    }

    #end

    /**
     * Whether each tile of `all` is in `raised` when `stands` says so for its cell, in
     * `lowered` otherwise, and nowhere else.
     */
    function shared(all:ceramic.ReadOnlyArray<ceramic.TilemapTile>, lowered:ceramic.ReadOnlyArray<ceramic.TilemapTile>,
        raised:ceramic.ReadOnlyArray<ceramic.TilemapTile>, cells:Int, stands:(cell:Int)->Bool):Bool {

        if (all == null || lowered == null || raised == null || lowered.length != all.length || raised.length != all.length) return false;
        var moved = 0;
        for (i in 0...all.length) {
            final up = stands(i % cells);
            if ((raised[i] : Int) != (up ? (all[i] : Int) : 0)) return false;
            if ((lowered[i] : Int) != (up ? 0 : (all[i] : Int))) return false;
            if (up && (all[i] : Int) != 0) moved++;
        }
        return moved > 0;

    }

    function sameTiles(a:ceramic.ReadOnlyArray<ceramic.TilemapTile>, b:ceramic.ReadOnlyArray<ceramic.TilemapTile>):Bool {

        if (a == null || b == null) return a == null && b == null;
        if (a.length != b.length) return false;
        for (i in 0...a.length) {
            if ((a[i] : Int) != (b[i] : Int)) return false;
        }
        return true;

    }

    function check(name:String, ok:Bool):Void {

        checks++;
        if (!ok) fail(name);

    }

    function fail(name:String):Void {

        failures++;
        App.app.logger.error('FAILED $name');

    }

    var finished = false;

    function finish():Void {

        if (finished) return;
        finished = true;
        App.app.logger.info('levels: $checks checks, $failures failed');
        #if (headless && nodejs)
        js.Node.process.exit(failures == 0 ? 0 : 1);
        #elseif (web && clay)
        ceramic.Timer.delay(this, 0.2, () -> {
            // The window closes once the result is printed
            final runner:Any = backend.ElectronRunner.electronRunner;
            final quitApp:Any = runner != null ? Reflect.field(runner, 'quitApp') : null;
            if (quitApp != null) Reflect.callMethod(runner, quitApp, []);
        });
        #end
        #if unity
        // (in Unity, the run of play mode ends when the app quits: see CeramicBatchMode)
        App.app.quit();
        #end

    }

}
