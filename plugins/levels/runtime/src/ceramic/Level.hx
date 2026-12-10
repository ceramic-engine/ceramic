package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

/**
 * Represents a single level in an LDtk world.
 *
 * Contains all the layer instances, entities, and properties for one game level.
 * Levels can reference external data files in multi-file projects.
 *
 * Each level has:
 * - Position in world coordinates
 * - Background settings
 * - Layer instances with tiles and entities
 * - Custom field values
 */
class Level {

    /**
     * The `LevelWorld` object this level belong to
     */
    public var world:LevelWorld;

    /**
     * The Ceramic tilemap generated from this level
     */
    public var ceramicTilemap:TilemapData = null;

    /**
     * Background color of the level
     */
    public var bgColor:Color;

    /**
     * Position informations of the background image, if there is one. (can be `null`)
     */
    public var bgPos:LevelBackgroundPosition;

    /**
     * The _optional_ relative path to the level background image. (can be null)
     */
    public var bgRelPath:String;

    /**
     * An array listing all other levels touching this one on the world map.
     * Only relevant for world layouts where level spatial positioning is manual (ie. GridVania, Free). For Horizontal and Vertical layouts, this array is always empty.
     */
    public var neighbours:Array<LevelNeighbour>;

    /**
     * This value is not null if the project option "Save levels separately" is enabled. In this case, this relative path points to the level Json file.
     */
    public var externalRelPath:String;

    /**
     * An array containing this level custom field values.
     */
    public var fieldInstances:Array<LevelField>;

    /**
     * User defined unique identifier
     */
    public var identifier:String;

    /**
     * Unique instance identifier
     */
    public var iid:String;

    /**
     * An array containing all Layer instances. IMPORTANT: if the project option "Save levels separately" is enabled, this field will be `null`.
     * This array is sorted in display order: the 1st layer is the top-most and the last is behind.
     */
    public var layerInstances:Array<LevelLayer>;

    /**
     * Width of the level in pixels
     */
    public var pxWid:Int;

    /**
     * Height of the level in pixels
     */
    public var pxHei:Int;

    /**
     * Unique Int identifier
     */
    public var uid:Int;

    /**
     * Index that represents the "depth" of the level in the world. Default is 0, greater means "above", lower means "below".
     * This value is mostly used for display only and is intended to make stacking of levels easier to manage.
     */
    public var worldDepth:Int;

    /**
     * World X coordinate in pixels.
     * Only relevant for world layouts where level spatial positioning is manual (ie. GridVania, Free). For Horizontal and Vertical layouts, the value is always -1 here.
     */
    public var worldX:Int;

    /**
     * World Y coordinate in pixels.
     * Only relevant for world layouts where level spatial positioning is manual (ie. GridVania, Free). For Horizontal and Vertical layouts, the value is always -1 here.
     */
    public var worldY:Int;

    /**
     * Root random seed of this level, used to derive the per-layer Auto-layer seeds (`LevelLayer.seed`).
     * `-1` if the level predates LDtk 1.5.4 (per-layer seeds are then independent).
     */
    public var seed:Int = -1;

    public function new(?levelsData:Levels, ?world:LevelWorld, ?json:DynamicAccess<Dynamic>) {

        this.world = world;

        if (json != null) {

            bgColor = Color.fromString(json.get('__bgColor'));
            bgPos = json.get('__bgPos') != null ? new LevelBackgroundPosition(json.get('__bgPos')) : null;
            bgRelPath = json.get('bgRelPath');

            var neighboursJson:Array<Dynamic> = json.get('__neighbours');
            neighbours = neighboursJson != null ? [for (i in 0...neighboursJson.length) {
                new LevelNeighbour(neighboursJson[i]);
            }] : [];

            externalRelPath = json.get('externalRelPath');

            var fieldInstancesJson:Array<Dynamic> = json.get('fieldInstances');
            fieldInstances = fieldInstancesJson != null ? [for (i in 0...fieldInstancesJson.length) {
                new LevelField(levelsData, world, fieldInstancesJson[i]);
            }] : [];

            iid = json.get('iid');
            identifier = json.get('identifier');

            pxWid = Std.int(json.get('pxWid'));
            pxHei = Std.int(json.get('pxHei'));
            uid = Std.int(json.get('uid'));
            worldDepth = Std.int(json.get('worldDepth'));
            worldX = Std.int(json.get('worldX'));
            worldY = Std.int(json.get('worldY'));
            seed = json.get('seed') != null ? Std.int(json.get('seed')) : -1;

            var layerInstancesJson:Array<Dynamic> = json.get('layerInstances');
            layerInstances = layerInstancesJson != null ? [for (i in 0...layerInstancesJson.length) {
                new LevelLayer(this, levelsData, world, layerInstancesJson[i]);
            }] : null;

        }

    }

