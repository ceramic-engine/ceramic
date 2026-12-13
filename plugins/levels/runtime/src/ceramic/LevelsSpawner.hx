package ceramic;

/**
 * Creates the objects of the entities of levels.
 *
 * An entity gets an object when the name of its definition is the name of
 * a type of the schema (a class marked `@schema`, or a type of a `.schema`
 * file). The work is done in four steps, each one for every object of the
 * batch before the next:
 *
 * 1. create each object;
 * 2. give it its plain fields, and what tells where it comes from;
 * 3. give it its references to other objects;
 * 4. call `spawn()` on it.
 *
 * Used through `Level.spawnEntities()`, `LevelWorld.spawnEntities()` and
 * `LevelEntity.spawn()`.
 */
@:allow(ceramic.Levels)
@:allow(ceramic.Level)
@:allow(ceramic.LevelWorld)
@:allow(ceramic.LevelEntity)
class LevelsSpawner {

    /**
     * Whether an entity can have an object: its definition is named after a type of the schema.
     */
    public static function canSpawn(entity:LevelEntity):Bool {

        #if plugin_schema
        return entity != null && entity.def != null && Schema.typeClass(entity.def.identifier) != null;
        #else
        return false;
        #end

    }

    #if plugin_schema
    /**
     * What fills an object from the data of a levels file: an id is the
     * one of an entity, and stands for the object created from it.
     */
    static function contextOf(levels:Levels):SchemaContext {

        var context = new SchemaContext(levels.asset != null ? levels.asset.owner : null);
        context.reference = function(field:SchemaField, id:String):Dynamic {
            return levels.spawnedById.get(id);
        };
        return context;

    }
    #end

    #if plugin_schema
    /**
     * What an entity gives for the fields that are not references, by
     * name, as `Schema.fill()` takes them: the values the level read,
     * for the fields the entity or their default give a value to.
     */
    static function plainData(entity:LevelEntity):Dynamic {

        var data:haxe.DynamicAccess<Dynamic> = {};
        for (field in entity.fieldInstances) {
            if (!field.given || field.value == null || isReference(field.value)) continue;
            data.set(field.def.identifier, plainValue(field.value));
        }
        return data;

    }

    /**
     * What an entity gives for the fields that are references, by name:
     * the id of the entity each one points to, or their ids for a list.
     */
    static function referenceData(entity:LevelEntity):Dynamic {

        var data:haxe.DynamicAccess<Dynamic> = {};
        for (field in entity.fieldInstances) {
            if (field.value == null || !isReference(field.value)) continue;
            var value:Any = field.value;
            if (Std.isOfType(value, LevelEntity)) {
                var target:LevelEntity = value;
                data.set(field.def.identifier, target.id);
            }
            else {
                var items:Array<Any> = value;
                var ids:Array<Dynamic> = [];
                for (item in items) {
                    var target:LevelEntity = item;
                    if (target != null) ids.push(target.id);
                }
                data.set(field.def.identifier, ids);
            }
        }
        return data;

    }
    #end

