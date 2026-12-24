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
        if (_layerInstance == null && levelsData != null && layerId != null) {
            _layerInstance = levelsData.findLayerInstance(layerId);
        }
        return _layerInstance;
    }
    function set_layerInstance(layerInstance:LevelLayer):LevelLayer {
        _layerInstance = layerInstance;
        if (_layerInstance != null && _layerInstance.id != null) {
            layerId = _layerInstance.id;
        }
        return _layerInstance;
    }

    /**
     * The layer instance id of this entity instance.
     * When the whole world is not loaded entirely, it's
     * possible that this is defined but `layerInstance` isn't.
     */
    public var layerId:String = null;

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
     * The name of the entity, unique in the whole project: what a
     * field of another entity designates it by, and what `Schema.spawned()`
     * finds its object by.
     */
    public var id:String;

    /**
     * The name given to the entity, unique in its level, or null: the
     * one it is found by from code, with `level.get('boss_door')`.
     */
    public var name:String = null;

    /**
     * The components the entity attaches to the object created from it,
     * as its file writes them: by name, each with the `type` of the
     * component and the values of its fields (`props`), the way an item of
     * a fragment writes its own. Null when it has none.
     */
    public var components:haxe.DynamicAccess<Dynamic> = null;

    public function new(?levelsData:Levels, ?place:LevelsReading.LevelsEntityPlace, ?reading:LevelsReading) {

        this.levelsData = levelsData;

        if (place != null && reading != null) {
            final node = place.node;
            id = node.get('id');
            if (node.exists('name')) name = node.get('name');
            // Known before its fields are read: two entities can point to each other
            reading.entities.set(id, this);
            layerId = place.layer.get('id');

            final typeName:String = node.get('type');
            final typeNode = reading.typeNodes.get(typeName);
            if (typeNode == null) reading.fail('entity $id names a type that is neither in the file nor in the schema of the project ($typeName)');
            final editor = reading.object(typeNode.get('editor'));
            final layerDef = reading.layerNodes.get(place.layer.get('layer'));
            final gridSize = layerDef != null ? Std.int(layerDef.get('gridSize')) : 16;

            width = Std.int(node.exists('width') ? node.get('width') : editor.get('width'));
            height = Std.int(node.exists('height') ? node.get('height') : editor.get('height'));

            if (levelsData != null) {
                def = levelsData._findEntityDefWithUid(reading.entityUids.get(typeName));
            }
            if (def == null)
                log.warning('Missing definition for entity instance with name: $typeName / levelsData null? ${levelsData == null}');

            // Its place in pixels, and the cell that holds it: an entity whose anchor is on its right or bottom edge is in the cell before
            pxX = Std.int(node.get('x'));
            pxY = Std.int(node.get('y'));
            gridX = Std.int((pxX + (reading.float(editor, 'anchorX', 0) == 1 ? -1 : 0)) / gridSize);
            gridY = Std.int((pxY + (reading.float(editor, 'anchorY', 0) == 1 ? -1 : 0)) / gridSize);

            final attached = reading.object(node.get('components'));
            if (attached != null && attached.keys.length > 0) components = LevelsJson.toDynamic(attached);

            final entered = reading.object(node.get('fields'));
            // (a field the class does not expose is one of this entity only when it gives it a value)
            fieldInstances = [for (info in reading.fieldInfos.get(typeName)) if (!info.inherited || (entered != null && entered.exists(info.name))) {
                new LevelField(levelsData, info, entered, gridSize, def != null ? def.fieldDef(info.name) : null, reading);
            }];
        }

    }

/// Object created from this entity

    /**
     * The object created from this entity, or `null` when there is none (yet).
     */
    public var spawned(get, never):Dynamic;
    function get_spawned():Dynamic {
        return levelsData != null ? levelsData.spawnedOf(id) : null;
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
        return levelsData.spawnedOf(id);

    }

    /**
     * Destroys the object created from this entity, if any. The entity can then be
     * given a new one (`spawn()`, or the next time the entities of its level are created).
     */
    public function destroySpawned():Void {

        if (levelsData == null) return;
        LevelsSpawner.destroySpawned(levelsData, [this]);

    }

    public function fieldInstance(name:String):Null<LevelField> {

        if (this.fieldInstances != null) {
            for (i in 0...this.fieldInstances.length) {
                var inst = this.fieldInstances[i];
                if (inst.def.name == name) {
                    return inst;
                }
            }
        }

        return null;

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelEntity' + LevelsHelpers.objectToString({
                name: def != null && def.name != null ? def.name : '',
                def: ''+def,
                gridX: ''+gridX,
                gridY: ''+gridY,
                pxX: ''+pxX,
                pxY: ''+pxY,
                fieldInstances: ''+fieldInstances,
                width: ''+width,
                height: ''+height,
                id: ''+id,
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
//      * id of the refered LevelEntity
//      */
//     public var entityId:String;

//     /**
//      * id of the LayerInstance containing the refered LevelEntity
//      */
//     public var layerId:String;

//     /**
//      * id of the Level containing the refered LevelEntity
//      */
//     public var levelId:String;

//     /**
//      * id of the World containing the refered EntityInstance
//      */
//     public var worldId:String;

//     public function new(?levelsData:Levels, ?json:DynamicAccess<Dynamic>) {

//         if (json != null) {
//             entityId = json.get('entityId');
//             layerId = json.get('layerId');
//             levelId = json.get('levelId');
//             worldId = json.get('worldId');
//         }

//     }

//     public function toString() {

//         return 'LevelEntityReference' + LevelsHelpers.objectToString({
//             entityId: ''+entityId,
//             layerId: ''+layerId,
//             levelId: ''+levelId,
//             worldId: ''+worldId
//         });

//     }

// }