    public function ensureLoaded(done:()->Void):Void {

        if (externalRelPath != null && layerInstances == null) {
            if (world != null && world.levelsData != null && world.levelsData.loadExternalLevelData != null) {
                world.levelsData.loadExternalLevelData(externalRelPath, json -> {

                    if (json != null) {

                        var layerInstancesJson:Array<Dynamic> = json.get('layerInstances');
                        layerInstances = layerInstancesJson != null ? [for (i in 0...layerInstancesJson.length) {
                            new LevelLayer(this, world.levelsData, world, layerInstancesJson[i]);
                        }] : null;

                        if (world.levelsData.loadLevelCeramicTilemap != null) {
                            world.levelsData.loadLevelCeramicTilemap(this);
                        }
                    }
                    else{
                        log.error('Failed to read external level JSON data');
                    }

                    done();

                });
            }
            else {
                log.error('Cannot load external level data because there is no way to load it.');
                done();
            }
        }
        else if (ceramicTilemap == null) {
            if (world.levelsData.loadLevelCeramicTilemap != null) {
                world.levelsData.loadLevelCeramicTilemap(this);
            }
            done();
        }
        else {
            done();
        }

    }

    public function unload():Void {

        if (externalRelPath != null && layerInstances != null) {

            layerInstances = null;

            if (ceramicTilemap != null) {
                var _ceramicTilemap = ceramicTilemap;
                ceramicTilemap = null;
                _ceramicTilemap.destroy();
            }

            if (world != null && world.levelsData != null) {
                world.levelsData._cleanUnusedEntityInstances();
            }
        }
        else {
            if (ceramicTilemap != null) {
                var _ceramicTilemap = ceramicTilemap;
                ceramicTilemap = null;
                _ceramicTilemap.destroy();
            }
        }

    }

    /**
     * Re-derive the random seed of every layer instance from this level's root `seed`,
     * the same way the LDtk editor does. Does nothing if the level has no root seed.
     * Auto-layers are not recomputed automatically: use `LevelLayer.regenerateAutoLayerTiles()`.
     */
    public function applySeedToLayers():Void {

        if (seed == -1 || layerInstances == null)
            return;
        for (i in 0...layerInstances.length) {
            var li = layerInstances[i];
            if (li.def != null)
                li.seed = ldtk.rules.RuleRandom.deriveLayerSeed(seed, li.def.uid);
        }

    }

    /**
     * Pick a new random root seed (or use the given one) and re-derive the seed of every layer instance.
     * Auto-layers are not recomputed automatically: use `LevelLayer.regenerateAutoLayerTiles()`.
     * Returns the new root seed.
     */
    public function regenerateSeed(?forcedSeed:Int):Int {

        seed = forcedSeed != null ? forcedSeed : Std.random(9999999);
        applySeedToLayers();
        return seed;

    }

    public function layerInstance(identifier:String):LevelLayer {

        if (this.layerInstances != null) {
            for (i in 0...this.layerInstances.length) {
                var layerInstance = this.layerInstances[i];
                if (layerInstance.def.identifier == identifier) {
                    return layerInstance;
                }
            }
        }

        return null;

    }

    public function fieldInstance(identifier:String):LevelField {

        if (this.fieldInstances != null) {
            for (i in 0...this.fieldInstances.length) {
                var fieldInstance = this.fieldInstances[i];
                if (fieldInstance.def.identifier == identifier) {
                    return fieldInstance;
                }
            }
        }

        return null;

    }

    /**
     * Walk through every entity instance in the level.
     * Optionally filter by `identifier`. The `callback` will be
     * called for each matching entity instance.
     */
    public extern inline overload function mapEntities(identifier:String, callback:(entity:LevelEntity)->Void) {
        _mapEntities(identifier, callback);
    }

    /**
     * Walk through every entity instance in the level.
     * Optionally filter by `identifier`. The `callback` will be
     * called for each matching entity instance.
     */
    public extern inline overload function mapEntities(callback:(entity:LevelEntity)->Void) {
        _mapEntities(null, callback);
    }

    private function _mapEntities(identifier:String, callback:(entity:LevelEntity)->Void) {

        for (layer in this.layerInstances) {
            if (layer.entityInstances != null) {
                for (entity in layer.entityInstances) {
                    if (identifier == null || entity.def.identifier == identifier) {
                        callback(entity);
                    }
                }
            }
        }

    }