    /**
     * Creates the objects of the given entities, and of those they refer
     * to. Entities that already have an object keep it.
     * @return The objects of the given entities, those that existed before included
     */
    static function spawn(levels:Levels, entities:Array<LevelEntity>, ?parent:Visual):Array<Dynamic> {

        var result:Array<Dynamic> = [];
        if (levels == null) return result;
        #if plugin_schema

        // The batch: the entities asked for, then the ones they refer to, and so on
        var batch:Array<LevelEntity> = [];
        var inBatch:Map<String,Bool> = new Map();
        var queue = entities.copy();
        var asked = entities.length;
        var index = 0;
        while (index < queue.length) {
            var entity = queue[index++];
            if (entity == null || !canSpawn(entity) || inBatch.exists(entity.id)) continue;
            inBatch.set(entity.id, true);
            if (levels.spawnedById.exists(entity.id)) continue;
            batch.push(entity);
            for (field in entity.fieldInstances) {
                var value:Any = field.value;
                if (value == null) continue;
                if (Std.isOfType(value, LevelEntity)) {
                    queue.push(value);
                }
                else if (Std.isOfType(value, Array)) {
                    var items:Array<Any> = value;
                    for (item in items) {
                        if (item != null && Std.isOfType(item, LevelEntity)) queue.push(item);
                    }
                }
            }
            // What its components point to is created with it, like what its fields point to
            if (entity.components != null) {
                Schema.eachComponentReference(entity.components, function(field, id) {
                    var target = levels.entity(id);
                    if (target != null) queue.push(target);
                });
            }
        }

        // 1. Create
        var created:Array<Dynamic> = [];
        var restored:Array<Bool> = [];
        var context = contextOf(levels);
        for (entity in batch) {
            var name = entity.def.identifier;
            var object:Dynamic = null;
            var wasRestored = false;
            if (levels.spawnRestore != null) {
                object = levels.spawnRestore(entity);
                wasRestored = object != null;
            }
            if (object == null && levels.spawnCreate != null) {
                object = levels.spawnCreate(entity);
            }
            if (object == null) {
                // (the arguments of its constructor are the fields they are named after)
                object = Schema.create(name, plainData(entity));
            }
            created.push(object);
            restored.push(wasRestored);
            levels.spawnedById.set(entity.id, object);
            Schema.registerSpawned(entity.id, object);
            // An object that is saved comes back from a save with the id of its entity
            #if tracker
            if (!wasRestored && Std.isOfType(object, tracker.Serializable)) {
                Reflect.setField(object, '_serializeId', entity.id);
            }
            #end
        }

        // 2. Plain fields, and where the object comes from
        for (i in 0...batch.length) {
            var entity = batch[i];
            var object:Dynamic = created[i];
            var name = entity.def.identifier;
            var info = Schema.type(name);
            // Given to the constructor already
            var skip:Array<String> = [for (argument in info.constructorArguments) argument];
            if (restored[i]) {
                // An object that came back from a save keeps what the save holds (see `Schema.fieldKeptOnRestore()`)
                for (field in info.fields) if (field.keptOnRestore) skip.push(field.name);
            }
            Schema.fill(object, name, plainData(entity), context, skip);
            var level = levelOf(entity);
            if (Std.isOfType(object, Spawn)) {
                var spawned:Spawn = object;
                var from = new SpawnContext();
                from.id = entity.id;
                from.name = entity.name;
                from.x = entity.pxX;
                from.y = entity.pxY;
                from.width = entity.width;
                from.height = entity.height;
                from.col = entity.gridX;
                from.row = entity.gridY;
                from.restored = restored[i];
                from.source = entity;
                from.container = level;
                spawned._spawnContext(from);
            }
            if (Std.isOfType(object, Visual)) {
                var visual:Visual = object;
                var pivotX = entity.def.pivotX;
                var pivotY = entity.def.pivotY;
                visual.anchor(pivotX, pivotY);
                visual.size(entity.width, entity.height);
                visual.pos(entity.pxX, entity.pxY);
            }
        }

        // 3. References: the objects, not the entities
        for (i in 0...batch.length) {
            Schema.fill(created[i], batch[i].def.identifier, referenceData(batch[i]), context);
        }

        // The components an entity attaches to its object: once its fields are there, so that a component can read
        // them, and before `spawn()`. A component that came back with its object from a save is left as it is.
        // (a value that has to be loaded, like a texture, comes when it is loaded: the component is attached then)
        for (i in 0...batch.length) {
            var entity = batch[i];
            var object:Dynamic = created[i];
            if (entity.components == null || !Std.isOfType(object, Entity)) continue;
            var holder:Entity = object;
            Schema.createComponents(entity.components, context, function(components) {
                if (components == null || holder.destroyed) return;
                for (name => component in components) {
                    if (holder.hasComponent(name)) {
                        if (Std.isOfType(component, Entity)) (cast component : Entity).destroy();
                        continue;
                    }
                    holder.component(name, component);
                }
            });
        }

        // 4. Everything is filled
        for (i in 0...batch.length) {
            var object:Dynamic = created[i];
            if (Std.isOfType(object, Spawn)) {
                var spawned:Spawn = object;
                spawned.spawn();
            }
        }

        // Visuals: where the game wants them
        if (parent != null) {
            for (i in 0...asked) {
                var entity = entities[i];
                if (entity == null) continue;
                var object:Dynamic = levels.spawnedById.get(entity.id);
                if (object != null && Std.isOfType(object, Visual)) place(object, entity, parent);
            }
        }

        for (i in 0...asked) {
            var entity = entities[i];
            if (entity == null) continue;
            var object:Dynamic = levels.spawnedById.get(entity.id);
            if (object != null) result.push(object);
        }

        #end
        return result;

    }

