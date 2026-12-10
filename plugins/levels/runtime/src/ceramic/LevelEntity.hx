package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

/**
 * An instance of an entity placed in a level.
 *
 * Contains the entity's position, size, field values, and tile information.
 * This is the actual game object data as opposed to the entity definition.
 */
class LevelEntity {

    /**
     * The related entity definition
     */
    public var def:LevelEntityDef = null;

    /**
     * The `Levels` object this entity instance belongs to
     */
    public var levelsData:Levels = null;

    /**
     * The layer instance this entity instance belongs to
     */
    var _layerInstance:LevelLayer = null;
    public var layerInstance(get, set):LevelLayer;
    function get_layerInstance():LevelLayer {
        if (_layerInstance == null && levelsData != null && layerIid != null) {
            _layerInstance = levelsData.findLayerInstance(layerIid);
        }
        return _layerInstance;
    }
    function set_layerInstance(layerInstance:LevelLayer):LevelLayer {
        _layerInstance = layerInstance;
        if (_layerInstance != null && _layerInstance.iid != null) {
            layerIid = _layerInstance.iid;
        }
        return _layerInstance;
    }

    /**
     * The layer instance id of this entity instance.
     * When the whole world is not loaded entirely, it's
     * possible that this is defined but `layerInstance` isn't.
     */
    public var layerIid:String = null;

    /**
     * Grid-based X coordinate
     */
    public var gridX:Int;

    /**
     * Grid-based Y coordinate
     */
    public var gridY:Int;

    /**
     * Pixel X coordinate
     */
    public var pxX:Int;

    /**
     * Pixel Y coordinate
     */
    public var pxY:Int;

    /**
     * An array of all custom fields and their values.
     */
    public var fieldInstances:Array<LevelField>;

    /**
     * Entity width in pixels. For non-resizable entities, it will be the same as Entity definition.
     */
    public var width:Int;

    /**
     * Entity height in pixels. For non-resizable entities, it will be the same as Entity definition.
     */
    public var height:Int;

    /**
     * Unique instance identifier
     */
    public var iid:String;

    public function new(?levelsData:Levels, ?levelWorld:LevelWorld, ?json:DynamicAccess<Dynamic>, ?register:(entity:LevelEntity, json:DynamicAccess<Dynamic>)->Void) {

        this.levelsData = levelsData;

        if (register != null) {
            register(this, json);
        }

        if (json != null) {

            width = Std.int(json.get('width'));
            height = Std.int(json.get('height'));
            iid = json.get('iid');

            var uid:Int = Std.int(json.get('defUid'));

            if (levelsData != null) {
                def = levelsData.findEntityDef(uid);
            }

            if (def == null)
                log.warning('Missing definition for entity instance with identifier: ${json.get('__identifier')} / levelsData null? ${levelsData == null}');

            var grid = LevelsHelpers.toIntArray(json.get('__grid'));
            gridX = Std.int(grid[0]);
            gridY = Std.int(grid[1]);

            var px = LevelsHelpers.toIntArray(json.get('px'));
            pxX = Std.int(px[0]);
            pxY = Std.int(px[1]);

            var fieldInstancesJson:Array<Dynamic> = json.get('fieldInstances');
            fieldInstances = fieldInstancesJson != null ? [for (i in 0...fieldInstancesJson.length) {
                var fieldInstanceJson:haxe.DynamicAccess<Dynamic> = fieldInstancesJson[i];
                var identifier = fieldInstanceJson.get('__identifier');
                new LevelField(levelsData, levelWorld, fieldInstanceJson, def.fieldDef(identifier));
            }] : [];
        }

    }

/// Object created from this entity

    /**
     * The object created from this entity, or `null` when there is none (yet).
     */
    public var spawned(get, never):Dynamic;
    function get_spawned():Dynamic {
        return levelsData != null ? levelsData.spawnedOf(iid) : null;
    }

    /**
     * The object of this entity, created now if it has none: with it, the
     * objects of the entities it refers to. `null` when the entity is of no
     * type of the schema.
     * @param parent Where to put the object if it is a visual
     */
    public function spawn(?parent:Visual):Dynamic {

        if (levelsData == null) return null;
        LevelsSpawner.spawn(levelsData, [this], parent);
        return levelsData.spawnedOf(iid);

    }

    public function fieldInstance(identifier:String):Null<LevelField> {

        if (this.fieldInstances != null) {
            for (i in 0...this.fieldInstances.length) {
                var inst = this.fieldInstances[i];
                if (inst.def.identifier == identifier) {
                    return inst;
                }
            }
        }

        return null;

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelEntity' + LevelsHelpers.objectToString({
                identifier: def != null && def.identifier != null ? def.identifier : '',
                def: ''+def,
                gridX: ''+gridX,
                gridY: ''+gridY,
                pxX: ''+pxX,
                pxY: ''+pxY,
                fieldInstances: ''+fieldInstances,
                width: ''+width,
                height: ''+height,
                iid: ''+iid,
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}

// class LevelEntityReference {

//     /**
//      * IID of the refered LevelEntity
//      */
//     public var entityIid:String;

//     /**
//      * IID of the LayerInstance containing the refered LevelEntity
//      */
//     public var layerIid:String;

//     /**
//      * IID of the Level containing the refered LevelEntity
//      */
//     public var levelIid:String;

//     /**
//      * IID of the World containing the refered EntityInstance
//      */
//     public var worldIid:String;

//     public function new(?levelsData:Levels, ?json:DynamicAccess<Dynamic>) {

//         if (json != null) {
//             entityIid = json.get('entityIid');
//             layerIid = json.get('layerIid');
//             levelIid = json.get('levelIid');
//             worldIid = json.get('worldIid');
//         }

//     }

//     public function toString() {

//         return 'LevelEntityReference' + LevelsHelpers.objectToString({
//             entityIid: ''+entityIid,
//             layerIid: ''+layerIid,
//             levelIid: ''+levelIid,
//             worldIid: ''+worldIid
//         });

//     }

// }
