package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

/**
 * Root class representing an LDtk project data structure.
 *
 * This is the main entry point for working with LDtk level data in Ceramic.
 * It contains all the project definitions, worlds, and levels from an LDtk file.
 *
 * The data structure is optimized for performance on static targets and provides
 * easy access to all LDtk entities, layers, and tilesets.
 *
 * @see https://ldtk.io/ for more information about LDtk
 */
class Levels extends Entity {

    /**
     * Emitted when the per-tile pixel data of a tileset (empty / opaque tiles) changed after
     * its texture was hot reloaded, so that already converted levels can be rebuilt.
     */
    @event function tilesetsPixelDataChange();

    /**
     * Called by the LDtk parser once it refreshed the pixel data of a tileset after a
     * texture hot reload, when that data actually changed.
     */
    public function notifyTilesetsPixelDataChange():Void {

        emitTilesetsPixelDataChange();

    }

    /**
     * File format version
     */
    public var version:String;

    /**
     * Unique project identifier
     */
    public var iid:String;

    /**
     * Project background color
     */
    public var bgColor:Color;

    /**
     * A structure containing all the definitions of this project
     */
    public var defs:LevelDefinitions;

    /**
     * If `true`, one file will be saved for the project (incl. all its definitions) and one file in a sub-folder for each level.
     */
    public var externalLevels:Bool;

    /**
     * All instances of entities that have their exportToToc flag enabled are listed by def identifier here.
     */
    public var toc:Array<LevelTocEntry>;

    /**
     * All worlds of this LDtk project
     */
    public var worlds:Array<LevelWorld>;

    /**
     * The related asset (if any)
     */
    public var asset:LevelsAsset;

    /**
     * Used to load external level data
     */
    @:allow(ceramic.Level)
    private var loadExternalLevelData:(relPath:String, callback:(levelData:DynamicAccess<Dynamic>)->Void)->Void;

    /**
     * When loading external levels, we also need
     * a funtion to load the Ceramic tilemap from it.
     * This is it.
     */
    @:allow(ceramic.Level)
    private var loadLevelCeramicTilemap:(level:Level)->Void;

    /**
     * Internal reference to the json currently being parsed
     */
    private static var _rootJson:DynamicAccess<Dynamic> = null;

    private static var _entityInstances:Array<LevelEntity> = null;

    /**
     * Creates a new Levels instance from JSON data.
     * @param json The parsed LDtk project JSON data
     * @param loadExternalLevelData Optional callback to load external level data when using multi-file projects
     * @param loadLevelCeramicTilemap Optional callback to load Ceramic tilemap for a level
     */
    public function new(?json:DynamicAccess<Dynamic>, ?loadExternalLevelData:(relPath:String, callback:(levelData:DynamicAccess<Dynamic>)->Void)->Void, ?loadLevelCeramicTilemap:(level:Level)->Void) {

        super();

        this.loadExternalLevelData = loadExternalLevelData;
        this.loadLevelCeramicTilemap = loadLevelCeramicTilemap;

        if (json != null) {

            _rootJson = json;
            _entityInstances = [];

            var tocJson:Array<Dynamic> = json.get('toc');
            toc = tocJson != null ? [for (i in 0...tocJson.length) {
                new LevelTocEntry(this, tocJson[i]);
            }] : [];

            version = json.get('jsonVersion');
            iid = json.get('iid');
            bgColor = Color.fromString(json.get('bgColor'));
            defs = new LevelDefinitions(this, json.get('defs'));
            externalLevels = json.get('externalLevels');

            worlds = [];
            var levelsJson:Array<Dynamic> = json.get('levels');
            if (levelsJson != null && levelsJson.length > 0) {
                var mainWorld:DynamicAccess<Dynamic> = {};
                mainWorld.set('iid', json.get('dummyWorldIid'));
                mainWorld.set('identifier', 'World');
                mainWorld.set('levels', levelsJson);
                mainWorld.set('worldGridWidth', json.get('worldGridWidth'));
                mainWorld.set('worldGridHeight', json.get('worldGridHeight'));
                mainWorld.set('worldLayout', json.get('worldLayout'));
                worlds.push(new LevelWorld(this, mainWorld));
            }
            var worldsJson:Array<Dynamic> = json.get('worlds');
            if (worldsJson != null && worldsJson.length > 0) {
                for (i in 0...worldsJson.length) {
                    worlds.push(new LevelWorld(this, worldsJson[i]));
                }
            }

            for (entityInstance in _entityInstances) {
                if (entityInstance.layerInstance == null) {
                    log.warning('Failed to resolve layer instance for entity ${entityInstance.iid}');
                }
            }

            _rootJson = null;
            _entityInstances = null;
        }

    }

/// Objects created from entities