    /**
     * Puts the visual of an entity where it belongs: in the layer of a
     * tilemap that shows the layer of its entity, or in any other visual.
     */
    static function place(visual:Visual, entity:LevelEntity, parent:Visual):Void {

        #if plugin_tilemap
        if (Std.isOfType(parent, Tilemap)) {
            var tilemap:Tilemap = cast parent;
            var levelLayer = entity.layerInstance;
            var layer = levelLayer != null && levelLayer.def != null ? tilemap.layer(levelLayer.def.identifier) : null;
            if (layer != null) {
                if (visual.parent != layer) layer.add(visual);
                return;
            }
        }
        #end
        if (visual.parent != parent) parent.add(visual);

    }

    /**
     * Whether the type of an entity is a visual: known from its class, without creating anything.
     */
    static function isVisualType(entity:LevelEntity):Bool {

        #if plugin_schema
        var current:Class<Dynamic> = entity != null && entity.def != null ? Schema.typeClass(entity.def.identifier) : null;
        while (current != null) {
            if (current == Visual) return true;
            current = Type.getSuperClass(current);
        }
        #end
        return false;

    }

    static function levelOf(entity:LevelEntity):Level {

        var layer = entity.layerInstance;
        return layer != null ? layer.level : null;

    }

    /**
     * Whether the value of a field of an entity points to other entities.
     */
    static function isReference(value:Any):Bool {

        if (Std.isOfType(value, LevelEntity)) return true;
        if (Std.isOfType(value, Array)) {
            var items:Array<Any> = value;
            for (item in items) {
                if (item != null) return Std.isOfType(item, LevelEntity);
            }
        }
        return false;

    }

    /**
     * The value of a field as an object takes it: an array is copied, so
     * that the object never changes the data of its level.
     */
    static function plainValue(value:Any):Any {

        if (value != null && Std.isOfType(value, Array)) {
            var items:Array<Any> = value;
            return [for (item in items) plainValue(item)];
        }
        #if plugin_schema
        // A tile of a field is a rectangle of a tileset: an object of the game gets the plain one of the schema
        if (value != null && Std.isOfType(value, LevelTilesetRectangle)) {
            var rect:LevelTilesetRectangle = value;
            return new SchemaTile(rect.tileset != null ? rect.tileset.identifier : null, rect.x, rect.y, rect.w, rect.h);
        }
        #end
        return value;

    }

    #if tracker
    /**
     * Every serializable object reached from `root` through its fields
     * marked `@serialize`, by its `_serializeId`: what a save that came
     * back holds. Arrays and maps of such fields are followed.
     */
    public static function serializedObjects(root:tracker.Serializable):Map<String, Dynamic> {

        var found = new Map<String, Dynamic>();
        collectSerialized(root, found, 0);
        return found;

    }

    static function collectSerialized(value:Dynamic, found:Map<String, Dynamic>, depth:Int):Void {

        if (value == null || depth > 64) return;
        if (Std.isOfType(value, Array)) {
            var items:Array<Dynamic> = value;
            for (item in items) collectSerialized(item, found, depth + 1);
            return;
        }
        if (Std.isOfType(value, haxe.Constraints.IMap)) {
            var map:haxe.Constraints.IMap<Dynamic, Dynamic> = value;
            for (item in map) collectSerialized(item, found, depth + 1);
            return;
        }
        if (!Std.isOfType(value, tracker.Serializable)) return;
        var id:String = Reflect.field(value, '_serializeId');
        if (id != null) {
            // (an object reached twice is followed once)
            if (found.exists(id)) return;
            found.set(id, value);
        }
        var clazz:Class<Dynamic> = Type.getClass(value);
        while (clazz != null) {
            var fieldsMeta = haxe.rtti.Meta.getFields(clazz);
            for (fieldName in Reflect.fields(fieldsMeta)) {
                if (!Reflect.hasField(Reflect.field(fieldsMeta, fieldName), 'serialize')) continue;
                collectSerialized(Reflect.getProperty(value, fieldName), found, depth + 1);
            }
            clazz = Type.getSuperClass(clazz);
        }

    }
    #end

    /**
     * Destroys the objects of the given entities, and forgets them.
     */
    static function destroySpawned(levels:Levels, entities:Array<LevelEntity>):Void {

        if (levels == null) return;
        for (entity in entities) {
            if (entity == null) continue;
            var object:Dynamic = levels.spawnedById.get(entity.id);
            if (object == null) continue;
            levels.spawnedById.remove(entity.id);
            Schema.unregisterSpawned(entity.id, object);
            if (Std.isOfType(object, Entity)) {
                var asEntity:Entity = object;
                if (!asEntity.destroyed) asEntity.destroy();
            }
        }

    }

}