    /**
     * Create visuals for every entity instance in the level.
     * Optionally filter by `identifier`. If provided, the `createVisual` callback
     * will be called for every entity, and this callback can either return a `Visual`
     * instance or `null`.
     *
     * If a visual is created, it will be added at the correct depth
     * in the `tilemap` object, inside the correct `layer`.
     *
     * If `createVisual` is not provided, this method will create instances of `LevelEntityVisual`,
     * which are built-in visuals that will display entities that are renderable.
     */
    public function createVisualsForEntities(tilemap:Tilemap, ?identifier:String, ?createVisual:(entity:LevelEntity)->Visual) {

        for (layer in this.layerInstances) {
            var depth:Float = 0;
            if (layer.ceramicLayer != null) {
                var ceramicLayer = tilemap.layer(layer.ceramicLayer.name);
                if (ceramicLayer != null) {
                    if (layer.autoLayerTiles != null) {
                        depth = Math.max(depth, layer.autoLayerTiles.length / 7);
                    }
                    if (layer.gridTiles != null) {
                        depth = Math.max(depth, layer.gridTiles.length / 7);
                    }
                    if (layer.entityInstances != null) {
                        for (entity in layer.entityInstances) {
                            if (identifier == null || entity.def.identifier == identifier) {
                                var visual:Visual = null;
                                if (createVisual == null) {
                                    if (entity.def.isRenderable(Tile)) {
                                        visual = new LevelEntityVisual(entity);
                                    }
                                }
                                else {
                                    visual = createVisual(entity);
                                }
                                if (visual != null) {
                                    visual.depth = depth++;
                                    ceramicLayer.add(visual);
                                }
                            }
                        }
                    }
                }
                else {
                    log.warning('Cannot create visuals for layer ${layer.ceramicLayer.name} because there is no matching layer visual');
                }
            }
            else {
                log.warning('Cannot create visuals because there is no ceramic layer for LDtk layer ${layer.def.identifier}');
            }
        }

    }

/// Objects created from the entities

    /**
     * The entities of this level, in the order of their layers.
     */
    public function entities():Array<LevelEntity> {

        var result:Array<LevelEntity> = [];
        if (layerInstances != null) {
            for (layer in layerInstances) {
                if (layer.entityInstances != null) {
                    for (entity in layer.entityInstances) result.push(entity);
                }
            }
        }
        return result;

    }

    /**
     * Creates the objects of the entities of this level: one for each entity
     * whose definition is named after a type of the schema. An entity that
     * has an object already keeps it. The objects of the entities they refer
     * to are created with them, wherever those are.
     *
     * ```haxe
     * level.spawnEntities(tilemap);
     * level.spawnEntities(entity -> entity.def.identifier != 'Door');
     * ```
     *
     * @param filter Tells, entity by entity, whether it is part of the batch
     * @param parent Where the visuals go: the layers of a tilemap, or any other visual.
     *               Without it they are left without a parent.
     * @return The objects of the entities of the batch
     */
    public extern inline overload function spawnEntities(?filter:(entity:LevelEntity)->Bool, ?parent:Visual):Array<Dynamic> {
        return _spawnEntities(filter, parent);
    }

    public extern inline overload function spawnEntities(parent:Visual):Array<Dynamic> {
        return _spawnEntities(null, parent);
    }

    function _spawnEntities(filter:(entity:LevelEntity)->Bool, parent:Visual):Array<Dynamic> {

        var batch:Array<LevelEntity> = [];
        for (entity in entities()) {
            if (!LevelsSpawner.canSpawn(entity)) continue;
            if (filter == null || filter(entity)) batch.push(entity);
        }
        return LevelsSpawner.spawn(world != null ? world.levelsData : null, batch, parent);

    }

    /**
     * Creates the objects of the entities that are not visuals: the models
     * of a game, most often.
     */
    public function spawnEntitiesExceptVisuals():Array<Dynamic> {

        #if plugin_schema
        return _spawnEntities(entity -> !LevelsSpawner.isVisualType(entity), null);
        #else
        return [];
        #end

    }

    /**
     * Creates the objects of the entities that are visuals.
     * @param parent Where they go: the layers of a tilemap, or any other visual
     */
    public function spawnVisuals(?parent:Visual):Array<Dynamic> {

        #if plugin_schema
        return _spawnEntities(entity -> LevelsSpawner.isVisualType(entity), parent);
        #else
        return [];
        #end

    }

    /**
     * Destroys the objects created from the entities of this level.
     */
    public function destroySpawned():Void {

        LevelsSpawner.destroySpawned(world != null ? world.levelsData : null, entities());

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'Level' + LevelsHelpers.objectToString({
                bgColor: ''+bgColor,
                bgPos: ''+bgPos,
                bgRelPath: ''+bgRelPath,
                neighbours: ''+neighbours,
                externalRelPath: ''+externalRelPath,
                fieldInstances: ''+fieldInstances,
                iid: ''+iid,
                identifier: ''+identifier,
                layerInstances: ''+layerInstances,
                pxWid: ''+pxWid,
                pxHei: ''+pxHei,
                uid: ''+uid,
                worldDepth: ''+worldDepth,
                worldX: ''+worldX,
                worldY: ''+worldY,
                seed: ''+seed
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}