    /**
     * The object created from each entity, by the `iid` of the entity.
     */
    @:allow(ceramic.LevelsSpawner)
    var spawnedByIid:Map<String,Dynamic> = new Map();

    /**
     * Set to create some objects yourself: called for each entity that is
     * about to get an object. Return the new object, or `null` to let it be
     * created from the class of its type. The object then gets its fields
     * and its references like any other.
     *
     * ```haxe
     * levels.spawnCreate = entity -> entity.def.identifier == 'Boss' ? new Boss(difficulty) : null;
     * ```
     */
    public var spawnCreate:(entity:LevelEntity)->Dynamic = null;

    /**
     * Set to give an entity an object that exists already, such as one
     * that came back from a save: called before `spawnCreate`. Return the
     * object, or `null` when there is none for that entity.
     */
    public var spawnRestore:(entity:LevelEntity)->Dynamic = null;

    #if tracker
    /**
     * Gives the entities the objects of a save that came back: sets
     * `spawnRestore` to give each entity the object reached from `root`
     * (through its fields marked `@serialize`) that was created from it.
     *
     * An object created from an entity gets the id of the entity as its
     * `_serializeId`: saved and loaded again, it is found by that id. An
     * entity whose object is not in the save gets a new one.
     *
     * ```haxe
     * var save = new GameSave();
     * save.loadFromKey('save');
     * levels.spawnRestoreFrom(save);
     * level.spawnEntities();
     * ```
     */
    public function spawnRestoreFrom(root:tracker.Serializable):Void {

        var saved = LevelsSpawner.serializedObjects(root);
        spawnRestore = entity -> saved.get(entity.iid);

    }
    #end

    /**
     * The object created from the entity with the given `iid`, or `null`.
     */
    public function spawnedOf(iid:String):Dynamic {

        return spawnedByIid.get(iid);

    }

    /**
     * Destroys every object created from the entities of this data.
     */
    public function destroySpawned():Void {

        var objects = [for (object in spawnedByIid) object];
        spawnedByIid = new Map();
        for (object in objects) {
            if (Std.isOfType(object, Entity)) {
                var asEntity:Entity = object;
                if (!asEntity.destroyed) asEntity.destroy();
            }
        }

    }

    override public function destroy():Void {

        // What was created from the entities goes with the data
        destroySpawned();

        // Destroy linked ceramic tilesets
        if (defs != null && defs.tilesets != null) {
            var tilesetDefs = defs.tilesets;
            for (i in 0...tilesetDefs.length) {
                var tileset = tilesetDefs[i];
                if (tileset.ceramicTileset != null) {
                    var ceramicTileset = tileset.ceramicTileset;
                    tileset.ceramicTileset = null;
                    ceramicTileset.destroy();
                }
            }
        }

        // Destroy linked ceramic tilemaps
        if (worlds != null) {
            for (i in 0...worlds.length) {
                var world = worlds[i];
                if (world.levels != null) {
                    var levels = world.levels;
                    for (j in 0...levels.length) {
                        var level = levels[j];
                        if (level.ceramicTilemap != null) {
                            var ceramicTilemap = level.ceramicTilemap;
                            level.ceramicTilemap = null;
                            ceramicTilemap.destroy();
                        }
                    }
                }
            }
        }

        if (asset != null) asset.destroy();

        super.destroy();

    }

    /**
     * Gets a world by its identifier.
     * @param identifier The world identifier to search for
     * @return The matching LevelWorld, or null if not found
     */
    public function world(identifier:String):LevelWorld {

        if (this.worlds != null) {
            for (i in 0...this.worlds.length) {
                var world = this.worlds[i];
                if (world.identifier == identifier) {
                    return world;
                }
            }
        }

        return null;

    }

    /**
     * Gets a world by its unique instance identifier (IID).
     * @param iid The world IID to search for
     * @return The matching LevelWorld, or null if not found
     */
    public function worldByIid(iid:String):LevelWorld {

        if (this.worlds != null) {
            for (i in 0...this.worlds.length) {
                var world = this.worlds[i];
                trace('world=$world');
                if (world.iid == iid) {
                    return world;
                }
            }
        }

        return null;

    }

    public function tocEntry(identifier:String):LevelTocEntry {

        if (toc != null) {
            for (i in 0...toc.length) {
                final entry = toc[i];
                if (entry.identifier == identifier) {
                    return entry;
                }
            }
        }

        return null;

    }

    public extern inline overload function findLayerDef(identifier:String):LevelLayerDef {
        return _findLayerDefWithIdentifier(identifier);
    }

