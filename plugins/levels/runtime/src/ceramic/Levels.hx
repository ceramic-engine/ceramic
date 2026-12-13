package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;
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
     * What builds the Ceramic tilemap of a level when it is asked for
     * (`Level.ensureLoaded()`), after the level was unloaded.
     */
    @:allow(ceramic.Level)
    private var loadLevelCeramicTilemap:(level:Level)->Void;

    /**
     * Builds the data of a `.levels` document, straight from it. The
     * levels kept in a file of their own must have been put back in the
     * document first (`LevelsFormat.join()`).
     * @param doc The document, as `LevelsJson.parse()` gives it
     * @param loadLevelCeramicTilemap Optional callback that builds the Ceramic tilemap of a level
     */
    public function new(?doc:LevelsJsonObject, ?loadLevelCeramicTilemap:(level:Level)->Void) {

        super();

        this.loadLevelCeramicTilemap = loadLevelCeramicTilemap;

        if (doc != null) {
            final reading = new LevelsReading(doc, this);

            version = LevelsReading.LDTK_VERSION;
            iid = doc.get('id');
            bgColor = Color.fromString(LevelsReading.APP_BG_COLOR);
            // Levels kept in a file of their own are put back in the document before it is given here
            externalLevels = false;

            toc = [];
            for (name in reading.typeNames) {
                final editor = reading.object(reading.typeNodes.get(name).get('editor'));
                if (editor.get('toc') == true) toc.push(new LevelTocEntry(this, name, reading));
            }

            defs = new LevelDefinitions(this, reading);

            worlds = [for (world in LevelsFormat.items(doc.get('worlds'))) new LevelWorld(this, world, reading)];
            entitiesByIid = @:privateAccess reading.entities;
        }

    }

/// Entities by id

    var entitiesByIid:Map<String,LevelEntity> = null;

    /**
     * The entity of the given id (`iid`), in any level of the file. Null
     * when no entity has that id.
     */
    public function entity(iid:String):LevelEntity {

        return entitiesByIid != null && iid != null ? entitiesByIid.get(iid) : null;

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
     *
     * Such an object keeps its fields marked `@serialize`, which the save
     * holds, and gets the others from its entity (see `Spawn`).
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
