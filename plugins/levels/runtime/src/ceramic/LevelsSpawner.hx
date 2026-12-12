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

    static var referenceFieldsByType:Map<String,Map<String,Bool>> = new Map();

    /**
     * The fields of a type of the schema that hold objects of a type of
     * the schema, by name: true for a list of them. Read from the
     * description of the type.
     */
    static function referenceFields(type:String):Map<String,Bool> {

        var known = referenceFieldsByType.get(type);
        if (known != null) return known;
        known = new Map();
        referenceFieldsByType.set(type, known);
        var description = Schema.typeDescription(type);
        var parsed:Dynamic = null;
        if (description != null) {
            try {
                parsed = haxe.Json.parse(description);
            }
            catch (e:Dynamic) {}
        }
        var fields:Dynamic = parsed != null ? Reflect.field(parsed, 'fields') : null;
        if (fields != null) {
            for (name in Reflect.fields(fields)) {
                var field:Dynamic = Reflect.field(fields, name);
                if (field == null || Std.isOfType(field, String)) continue;
                var kind:Dynamic = Reflect.field(field, 'type');
                if (kind == 'Ref') {
                    known.set(name, false);
                }
                else if (kind == 'Array') {
                    var item:Dynamic = Reflect.field(field, 'of');
                    if (item != null && !Std.isOfType(item, String) && Reflect.field(item, 'type') == 'Ref') known.set(name, true);
                }
            }
        }
        return known;

    }

    /**
     * The entities the components of an entity point to, from what the
     * entity writes for them (see `LevelEntity.componentReferences`).
     * Null when there is none.
     */
    @:allow(ceramic.LevelEntity)
    static function componentReferences(components:haxe.DynamicAccess<Dynamic>, reading:LevelsReading):Map<String,Map<String,Any>> {

        var result:Map<String,Map<String,Any>> = null;
        for (name in components.keys()) {
            var entry:Dynamic = components.get(name);
            if (entry == null || Std.isOfType(entry, String)) continue;
            var type:Dynamic = Reflect.field(entry, 'type');
            var props:Dynamic = Reflect.field(entry, 'props');
            if (type == null || props == null || !Std.isOfType(type, String)) continue;
            var references = referenceFields(type);
            for (prop => isList in references) {
                var written:Dynamic = Reflect.field(props, prop);
                if (written == null) continue;
                var value:Any = null;
                if (isList) {
                    if (!Std.isOfType(written, Array)) continue;
                    var ids:Array<Dynamic> = written;
                    var targets:Array<LevelEntity> = [];
                    for (id in ids) {
                        var target = Std.isOfType(id, String) ? reading.entity(id) : null;
                        if (target != null) targets.push(target);
                    }
                    value = targets;
                }
                else {
                    value = Std.isOfType(written, String) ? reading.entity(written) : null;
                    if (value == null) continue;
                }
                if (result == null) result = new Map();
                var ofComponent = result.get(name);
                if (ofComponent == null) {
                    ofComponent = new Map();
                    result.set(name, ofComponent);
                }
                ofComponent.set(prop, value);
            }
        }
        return result;

    }

    /**
     * What an entity writes for its components, with the objects in place
     * of the ids of the entities a component points to. An entity whose
     * object could not be created leaves the field as the class has it.
     */
    static function componentsWithObjects(levels:Levels, entity:LevelEntity):haxe.DynamicAccess<Dynamic> {

        var written = entity.components;
        var references = entity.componentReferences;
        if (written == null || references == null) return written;
        var result:haxe.DynamicAccess<Dynamic> = {};
        for (name in written.keys()) {
            var entry:Dynamic = written.get(name);
            var targets = references.get(name);
            if (targets == null) {
                result.set(name, entry);
                continue;
            }
            var props:haxe.DynamicAccess<Dynamic> = {};
            var given:Dynamic = Reflect.field(entry, 'props');
            for (prop in Reflect.fields(given)) {
                if (!targets.exists(prop)) props.set(prop, Reflect.field(given, prop));
            }
            for (prop => value in targets) {
                if (Std.isOfType(value, LevelEntity)) {
                    var target:LevelEntity = cast value;
                    var object:Dynamic = levels.spawnedByIid.get(target.iid);
                    if (object != null) props.set(prop, object);
                }
                else {
                    var items:Array<LevelEntity> = cast value;
                    var objects:Array<Dynamic> = [];
                    for (item in items) {
                        var object:Dynamic = levels.spawnedByIid.get(item.iid);
                        if (object != null) objects.push(object);
                    }
                    props.set(prop, objects);
                }
            }
            var copy:haxe.DynamicAccess<Dynamic> = {};
            for (key in Reflect.fields(entry)) copy.set(key, Reflect.field(entry, key));
            copy.set('props', props);
            result.set(name, copy);
        }
        return result;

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
            if (entity == null || !canSpawn(entity) || inBatch.exists(entity.iid)) continue;
            inBatch.set(entity.iid, true);
            if (levels.spawnedByIid.exists(entity.iid)) continue;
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
            if (entity.componentReferences != null) {
                for (targets in entity.componentReferences) {
                    for (value in targets) {
                        if (Std.isOfType(value, LevelEntity)) {
                            queue.push(value);
                        }
                        else {
                            var items:Array<LevelEntity> = cast value;
                            for (item in items) queue.push(item);
                        }
                    }
                }
            }
        }

        // 1. Create
        var created:Array<Dynamic> = [];
        var restored:Array<Bool> = [];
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
                var arguments:Array<Dynamic> = [];
                for (argument in Schema.constructorArguments(name)) {
                    var field = entity.fieldInstance(argument);
                    arguments.push(field != null && field.given ? plainValue(field.value) : null);
                }
                object = Type.createInstance(Schema.typeClass(name), arguments);
            }
            created.push(object);
            restored.push(wasRestored);
            levels.spawnedByIid.set(entity.iid, object);
            // An object that is saved comes back from a save with the id of its entity
            #if tracker
            if (!wasRestored && Std.isOfType(object, tracker.Serializable)) {
                Reflect.setField(object, '_serializeId', entity.iid);
            }
            #end
        }

        // 2. Plain fields, and where the object comes from
        for (i in 0...batch.length) {
            var entity = batch[i];
            var object:Dynamic = created[i];
            var name = entity.def.identifier;
            var arguments = Schema.constructorArguments(name);
            for (fieldName in Schema.fieldNames(name)) {
                // Given to the constructor already
                if (arguments.indexOf(fieldName) != -1) continue;
                var field = entity.fieldInstance(fieldName);
                if (field == null || !field.given || field.value == null || isReference(field.value)) continue;
                // An object that came back from a save keeps what the save holds (see `Schema.fieldKeptOnRestore()`)
                if (restored[i] && Schema.fieldKeptOnRestore(name, fieldName)) continue;
                Reflect.setProperty(object, fieldName, plainValue(field.value));
            }
            var level = levelOf(entity);
            if (Std.isOfType(object, Spawn)) {
                var spawned:Spawn = object;
                spawned._spawnContext(entity, level, restored[i]);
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
            var entity = batch[i];
            var object:Dynamic = created[i];
            var name = entity.def.identifier;
            for (fieldName in Schema.fieldNames(name)) {
                var field = entity.fieldInstance(fieldName);
                if (field == null || field.value == null || !isReference(field.value)) continue;
                var value:Any = field.value;
                if (Std.isOfType(value, LevelEntity)) {
                    var target:LevelEntity = value;
                    Reflect.setProperty(object, fieldName, levels.spawnedByIid.get(target.iid));
                }
                else {
                    var items:Array<Any> = value;
                    var objects:Array<Dynamic> = [];
                    for (item in items) {
                        var target:LevelEntity = item;
                        var found:Dynamic = target != null ? levels.spawnedByIid.get(target.iid) : null;
                        if (found != null) objects.push(found);
                    }
                    Reflect.setProperty(object, fieldName, objects);
                }
            }
        }

        // The components an entity attaches to its object: once its fields are there, so that a component can read
        // them, and before `spawn()`. A component that came back with its object from a save is left as it is.
        // (a value that has to be loaded, like a texture, comes when it is loaded: the component is attached then)
        for (i in 0...batch.length) {
            var entity = batch[i];
            var object:Dynamic = created[i];
            if (entity.components == null || !Std.isOfType(object, Entity)) continue;
            var holder:Entity = object;
            var assets:Assets = levels.asset != null ? levels.asset.owner : null;
            new ConvertComponentMap().basicToField(holder, 'components', assets, componentsWithObjects(levels, entity), function(components) {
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
                var object:Dynamic = levels.spawnedByIid.get(entity.iid);
                if (object != null && Std.isOfType(object, Visual)) place(object, entity, parent);
            }
        }

        for (i in 0...asked) {
            var entity = entities[i];
            if (entity == null) continue;
            var object:Dynamic = levels.spawnedByIid.get(entity.iid);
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
            var object:Dynamic = levels.spawnedByIid.get(entity.iid);
            if (object == null) continue;
            levels.spawnedByIid.remove(entity.iid);
            if (Std.isOfType(object, Entity)) {
                var asEntity:Entity = object;
                if (!asEntity.destroyed) asEntity.destroy();
            }
        }

    }

}