    private function _findLayerDefWithIdentifier(identifier:String):LevelLayerDef {

        var layers = defs.layers;
        for (i in 0...layers.length) {
            var layer = layers[i];
            if (layer.identifier == identifier) {
                return layer;
            }
        }

        return null;

    }

    public extern inline overload function findLayerDef(uid:Int):LevelLayerDef {
        return _findLayerDefWithUid(uid);
    }

    private function _findLayerDefWithUid(uid:Int):LevelLayerDef {

        var layers = defs.layers;
        for (i in 0...layers.length) {
            var layer = layers[i];
            if (layer.uid == uid) {
                return layer;
            }
        }

        return null;

    }

    public extern inline overload function findTilesetDef(identifier:String):LevelTileset {
        return _findTilesetDefWithIdentifier(identifier);
    }

    private function _findTilesetDefWithIdentifier(identifier:String):LevelTileset {

        var tilesets = defs.tilesets;
        for (i in 0...tilesets.length) {
            var tileset = tilesets[i];
            if (tileset.identifier == identifier) {
                return tileset;
            }
        }

        return null;

    }

    public extern inline overload function findTilesetDef(uid:Int):LevelTileset {
        return _findTilesetDefWithUid(uid);
    }

    private function _findTilesetDefWithUid(uid:Int):LevelTileset {

        var tilesets = defs.tilesets;
        for (i in 0...tilesets.length) {
            var tileset = tilesets[i];
            if (tileset.uid == uid) {
                return tileset;
            }
        }

        return null;

    }

    public extern inline overload function findEntityDef(identifier:String):LevelEntityDef {
        return _findEntityDefWithIdentifier(identifier);
    }

    private function _findEntityDefWithIdentifier(identifier:String):LevelEntityDef {

        var entitys = defs.entities;
        for (i in 0...entitys.length) {
            var entity = entitys[i];
            if (entity.identifier == identifier) {
                return entity;
            }
        }

        return null;

    }

    public extern inline overload function findEntityDef(uid:Int):LevelEntityDef {
        return _findEntityDefWithUid(uid);
    }

    private function _findEntityDefWithUid(uid:Int):LevelEntityDef {

        var entitys = defs.entities;
        for (i in 0...entitys.length) {
            var entity = entitys[i];
            if (entity.uid == uid) {
                return entity;
            }
        }

        return null;

    }

    @:allow(ceramic.LevelField)
    @:allow(ceramic.LevelLayer)
    private function _resolveEntityInstance(json:DynamicAccess<Dynamic>, ?levelWorld:LevelWorld, ?levelLayer:LevelLayer):LevelEntity {

        var iid:String = null;

        if (_entityInstances != null) {
            if (json.get('iid') != null) {
                iid = json.get('iid');
                for (i in 0..._entityInstances.length) {
                    if (_entityInstances[i].iid == iid) {
                        return _entityInstances[i];
                    }
                }

                var entityInstance = new LevelEntity(this, levelWorld, json, _registerEntity);
                if (levelLayer != null)
                    entityInstance.layerInstance = levelLayer;
                return entityInstance;
            }
            else if (_rootJson != null && json.get('entityIid') != null) {
                iid = json.get('entityIid');
                for (i in 0..._entityInstances.length) {
                    if (_entityInstances[i].iid == iid) {
                        if (levelLayer != null) {
                            _entityInstances[i].layerInstance = levelLayer;
                        }
                        return _entityInstances[i];
                    }
                }

                var levelsJson:Array<Dynamic> = _rootJson.get('levels');
                if (levelWorld != null && (levelsJson == null || levelsJson.length == 0)) {
                    var worldsJson:Array<Dynamic> = _rootJson.get('worlds');
                    if (worldsJson != null) {
                        for (i in 0...worldsJson.length) {
                            var worldJson:DynamicAccess<Dynamic> = worldsJson[i];
                            if (worldJson.get('iid') == levelWorld.iid) {
                                levelsJson = worldJson.get('levels');
                                break;
                            }
                        }
                    }
                }
                for (i in 0...levelsJson.length) {
                    var levelJson:DynamicAccess<Dynamic> = levelsJson[i];
                    var layerInstancesJson:Array<Dynamic> = levelJson.get('layerInstances');
                    for (j in 0...layerInstancesJson.length) {
                        var layerInstanceJson:DynamicAccess<Dynamic> = layerInstancesJson[j];
                        var entityInstancesJson:Array<Dynamic> = layerInstanceJson.get('entityInstances');
                        for (k in 0...entityInstancesJson.length) {
                            var entityInstanceJson:DynamicAccess<Dynamic> = entityInstancesJson[k];
                            if (entityInstanceJson.get('iid') == iid) {
                                var entityInstance = new LevelEntity(this, levelWorld, entityInstanceJson, _registerEntity);
                                if (levelLayer != null)
                                    entityInstance.layerInstance = levelLayer;
                                else if (json.exists('layerIid'))
                                    entityInstance.layerIid = json.get('layerIid');
                                return entityInstance;
                            }
                        }
                    }
                }
            }
        }

        return null;

    }

