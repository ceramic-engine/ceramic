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
 */
class Project extends Entity {

    var checks = 0;

    var failures = 0;

    var assets:Assets;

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
        assets.onceComplete(this, success -> {
            try {
                check('assets: loaded', success);
                sameAsLdtk();
                spawnOfALevel();
                typeOfTheProject();
                spawnFromASave();
                levelViewport();
                spawnOfAWorld();
            }
            catch (e:Dynamic) {
                fail('uncaught: $e');
            }
            imageLoadedAfter(finish);
        });
        assets.load();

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
                levels.defs.tilesets[t].opaqueTiles = ldtk.defs.tilesets[t].opaqueTiles;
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
        #end
        #if unity
        // (in Unity, the run of play mode ends when the app quits: see CeramicBatchMode)
        App.app.quit();
        #end

    }

}
