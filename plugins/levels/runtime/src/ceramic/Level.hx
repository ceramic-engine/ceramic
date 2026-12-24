package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;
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
     * The name given to the level, unique in its file
     */
    public var name:String;

    /**
     * The name of the level, unique in the whole project
     */
    public var id:String;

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
     * Unique Int name
     */
    @:allow(ceramic)
    var uid:Int;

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

    public function new(?levelsData:Levels, ?world:LevelWorld, ?node:LevelsJsonObject, ?siblings:Array<LevelsJsonObject>, ?reading:LevelsReading) {

        this.world = world;

        if (node != null && reading != null) {
            // A level is somewhere in its world when the world lets its levels be placed freely or on a grid
            final free = world != null && (world.worldLayout == Free || world.worldLayout == GridVania);
            bgColor = Color.fromString(reading.intToColor(reading.colorToInt(node.get('bgColor') != null ? node.get('bgColor') : reading.levelBgColor)));
            // Needs the size of the image: left to what draws it
            bgPos = null;
            bgRelPath = node.get('bgImage');
            neighbours = free ? neighboursAmong(node, siblings, reading) : [];
            externalRelPath = null;
            fieldInstances = [for (info in reading.fieldInfos.get('')) new LevelField(levelsData, info, reading.object(node.get('fields')), reading.defaultGridSize, null, reading)];
            id = node.get('id');
            name = node.get('name');
            pxWid = Std.int(node.get('width'));
            pxHei = Std.int(node.get('height'));
            uid = reading.levelUids.get(node);
            worldDepth = reading.int(node, 'depth', 0);
            worldX = free ? reading.int(node, 'x', 0) : -1;
            worldY = free ? reading.int(node, 'y', 0) : -1;
            seed = reading.int(node, 'seed', -1);
            layerInstances = [for (layer in LevelsFormat.items(node.get('layers'))) new LevelLayer(this, levelsData, world, layer, node, reading)];
        }

    }

    /**
     * The levels of the same world that touch a level or are over it:
     * the ones over it first (at the same depth, just above or just
     * below), then the ones that touch it at the same depth, each with the
     * side it is on.
     */
    static function neighboursAmong(node:LevelsJsonObject, siblings:Array<LevelsJsonObject>, reading:LevelsReading):Array<LevelNeighbour> {

        final x = reading.int(node, 'x', 0);
        final y = reading.int(node, 'y', 0);
        final w = reading.int(node, 'width', 0);
        final h = reading.int(node, 'height', 0);
        final depth = reading.int(node, 'depth', 0);
        final overlapping:Array<LevelNeighbour> = [];
        final touching:Array<LevelNeighbour> = [];
        if (siblings == null) return overlapping;
        for (other in siblings) {
            if (other == node) continue;
            final ox = reading.int(other, 'x', 0);
            final oy = reading.int(other, 'y', 0);
            final ow = reading.int(other, 'width', 0);
            final oh = reading.int(other, 'height', 0);
            final otherDepth = reading.int(other, 'depth', 0);
            final overlaps = ox < x + w && ox + ow > x && oy < y + h && oy + oh > y;
            if (overlaps && Math.abs(depth - otherDepth) <= 1) {
                overlapping.push(new LevelNeighbour(otherDepth == depth ? 'o' : (otherDepth > depth ? '>' : '<'), other.get('id')));
            }
            final gapX = (x - (ox + ow) > 0 ? x - (ox + ow) : 0) + (ox - (x + w) > 0 ? ox - (x + w) : 0);
            final gapY = (y - (oy + oh) > 0 ? y - (oy + oh) : 0) + (oy - (y + h) > 0 ? oy - (y + h) : 0);
            if (gapX == 0 && gapY == 0 && otherDepth == depth && !overlaps) {
                final dir = ox == x + w && oy == y + h ? 'se'
                    : ox + ow == x && oy == y + h ? 'sw'
                    : ox == x + w && oy + oh == y ? 'ne'
                    : ox + ow == x && oy + oh == y ? 'nw'
                    : ox >= x + w ? 'e'
                    : ox + ow <= x ? 'w'
                    : oy + oh <= y ? 'n'
                    : 's';
                touching.push(new LevelNeighbour(dir, other.get('id')));
            }
        }
        return overlapping.concat(touching);

    }

    /**
     * Makes sure the Ceramic tilemap of the level is there, building it
     * again when the level was unloaded, then calls `done`.
     */
    public function ensureLoaded(done:()->Void):Void {

        if (ceramicTilemap == null && world.levelsData.loadLevelCeramicTilemap != null) {
            world.levelsData.loadLevelCeramicTilemap(this);
        }
        done();

    }

    /**
     * Destroys the Ceramic tilemap of the level. Its layers and its
     * entities stay: `ensureLoaded()` builds the tilemap again.
     */
    public function unload():Void {

        if (ceramicTilemap != null) {
            var _ceramicTilemap = ceramicTilemap;
            ceramicTilemap = null;
            _ceramicTilemap.destroy();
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

    public function layerInstance(name:String):LevelLayer {

        if (this.layerInstances != null) {
            for (i in 0...this.layerInstances.length) {
                var layerInstance = this.layerInstances[i];
                if (layerInstance.def.name == name) {
                    return layerInstance;
                }
            }
        }

        return null;

    }

    public function fieldInstance(name:String):LevelField {

        if (this.fieldInstances != null) {
            for (i in 0...this.fieldInstances.length) {
                var fieldInstance = this.fieldInstances[i];
                if (fieldInstance.def.name == name) {
                    return fieldInstance;
                }
            }
        }

        return null;

    }

    /**
     * The entity of this level that was given this name, or else the one
     * that has this id. Null when the level has neither.
     */
    public function entity(name:String):LevelEntity {

        if (name == null || layerInstances == null) return null;

        // By name first, then by id
        for (byId in 0...2) {
            for (i in 0...layerInstances.length) {
                var entities = layerInstances[i].entityInstances;
                if (entities == null) continue;
                for (j in 0...entities.length) {
                    var entity = entities[j];
                    if ((byId == 0 ? entity.name : entity.id) == name) return entity;
                }
            }
        }

        return null;

    }

    /**
     * The object created from an entity of this level, found by the
     * name the entity was given, or else by its id: the way
     * `fragment.get()` gives the object of an item. Null when the level
     * has no such entity, or when its object is not created (see
     * `spawnEntities()`).
     *
     * ```haxe
     * var door:Door = level.get('boss_door');
     * ```
     */
    public function get(name:String):Dynamic {

        var found = entity(name);
        return found != null ? found.spawned : null;

    }

    /**
     * Walk through every entity instance in the level.
     * Optionally filter by `name`. The `callback` will be
     * called for each matching entity instance.
     */
    public extern inline overload function mapEntities(name:String, callback:(entity:LevelEntity)->Void) {
        _mapEntities(name, callback);
    }

    /**
     * Walk through every entity instance in the level.
     * Optionally filter by `name`. The `callback` will be
     * called for each matching entity instance.
     */
    public extern inline overload function mapEntities(callback:(entity:LevelEntity)->Void) {
        _mapEntities(null, callback);
    }

    private function _mapEntities(name:String, callback:(entity:LevelEntity)->Void) {

        for (layer in this.layerInstances) {
            if (layer.entityInstances != null) {
                for (entity in layer.entityInstances) {
                    if (name == null || entity.def.name == name) {
                        callback(entity);
                    }
                }
            }
        }

    }

    /**
     * Create visuals for every entity instance in the level.
     * Optionally filter by `name`. If provided, the `createVisual` callback
     * will be called for every entity, and this callback can either return a `Visual`
     * instance or `null`.
     *
     * If a visual is created, it will be added at the correct depth
     * in the `tilemap` object, inside the correct `layer`.
     *
     * If `createVisual` is not provided, this method will create instances of `LevelEntityVisual`,
     * which are built-in visuals that will display entities that are renderable.
     */
    public function createVisualsForEntities(tilemap:Tilemap, ?name:String, ?createVisual:(entity:LevelEntity)->Visual) {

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
                            if (name == null || entity.def.name == name) {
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
                log.warning('Cannot create visuals because there is no ceramic layer for LDtk layer ${layer.def.name}');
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
     * level.spawnEntities(entity -> entity.def.name != 'Door');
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

    function _spawnEntities(filter:(entity:LevelEntity)->Bool, parent:Visual, offsetX:Float = 0, offsetY:Float = 0):Array<Dynamic> {

        var batch:Array<LevelEntity> = [];
        for (entity in entities()) {
            if (!LevelsSpawner.canSpawn(entity)) continue;
            if (filter == null || filter(entity)) batch.push(entity);
        }
        return LevelsSpawner.spawn(world != null ? world.levelsData : null, batch, parent, offsetX, offsetY);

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
     * @param offsetX Added to the position of each entity: where the level is in `parent`,
     *                when it does not start at zero (see `LevelViewport.levelX()`)
     * @param offsetY Same, from top to bottom
     */
    public function spawnVisuals(?parent:Visual, offsetX:Float = 0, offsetY:Float = 0):Array<Dynamic> {

        #if plugin_schema
        return _spawnEntities(entity -> LevelsSpawner.isVisualType(entity), parent, offsetX, offsetY);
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
                id: ''+id,
                name: ''+name,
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