    @:allow(ceramic.Level)
    private function _cleanUnusedEntityInstances():Void {

        // TODO: not sure this code is needed at all anymore

        if (_entityInstances != null && _entityInstances.length > 0) {

            var used:Array<LevelEntity> = null;
            if (worlds != null) {
                for (w in 0...worlds.length) {
                    var world = worlds[w];
                    if (world.levels != null) {
                        var levels = world.levels;
                        for (l in 0...levels.length) {
                            var level = levels[l];
                            if (level.fieldInstances != null) {
                                used = _markEntityInstancesUsedInFieldInstances(used, level.fieldInstances);
                            }
                            if (level.layerInstances != null) {
                                used = _markEntityInstancesUsedInLayerInstances(used, level.layerInstances);
                            }
                        }
                    }
                }
            }

            var toRemove:Array<Int> = null;
            if (used != null) {
                for (e in 0..._entityInstances.length) {
                    var entityInstance = _entityInstances[e];
                    if (!used.contains(entityInstance)) {
                        if (toRemove == null)
                            toRemove = [];
                        toRemove.push(e);
                    }
                }
                if (toRemove != null) {
                    var i = toRemove.length - 1;
                    while (i >= 0) {
                        _entityInstances.splice(toRemove[i], 1);
                        i--;
                    }
                }
            }
        }

    }

    private function _markEntityInstancesUsedInFieldInstances(used:Array<LevelEntity>, fieldInstances:Array<LevelField>):Array<LevelEntity> {

        if (fieldInstances != null) {
            for (f in 0...fieldInstances.length) {
                var fieldInstance = fieldInstances[f];
                if (fieldInstance.def.type == 'EntityRef') {
                    used = _markEntityInstanceUsed(used, fieldInstance.value);
                }
                else if (fieldInstance.def.type == 'Array<EntityRef>') {
                    var array:Array<LevelEntity> = fieldInstance.value;
                    for (e in 0...array.length) {
                        used = _markEntityInstanceUsed(used, array[e]);
                    }
                }
            }
        }

        return used;

    }

    private function _markEntityInstancesUsedInLayerInstances(used:Array<LevelEntity>, layerInstances:Array<LevelLayer>):Array<LevelEntity> {

        if (layerInstances != null) {
            for (l in 0...layerInstances.length) {
                var layerInstance = layerInstances[l];
                if (layerInstance.entityInstances != null) {
                    var entityInstances = layerInstance.entityInstances;
                    for (e in 0...entityInstances.length) {
                        used = _markEntityInstanceUsed(used, entityInstances[e]);
                    }
                }
            }
        }

        return used;

    }

    private function _markEntityInstanceUsed(used:Array<LevelEntity>, entityInstance:LevelEntity):Array<LevelEntity> {

        if (entityInstance == null)
            return used;

        if (used == null)
            used = [];

        if (!used.contains(entityInstance)) {
            used.push(entityInstance);

            if (entityInstance.fieldInstances != null) {
                used = _markEntityInstancesUsedInFieldInstances(used, entityInstance.fieldInstances);
            }
        }

        return used;

    }

    private function _registerEntity(entityInstance:LevelEntity, json:DynamicAccess<Dynamic>) {

        _entityInstances.push(entityInstance);

    }

    /**
     * Find a layer instance by its iid across all worlds and levels
     * @param iid The unique instance identifier of the layer
     * @return The layer instance if found, null otherwise
     */
    public function findLayerInstance(iid:String):LevelLayer {
        if (iid == null) {
            return null;
        }

        // Check all worlds
        if (worlds != null) {
            for (i in 0...worlds.length) {
                final world = worlds[i];
                if (world.levels != null) {
                    for (j in 0...world.levels.length) {
                        final level = world.levels[j];
                        if (level.layerInstances != null) {
                            for (k in 0...level.layerInstances.length) {
                                final layerInstance = level.layerInstances[k];
                                if (layerInstance.iid == iid) {
                                    return layerInstance;
                                }
                            }
                        }
                    }
                }
            }
        }

        return null;
    }

    override function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'Levels' + LevelsHelpers.objectToString({
                version: ''+version,
                iid: ''+iid,
                bgColor: ''+bgColor,
                defs: ''+defs,
                externalLevels: ''+externalLevels,
                worlds: ''+worlds
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        return LevelsHelpers.HIDDEN_VALUE;

    }

}
