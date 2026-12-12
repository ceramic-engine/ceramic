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

    /**
     * The components the entity attaches to the object created from it,
     * as its file writes them: by name, each with the `type` of the
     * component and the values of its fields (`props`), the way an item of
     * a fragment writes its own. Null when it has none.
     */
    public var components:haxe.DynamicAccess<Dynamic> = null;

    /**
     * The entities the components of this entity point to: by the name of
     * the component, then of its field, a `LevelEntity` or an array of
     * them. A field of a component that holds an object of a type of the
     * schema is written as the id of an entity, like a field of an entity;
     * the component gets the object created from it. Null when no
     * component points to an entity.
     */
    public var componentReferences:Map<String,Map<String,Any>> = null;

    public function new(?levelsData:Levels, ?place:LevelsReading.LevelsEntityPlace, ?reading:LevelsReading) {

        this.levelsData = levelsData;

        if (place != null && reading != null) {
            final node = place.node;
            iid = node.get('id');
            // Known before its fields are read: two entities can point to each other
            reading.entities.set(iid, this);
            layerIid = place.layer.get('id');

            final typeName:String = node.get('type');
            final typeNode = reading.typeNodes.get(typeName);
            if (typeNode == null) reading.fail('entity $iid names a type that is neither in the file nor in the schema of the project ($typeName)');
            final editor = reading.object(typeNode.get('editor'));
            final layerDef = reading.layerNodes.get(place.layer.get('layer'));
            final gridSize = layerDef != null ? Std.int(layerDef.get('gridSize')) : 16;

            width = Std.int(node.exists('width') ? node.get('width') : editor.get('width'));
            height = Std.int(node.exists('height') ? node.get('height') : editor.get('height'));

            if (levelsData != null) {
                def = levelsData.findEntityDef(reading.entityUids.get(typeName));
            }
            if (def == null)
                log.warning('Missing definition for entity instance with identifier: $typeName / levelsData null? ${levelsData == null}');

            // Its place in pixels, and the cell that holds it: an entity whose pivot is on its right or bottom edge is in the cell before
            pxX = Std.int(node.get('x'));
            pxY = Std.int(node.get('y'));
            gridX = Std.int((pxX + (reading.float(editor, 'pivotX', 0) == 1 ? -1 : 0)) / gridSize);
            gridY = Std.int((pxY + (reading.float(editor, 'pivotY', 0) == 1 ? -1 : 0)) / gridSize);

            final attached = reading.object(node.get('components'));
            if (attached != null && attached.keys.length > 0) components = LevelsJson.toDynamic(attached);
            #if plugin_schema
            if (components != null) componentReferences = LevelsSpawner.componentReferences(components, reading);
            #end

            final entered = reading.object(node.get('fields'));
            fieldInstances = [for (info in reading.fieldInfos.get(typeName)) {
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
