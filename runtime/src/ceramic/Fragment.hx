package ceramic;

import ceramic.Assets;
import ceramic.Entity;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
import haxe.Json;

using StringTools;
using ceramic.Extensions;

/**
 * A fragment is a powerful container that manages groups of entities and visuals
 * loaded from fragment data files (.fragment).
 * 
 * Fragments provide:
 * - Dynamic entity instantiation from data definitions
 * - Timeline-based animation support with tracks and keyframes
 * - Component system integration
 * - Hierarchical entity management
 * - Asset loading and dependency management
 * 
 * Fragments are commonly used for:
 * - UI layouts and screens
 * - Reusable game objects and prefabs
 * - Animated sequences and cutscenes
 * - Data-driven content that needs to be loaded/unloaded dynamically
 * 
 * @see FragmentData
 * @see FragmentItem
 * @see Timeline
 */
@schema
class Fragment extends Layer {

    /**
     * The asset manager used to load resources referenced by this fragment.
     * If not provided, the fragment will use the default app assets.
     */
    public var assets(default,null):Assets = null;

    /**
     * Array of all entity instances created from fragment items.
     * This includes all types of entities: visuals, components, and other objects.
     * An item whose class is not an `Entity` (a plain class of the schema)
     * is not here: `get()` finds it by its id like the others.
     */
    public var entities(default,null):Array<Entity>;

    /**
     * The objects created from items whose class is not an `Entity` (a
     * plain class of the schema), by the id of their item.
     */
    var plainObjects:Map<String,Dynamic> = new Map();

    /** The items whose object was just created and has not been filled yet, by id. */
    var freshItems:Map<String,Bool> = new Map();

    /** Which items point to each item, through a field of theirs or of one of their components: by the id pointed to. */
    var referrers:Map<String,Array<String>> = new Map();

    /** True while the items of new fragment data are put one after the other. */
    var loadingItems:Bool = false;

    /**
     * Array of fragment item definitions loaded from fragment data.
     * Each item describes an entity to be instantiated with its properties.
     */
    public var items(default,null):Array<FragmentItem>;

    /**
     * Array of timeline track data for animating entity properties.
     * Each track defines keyframe animations for a specific entity field.
     */
    public var tracks(default,null):Array<TimelineTrackData>;

    /**
     * Frames per second for timeline animations.
     * Affects the playback speed of all timeline tracks in this fragment.
     * Default is 30 FPS.
     */
    public var fps(default,set):Int = 30;

    /**
     * The fragment data that defines this fragment's content.
     * Setting this property will instantiate/update all entities and animations.
     */
    public var fragmentData(default,set):FragmentData = null;

    /**
     * The fragments asset this fragment takes its data from, if any.
     * Set with `loadFromAsset()`.
     */
    public var fragmentsAsset(default,null):FragmentsAsset = null;

    /**
     * The id of the fragment taken from `fragmentsAsset`.
     */
    public var fragmentsAssetId(default,null):String = null;

    /**
     * When this fragment is an item of another fragment, the fragment that owns it.
     */
    var ownerFragment:Fragment = null;

    /**
     * Whether this fragment can be resized.
     * When true, the fragment dimensions can be changed after initialization.
     */
    public var resizable:Bool = false;

    /**
     * Whether the timeline should automatically update each frame.
     * Set to false to manually control timeline playback.
     * Default is true.
     */
    public var autoUpdateTimeline(default, set):Bool = true;
    function set_autoUpdateTimeline(autoUpdateTimeline:Bool):Bool {
        if (this.autoUpdateTimeline != autoUpdateTimeline) {
            this.autoUpdateTimeline = autoUpdateTimeline;
            if (timeline != null) {
                timeline.autoUpdate = autoUpdateTimeline;
            }
        }
        return autoUpdateTimeline;
    }

    /**
     * Number of pending asset loads.
     * When this reaches 0, the fragment becomes ready.
     */
    public var pendingLoads(default,null):Int = 0;

    /**
     * The timeline instance managing animations for this fragment.
     * Created automatically when tracks are added.
     */
    public var timeline:Timeline = null;

    /**
     * Whether the fragment has finished loading all assets and is ready to use.
     * Becomes true when all pending loads complete.
     */
    public var ready(default,null):Bool = false;

    /**
     * Event emitted when the fragment becomes ready.
     * All assets are loaded and entities are instantiated.
     */
    @event function _ready();

    /**
     * Schedule a callback to be executed when the fragment is ready.
     * If already ready, the callback is executed immediately.
     * 
     * @param owner The entity that owns this callback (for cleanup)
     * @param cb The callback to execute when ready
     */
    public function scheduleWhenReady(owner:Entity, cb:()->Void) {

        if (ready) {
            cb();
        }
        else {
            onceReady(owner, cb);
        }

    }

    function willEmitReady() {

        ready = true;

    }

/// Internal

    static var basicTypes:Map<String,Bool> = [
        'Bool' => true,
        'Int' => true,
        'Float' => true,
        'String' => true,
        'ceramic.Color' => true,
        'ceramic.ScriptContent' => true
    ];

/// Create from data

    static var cachedFragmentData:Map<String,FragmentData> = new Map();

    /**
     * Cache fragment data for later retrieval by ID.
     * This allows fragments to reference other fragments efficiently.
     * 
     * @param fragmentData The fragment data to cache
     */
    public static function cacheData(fragmentData:FragmentData) {

        cachedFragmentData.set(fragmentData.id, fragmentData);

    }

    /**
     * Retrieve cached fragment data by ID.
     * The data must have been previously cached with `cacheData()`.
     * 
     * @param fragmentId The ID of the fragment data to retrieve
     * @return The cached fragment data, or null if not found
     */
    public static function getData(fragmentId:String):Null<FragmentData> {

        return cachedFragmentData.get(fragmentId);

    }

/// Lifecycle

    /**
     * Create a new fragment instance.
     * 
     * @param assets Optional asset manager for loading resources.
     *               If not provided, uses the default app assets.
     */
    public function new(?assets:Assets) {

        super();

        this.assets = assets != null ? assets : app.assets;

        entities = [];
        items = [];

        #if ceramic_debug_fragments
        trace('new Fragment(context=$context)');
        #end

    }

/// Data

    function set_fragmentData(fragmentData:FragmentData):FragmentData {

        #if ceramic_debug_fragments
        trace('set fragmentData ${fragmentData.id} / $fragmentData');
        onceReady(this, function() {
            log.success('READY fragment ${fragmentData.id}');
        });
        #end

        pendingLoads++;

        this.fragmentData = fragmentData;
        var usedIds = new Map<String,Bool>();

        if (fragmentData != null) {

            width = fragmentData.width;
            height = fragmentData.height;

            if (fragmentData.color != null) {
                color = fragmentData.color;
            }
            else {
                color = Color.BLACK;
            }

            if (fragmentData.transparent != null) {
                transparent = fragmentData.transparent;
            }
            else {
                transparent = true;
            }

            if (fragmentData.items != null) {
                // Add/Update items
                // (every object exists before any is filled: an item can point to another one, whatever their order)
                loadingItems = true;
                for (item in fragmentData.items) {
                    prepareItem(item);
                }
                for (item in fragmentData.items) {
                    putItem(item);
                    usedIds.set(item.id, true);
                }
                loadingItems = false;
            }

        }

        // Remove unused items
        var toRemove = null;
        for (entity in entities) {
            if (!usedIds.exists(entity.id)) {
                if (toRemove == null)
                    toRemove = [];
                toRemove.push(entity.id);
            }
        }
        for (id in plainObjects.keys()) {
            if (!usedIds.exists(id)) {
                if (toRemove == null)
                    toRemove = [];
                toRemove.push(id);
            }
        }
        if (toRemove != null) {
            for (id in toRemove) {
                // Items that are still used are kept, even if
                // they were displayed inside a removed one
                destroyItem(id);
            }
        }

        // Add fragment-level components
        if (fragmentData != null) {
            pendingLoads++;
            createComponents(
                fragmentData.components,
                function(value) {
                    if (destroyed) return;
                    pendingLoads--;

                    onceReady(this, function() {
                        this.fragmentComponents = value;
                    });

                    if (pendingLoads == 0) emitReady();
                }
            );
        }

        // Set FPS (if any)
        if (fragmentData != null && fragmentData.fps != null) {
            fps = fragmentData.fps;
        }

        // Add/Update tracks (if any)
        var usedTrackIds = new Map<String,Bool>();
        if (fragmentData != null && fragmentData.tracks != null) {
            for (track in fragmentData.tracks) {
                usedTrackIds.set(track.entity + '#' + track.field, true);
                putTrack(track);
            }
        }

        // Remove unused tracks
        if (tracks != null && tracks.length > 0) {
            for (existingTrack in [].concat(tracks)) {
                if (!usedTrackIds.exists(existingTrack.entity + '#' + existingTrack.field)) {
                    removeTrack(existingTrack.entity, existingTrack.field);
                }
            }
        }

        // Add/Update labels (if any)
        var usedLabels = new Map<String,Bool>();
        if (fragmentData != null && fragmentData.labels != null) {
            var rawLabels = fragmentData.labels;
            for (name in rawLabels.keys()) {
                usedLabels.set(name, true);
                var index = rawLabels.get(name);
                putLabel(index, name);
            }
        }

        // Remove unused labels
        if (timeline != null && timeline.labels != null) {
            for (existingLabel in [].concat(timeline.labels.original)) {
                if (!usedLabels.exists(existingLabel)) {
                    timeline.removeLabel(existingLabel);
                }
            }
        }

        pendingLoads--;
        if (pendingLoads == 0) emitReady();

        // Once everything is filled, the new objects are told (see `Spawn`)
        spawnWhenReady();

        return fragmentData;

    }

    /**
     * Take the data of this fragment from a fragments asset.
     *
     * The fragment is updated again every time the asset reloads, which is
     * what happens when its file changes and hot reload is active
     * (see `Assets.watchDirectory()`). Entities that stay in the data are
     * kept, so what was bound to them from code stays bound.
     *
     * Fragment items that reference another fragment by id look for it
     * in the same asset first.
     *
     * @param asset The fragments asset (already loaded or not)
     * @param fragmentId The id of the fragment to use in that asset
     */
    public function loadFromAsset(asset:FragmentsAsset, fragmentId:String):Void {

        if (fragmentsAsset != null) {
            fragmentsAsset.offFragmentsChange(handleAssetFragmentsChange);
            fragmentsAsset.offDestroy(handleFragmentsAssetDestroy);
        }

        fragmentsAsset = asset;
        fragmentsAssetId = fragmentId;

        if (asset != null) {
            asset.onFragmentsChange(this, handleAssetFragmentsChange);
            asset.onDestroy(this, handleFragmentsAssetDestroy);
            handleAssetFragmentsChange(asset.fragments, null);
        }

    }

    function handleAssetFragmentsChange(fragments:DynamicAccess<FragmentData>, prevFragments:DynamicAccess<FragmentData>):Void {

        // Nothing loaded (yet, or anymore): keep what is displayed
        if (fragments == null) return;

        var data = fragments.get(fragmentsAssetId);
        if (data != null) {
            fragmentData = data;
        }
        else {
            log.warning('No fragment with id $fragmentsAssetId in ${fragmentsAsset.name}');
        }

    }

    function handleFragmentsAssetDestroy(_):Void {

        fragmentsAsset = null;

    }

    function set_fps(fps:Int):Int {
        if (this.fps != fps) {
            this.fps = fps;
            if (timeline != null) {
                timeline.fps = fps;
            }
            // When fps changes, we need to update track data
            if (tracks != null) {
                for (track in tracks) {
                    putTrack(track);
                }
            }
        }
        return fps;
    }

/// Public API

    /**
     * Create or update an entity from a fragment item definition.
     * If an entity with the same ID already exists, it will be updated.
     * Otherwise, a new entity is created and added to the fragment.
     *
     * A visual is displayed inside the visual named by `item.parent`,
     * or directly inside the fragment when the item has no parent.
     * 
     * @param item The fragment item definition
     * @return The created or updated entity instance,
     *         or null if the class of the item is not available
     */
    public function putItem(item:FragmentItem):Dynamic {

        // (a class that changed gives another object: what the item was before does not count then)
        prepareItem(item);
        var prevItem = getItem(item.id);
        var object:Dynamic = _get(item.id);
        if (object == null) {
            log.error('Cannot create fragment item ${item.id}: class ${item.type} is not available');
            if (prevItem != null) items.remove(prevItem);
            return null;
        }
        var isNew = freshItems.exists(item.id);
        freshItems.remove(item.id);

        // Keep the list of items up to date
        var itemIndex = prevItem != null ? items.indexOf(prevItem) : -1;
        if (itemIndex != -1) {
            items[itemIndex] = item;
        }
        else {
            items.push(item);
        }

        if (!Std.isOfType(object, Entity)) {
            // A plain object of a type of the schema: its fields, and nothing an entity has
            fillSchemaFields(item, object);
            indexReferences(item);
            if (isNew) {
                queueSpawn(item, object);
                refreshReferrers(item.id);
            }
            if (!loadingItems) spawnWhenReady();
            return object;
        }

        var isFragment = item.type == 'ceramic.Fragment';
        var instance:Entity = object;
        var existing:Entity = isNew ? null : instance;

        #if ceramic_entity_data
        // Copy item data
        if (item.data != null && instance.data != null) {
            for (key in Reflect.fields(item.data)) {
                Reflect.setField(instance.data, key, Reflect.field(item.data, key));
            }
        }
        #end

        // Properties the item had before and doesn't have anymore get their default value back
        if (prevItem != null && prevItem.fields != null) {
            for (field in Reflect.fields(prevItem.fields)) {
                if (item.fields == null || !Reflect.hasField(item.fields, field)) {
                    resetItemField(isFragment, item, instance, field);
                }
            }
        }

        // Copy item properties
        if (item.fields != null) {
            // Size is applied last: some properties change it
            // when they are assigned (the texture of a quad).
            var hasWidth = false;
            var hasHeight = false;
            for (field in Reflect.fields(item.fields)) {
                if (field == 'width') {
                    hasWidth = true;
                }
                else if (field == 'height') {
                    hasHeight = true;
                }
                else if (schemaKnows(item.type, field)) {
                    // A field of a type of the schema: filled with the others below
                }
                else {
                    applyItemField(isFragment, item, instance, field, Reflect.field(item.fields, field));
                }
            }
            if (hasWidth) applyItemField(isFragment, item, instance, 'width', Reflect.field(item.fields, 'width'));
            if (hasHeight) applyItemField(isFragment, item, instance, 'height', Reflect.field(item.fields, 'height'));
        }

        // The fields the schema knows of its class: plain values, and the other items it points to
        fillSchemaFields(item, instance);

        // Components
        if (item.components != null && Reflect.fields(item.components).length > 0) {
            pendingLoads++;
            createComponents(item.components, function(map) {
                pendingLoads--;
                if (destroyed) return;
                if (!instance.destroyed && map != null) {
                    onceReady(this, function() {
                        for (k in map.keys()) {
                            var c = map.get(k);
                            if (c != null) {
                                instance.component(k, c);
                            }
                        }
                    });
                }
                if (pendingLoads == 0) emitReady();
            });
        }

        // A few more stuff to do if item is new
        if (existing == null) {

            // If instance has an assets property, set it from our fragment context
            if (!isFragment && typeOfItemField(item, 'assets') == 'ceramic.Assets') {
                instance.setProperty('assets', assets);
            }

        }

        // Who it points to, and who was waiting for it
        indexReferences(item);
        if (existing == null) {
            queueSpawn(item, instance);
            refreshReferrers(item.id);
        }

        // Add it to display tree if it is a visual (new, or moved to another parent)
        if (existing == null || prevItem == null || prevItem.parent != item.parent) {
            attachItem(item, instance);
        }

        // A new instance takes the items that name it as their parent
        if (existing == null) {
            for (i in 0...items.length) {
                var other = items[i];
                if (other.parent == item.id && other.id != item.id) {
                    var otherInstance = _entity(other.id);
                    if (otherInstance != null) {
                        attachItem(other, otherInstance);
                    }
                }
            }
        }

        #if plugin_script
        // If there is a script object, give access to fragment
        var script = instance.script;
        if (script != null) {
            var interp = script.interp;
            if (interp != null) {
                var variables = interp.variables;
                if (variables != null) {
                    variables.set('fragment', this);
                }
            }
        }
        #end

        // Also ensure track is up to date, if there is any and the item is new
        if (existing == null) {
            putTracksForItem(item.id);
        }

        if (!loadingItems) spawnWhenReady();

        return instance;

    }

    /**
     * Makes sure an item has its object, created from its class and not
     * filled yet: the object it had is replaced when its class changed.
     * Returns true when an object was created.
     */
    function prepareItem(item:FragmentItem):Bool {

        var existing:Dynamic = _get(item.id);

        // Remove previous object if its class is different
        if (existing != null && item.type != Type.getClassName(Type.getClass(existing))) {
            destroyItem(item.id);
            existing = null;
        }
        if (existing != null) return false;

        var created:Dynamic = createItemInstance(item);
        if (created == null) return false;
        if (Std.isOfType(created, Entity)) {
            var entity:Entity = created;
            entity.id = item.id;
            entities.push(entity);
        }
        else {
            plainObjects.set(item.id, created);
        }
        freshItems.set(item.id, true);
        #if plugin_schema
        Schema.registerSpawned(item.id, created);
        #end
        return true;

    }

/// Types of the schema

    /** Whether the class of an item is a type of the schema that has a field of that name. */
    function schemaKnows(type:String, field:String):Bool {

        #if plugin_schema
        var info = Schema.type(type);
        return info != null && info.field(field) != null;
        #else
        return false;
        #end

    }

    #if plugin_schema
    var _schemaContext:SchemaContext = null;

    /**
     * What fills an object from the data of this fragment: an id is the
     * one of an item, and stands for its object when it is of the class
     * the field holds.
     */
    function schemaContext():SchemaContext {

        if (_schemaContext == null) {
            var context = new SchemaContext(assets);
            context.reference = function(field:SchemaField, id:String):Dynamic {
                // (by id, or by the name of an item for a reference written by hand)
                var found:Dynamic = _get(id);
                if (found == null) found = _getByName(id);
                if (found == null) {
                    log.warning('Fragment item ${field.name}: no item has the id or the name $id');
                    return null;
                }
                var wanted:Class<Dynamic> = field.target != null ? Type.resolveClass(field.target) : null;
                if (wanted != null && !Std.isOfType(found, wanted)) {
                    log.warning('Fragment item ${field.name}: item $id is not a ${field.target}');
                    return null;
                }
                return found;
            };
            _schemaContext = context;
        }
        _schemaContext.assets = assets;
        return _schemaContext;

    }
    #end

    /** Gives the object of an item the fields the schema knows of its class (see `Schema.fill()`). */
    function fillSchemaFields(item:FragmentItem, object:Dynamic):Void {

        #if plugin_schema
        var info = Schema.type(item.type);
        if (info == null || item.fields == null) return;
        pendingLoads++;
        // (what the constructor took is not given again)
        var skip:Array<String> = [for (argument in info.constructorArguments) argument];
        // The size of a visual is given last, once its assets are loaded: some fields change it when they are
        // given (the texture of a quad), and the size the item gives wins
        var sized = Std.isOfType(object, Visual);
        if (sized) {
            skip.push('width');
            skip.push('height');
        }
        Schema.fill(object, item.type, item.fields, schemaContext(), skip, function() {
            pendingLoads--;
            if (destroyed) return;
            if (sized && !(object : Visual).destroyed) {
                var current = getItem(item.id);
                var given:Dynamic = current != null ? current.fields : null;
                if (given != null) {
                    var visual:Visual = object;
                    if (Reflect.hasField(given, 'width') && info.field('width') != null) visual.width = Reflect.field(given, 'width');
                    if (Reflect.hasField(given, 'height') && info.field('height') != null) visual.height = Reflect.field(given, 'height');
                }
            }
            if (pendingLoads == 0) emitReady();
        });
        #end

    }

    /** Keeps `referrers` up to date for an item: the items its fields and the fields of its components point to. */
    function indexReferences(item:FragmentItem):Void {

        #if plugin_schema
        for (holders in referrers) holders.remove(item.id);
        function found(field:SchemaField, id:String):Void {
            var holders = referrers.get(id);
            if (holders == null) {
                holders = [];
                referrers.set(id, holders);
            }
            if (holders.indexOf(item.id) == -1) holders.push(item.id);
        }
        Schema.eachReference(item.type, item.fields, found);
        Schema.eachComponentReference(item.components, found);
        #end

    }

    /**
     * Gives again their references to the items that point to the one of
     * the given id: called when its object appears, is replaced or goes
     * away, so that what points to it holds the object there is now.
     */
    function refreshReferrers(itemId:String):Void {

        #if plugin_schema
        var holders = referrers.get(itemId);
        if (holders == null || loadingItems) return;
        for (holderId in holders.copy()) {
            if (holderId == itemId) continue;
            var holderItem = getItem(holderId);
            var holder:Dynamic = _get(holderId);
            if (holderItem == null || holder == null) continue;
            Schema.fill(holder, holderItem.type, Schema.referenceData(holderItem.type, holderItem.fields), schemaContext());
            if (holderItem.components == null || !Std.isOfType(holder, Entity)) continue;
            var holderEntity:Entity = holder;
            for (name in Reflect.fields(holderItem.components)) {
                var entry:Dynamic = Reflect.field(holderItem.components, name);
                if (entry == null || Std.isOfType(entry, String)) continue;
                var typeName:Dynamic = Reflect.field(entry, 'type');
                var attached:Dynamic = holderEntity.component(name);
                if (attached == null || typeName == null || !Std.isOfType(typeName, String)) continue;
                var data:Dynamic = Reflect.hasField(entry, 'fields') ? Reflect.field(entry, 'fields') : Reflect.field(entry, 'props');
                Schema.fill(attached, typeName, Schema.referenceData(typeName, data), schemaContext());
            }
        }
        #end

    }

/// Spawn

    #if plugin_schema
    var pendingSpawns:Array<{item:FragmentItem, object:Dynamic}> = null;

    var spawnScheduled:Bool = false;
    #end

    /** Remembers a new object that wants to be told when everything is filled (see `Spawn`). */
    function queueSpawn(item:FragmentItem, object:Dynamic):Void {

        #if plugin_schema
        if (!Std.isOfType(object, Spawn)) return;
        if (pendingSpawns == null) pendingSpawns = [];
        pendingSpawns.push({ item: item, object: object });
        #end

    }

    /**
     * Calls `spawn()` on the new objects once the fragment is ready: their
     * fields, their references and their components are there by then.
     */
    function spawnWhenReady():Void {

        #if plugin_schema
        if (pendingSpawns == null) return;
        if (pendingLoads == 0) {
            flushSpawns();
        }
        else if (!spawnScheduled) {
            spawnScheduled = true;
            onceReady(this, function() {
                spawnScheduled = false;
                flushSpawns();
            });
        }
        #end

    }

    #if plugin_schema
    function flushSpawns():Void {

        if (pendingSpawns == null) return;
        var spawns = pendingSpawns;
        pendingSpawns = null;
        // Where each one comes from, then `spawn()`, each for every object before the next
        for (entry in spawns) {
            var from = new SpawnContext();
            from.id = entry.item.id;
            from.name = entry.item.name;
            if (Std.isOfType(entry.object, Visual)) {
                var visual:Visual = entry.object;
                from.x = visual.x;
                from.y = visual.y;
                from.width = visual.width;
                from.height = visual.height;
            }
            else {
                var item:Dynamic = entry.item;
                if (Reflect.hasField(item, 'x')) from.x = Reflect.field(item, 'x');
                if (Reflect.hasField(item, 'y')) from.y = Reflect.field(item, 'y');
                if (Reflect.hasField(item, 'width')) from.width = Reflect.field(item, 'width');
                if (Reflect.hasField(item, 'height')) from.height = Reflect.field(item, 'height');
            }
            from.source = entry.item;
            from.container = this;
            var spawned:Spawn = entry.object;
            spawned._spawnContext(from);
        }
        for (entry in spawns) {
            if (Std.isOfType(entry.object, Entity) && (entry.object : Entity).destroyed) continue;
            var spawned:Spawn = entry.object;
            spawned.spawn();
        }

    }
    #end

/// Items

    function createItemInstance(item:FragmentItem):Dynamic {

        #if plugin_schema
        // A type of the schema: created by the schema, the arguments of its constructor taken from its fields
        // (a fragment inside this one is created below, with the assets of this one)
        if (item.type != 'ceramic.Fragment' && Schema.type(item.type) != null) return Schema.create(item.type, item.fields);
        #end

        var entityClass = Type.resolveClass(item.type);
        if (entityClass == null) {
            // (said once an item: nothing is created for it, which is not something to keep quiet)
            if (item.type == null) log.warning('Fragment item ${item.id} names no class (key `type`): nothing is created for it');
            else log.warning('Fragment item ${item.id}: no class ${item.type} in this app, nothing is created for it');
            return null;
        }

        var newArgs:Array<Dynamic> = [];
        if (item.type == 'ceramic.Fragment') {
            newArgs.push(assets);
            #if ceramic_debug_fragments
            log.info('load item (fragment) ${item.id}');
            #end
        }

        var instance:Entity = cast Type.createInstance(entityClass, newArgs);
        if (instance == null) {
            throw 'Failed to create instance of ${item.type}';
        }

        if (item.type == 'ceramic.Fragment') {
            var frag:ceramic.Fragment = cast instance;
            frag.depthRange = 1;
            frag.ownerFragment = this;
        }

        return instance;

    }

    /**
     * Display the visual of an item inside the visual of its parent item,
     * or inside the fragment itself if it has no (valid) parent.
     */
    function attachItem(item:FragmentItem, instance:Entity):Void {

        if (!Std.isOfType(instance, Visual))
            return;

        var visual:Visual = cast instance;
        var target:Visual = this;

        if (item.parent != null) {
            var parentEntity = _entity(item.parent);
            if (parentEntity != null && parentEntity != instance && Std.isOfType(parentEntity, Visual)) {
                target = cast parentEntity;

                // An item cannot be displayed inside itself
                var up:Visual = target;
                while (up != null && up != this) {
                    if (up == visual) {
                        log.warning('Item ${item.id} cannot be inside ${item.parent}: that would make a loop');
                        target = this;
                        break;
                    }
                    up = up.parent;
                }
            }
        }

        if (visual.parent != target) {
            target.add(visual);
        }

    }

    static var defaultValues:Map<String,Map<String,Dynamic>> = new Map();

    /**
     * Give its default value back to a property an item doesn't provide anymore.
     */
    function resetItemField(isFragment:Bool, item:FragmentItem, instance:Entity, field:String):Void {

        if (isFragment && field == 'fragmentData') {
            putNestedFragmentData(item, cast instance, null);
            return;
        }

        var forClass = defaultValues.get(item.type);
        if (forClass == null) {
            forClass = new Map();
            defaultValues.set(item.type, forClass);
        }

        if (!forClass.exists(field)) {
            // The default value is the one a new instance has
            var value:Dynamic = null;
            var fresh:Dynamic = createItemInstance(item);
            if (fresh != null) {
                value = Reflect.getProperty(fresh, field);
                // Only plain values are kept: anything else belongs to that instance
                if (!(Std.isOfType(value, Bool) || Std.isOfType(value, Float) || Std.isOfType(value, String) || Reflect.isEnumValue(value))) {
                    value = null;
                }
                if (Std.isOfType(fresh, Entity)) (fresh : Entity).destroy();
            }
            forClass.set(field, value);
        }

        instance.setProperty(field, forClass.get(field));

    }

    function applyItemField(isFragment:Bool, item:FragmentItem, instance:Entity, field:String, value:Dynamic):Void {

        if (isFragment && field == 'fragmentData') {
            putNestedFragmentData(item, cast instance, value);
            return;
        }

        var fieldType = typeOfItemField(item, field);
        var converter = fieldType != null ? app.converters.get(fieldType) : null;
        if (converter != null) {
            putItemField(item, instance, field, value, converter);
        }
        else {
            if (fieldType != null && !basicTypes.exists(fieldType) && Std.isOfType(value, String)) {
                var resolvedEnum = Type.resolveEnum(fieldType);
                if (resolvedEnum != null) {
                    var valueStr:String = value;
                    for (name in Type.getEnumConstructs(resolvedEnum)) {
                        if (name.toLowerCase() == valueStr.toLowerCase()) {
                            value = Type.createEnum(resolvedEnum, name);
                            break;
                        }
                    }
                }
            }
            instance.setProperty(field, value);
        }

    }

    /**
     * Assign the data of a fragment that is an item of this fragment.
     * `value` is either fragment data or the id of another fragment.
     */
    function putNestedFragmentData(item:FragmentItem, nested:Fragment, value:Dynamic):Void {

        var data:FragmentData = null;
        if (value != null && Std.isOfType(value, String)) {
            data = resolveFragmentData(value);
            if (data == null) {
                log.warning('Item ${item.id}: no fragment with id $value');
            }
        }
        else {
            data = value;
        }

        // A fragment cannot contain itself
        if (data != null) {
            var owner = this;
            while (owner != null) {
                if (owner.fragmentData != null && owner.fragmentData.id == data.id) {
                    log.error('Item ${item.id}: fragment ${data.id} cannot contain itself');
                    data = null;
                    break;
                }
                owner = owner.ownerFragment;
            }
        }

        pendingLoads++;
        nested.onceReady(this, function() {
            pendingLoads--;
            if (destroyed) return;
            if (pendingLoads == 0) emitReady();
        });
        nested.fragmentData = data;

    }

    /**
     * Find the data of another fragment from its id: in the fragments asset
     * this fragment (or the fragment it is an item of) was loaded from,
     * then in the data cached with `cacheData()`.
     */
    function resolveFragmentData(fragmentId:String):Null<FragmentData> {

        var owner = this;
        while (owner != null) {
            var asset = owner.fragmentsAsset;
            if (asset != null && asset.fragments != null) {
                var data = asset.fragments.get(fragmentId);
                if (data != null)
                    return data;
            }
            owner = owner.ownerFragment;
        }

        return getData(fragmentId);

    }

    /**
     * Create the components a fragment or one of its items describes (see
     * `Schema.createComponents()`). Without the `schema` plugin, nothing
     * knows what a component described in a file is: none is created.
     */
    function createComponents(description:Dynamic, done:Map<String,Component>->Void):Void {

        #if plugin_schema
        Schema.createComponents(description, schemaContext(), done);
        #else
        if (description != null && Reflect.fields(description).length > 0) {
            log.warning('Components described in a fragment need the schema plugin');
        }
        done(null);
        #end

    }

    private function typeOfItemField(item:FragmentItem, field:String):String {

        return typeOfClassField(item.type, field);

    }

    private function typeOfClassField(entityType:String, field:String):String {

        // A type of the schema knows the type of its fields: a visual of Ceramic, or a class of the project
        #if plugin_schema
        var info = Schema.type(entityType);
        if (info != null) {
            var known = info.field(field);
            if (known != null) return known.haxeType;
        }
        #end

        // A class that is no type of the schema: from reflection, when the app has it
        #if ceramic_entity_field_info
        return FieldInfo.typeOf(entityType, field);
        #else
        return null;
        #end

    }

    private function putItemField(item:FragmentItem, instance:Entity, field:String, value:Dynamic, converter:ConvertField<Dynamic,Dynamic>) {

        pendingLoads++;
        converter.basicToField(
            instance,
            field,
            assets,
            value,
            function(value:Dynamic) {

                pendingLoads--;
                if (destroyed) return;

                if (!instance.destroyed) {
                    instance.setProperty(field, value);

                    // The size given by the item wins over the one
                    // a property brings when it is assigned
                    var currentItem = getItem(item.id);
                    if (currentItem != null && currentItem.fields != null && field != 'width' && field != 'height') {
                        if (Reflect.hasField(currentItem.fields, 'width') && typeOfItemField(currentItem, 'width') == 'Float') {
                            instance.setProperty('width', Reflect.field(currentItem.fields, 'width'));
                        }
                        if (Reflect.hasField(currentItem.fields, 'height') && typeOfItemField(currentItem, 'height') == 'Float') {
                            instance.setProperty('height', Reflect.field(currentItem.fields, 'height'));
                        }
                    }
                }

                if (pendingLoads == 0) emitReady();
            }
        );

    }

    /**
     * Get the object of an item by its name: an entity, or a plain object
     * of a type of the schema. The id of the item is accepted too.
     *
     * ```haxe
     * var title:Text = fragment.get('title');
     * ```
     *
     * @param name The name of the item (or its id)
     * @return The object created from the item, or null if not found
     */
    public extern inline overload function get(name:String):Dynamic {
        return _find(name);
    }

    /**
     * Get the object of an item by its name (or its id), as an object of the given class.
     *
     * @param name The name of the item (or its id)
     * @param type The expected class
     * @return The object, or null if not found or not of that class
     */
    public extern inline overload function get<T>(name:String, type:Class<T>):T {
        return _getWithType(name, type);
    }

    function _find(key:String):Dynamic {

        var found:Dynamic = _getByName(key);
        return found != null ? found : _get(key);

    }

    function _getByName(name:String):Dynamic {

        if (items != null && name != null) {
            for (item in items) {
                if (item.name == name) {
                    return _get(item.id);
                }
            }
        }

        return null;

    }

    function _get(itemId:String):Dynamic {

        for (entity in entities) {
            if (entity.id == itemId) {
                return entity;
            }
        }

        return plainObjects.get(itemId);

    }

    /** The object of an item when it is an entity, null otherwise. */
    function _entity(itemId:String):Entity {

        for (entity in entities) {
            if (entity.id == itemId) {
                return entity;
            }
        }

        return null;

    }

    function _getWithType<T>(key:String, type:Class<T>):T {
        final found:Dynamic = _find(key);
        if (found != null && Std.isOfType(found, type)) {
            return cast found;
        }
        return null;
    }


    @:noCompletion @:deprecated
    public function getItemInstanceByName(name:String):Entity {

        var found:Dynamic = _find(name);
        return found != null && Std.isOfType(found, Entity) ? cast found : null;

    }

    /**
     * Get a fragment item definition by ID.
     * 
     * @param itemId The ID of the item to retrieve
     * @return The fragment item definition, or null if not found
     */
    public function getItem(itemId:String):FragmentItem {

        for (item in items) {
            if (item.id == itemId) {

                return item;
            }
        }

        return null;

    }

    /**
     * Get a fragment item definition by name.
     * 
     * @param name The name of the item to retrieve
     * @return The fragment item definition, or null if not found
     */
    public function getItemByName(name:String):FragmentItem {

        for (item in items) {
            if (item.name == name) {

                return item;
            }
        }

        return null;

    }

    /**
     * Get the entity class name for a fragment item.
     * 
     * @param itemId The ID of the item
     * @return The fully qualified class name of the entity type
     */
    public function typeOfItem(itemId:String):String {

        var item = getItem(itemId);
        if (item != null) {
            return item.type;
        }
        else {
            log.warning('Failed to resolve entity type for item $itemId');
            return null;
        }

    }

    /**
     * Remove an entity and its item definition from the fragment.
     * The entity will be destroyed, as well as the items
     * that have it as their parent.
     * 
     * @param itemId The ID of the item to remove
     */
    public function removeItem(itemId:String):Void {

        // Remove the items inside this one first
        var children:Array<String> = null;
        for (item in items) {
            if (item.parent == itemId && item.id != itemId) {
                if (children == null)
                    children = [];
                children.push(item.id);
            }
        }
        if (children != null) {
            for (childId in children) {
                // Could have been removed already by another child
                if (getItem(childId) != null) {
                    removeItem(childId);
                }
            }
        }

        destroyItem(itemId);

    }

    /**
     * Remove a single item. The visuals of other items that
     * are displayed inside it are moved to the fragment.
     */
    function destroyItem(itemId:String):Void {

        #if plugin_schema
        var gone:Dynamic = _get(itemId);
        if (gone != null) Schema.unregisterSpawned(itemId, gone);
        #end

        for (entity in entities) {
            if (entity.id == itemId) {

                if (Std.isOfType(entity, Visual)) {
                    var visual:Visual = cast entity;
                    for (other in entities) {
                        if (other != entity && Std.isOfType(other, Visual)) {
                            var otherVisual:Visual = cast other;
                            if (otherVisual.parent == visual) {
                                add(otherVisual);
                            }
                        }
                    }
                }

                entities.remove(entity);
                entity.destroy();

                break;
            }
        }

        plainObjects.remove(itemId);
        freshItems.remove(itemId);

        for (item in items) {
            if (item.id == itemId) {

                items.remove(item);

                break;
            }
        }

        // It points to nothing anymore, and what pointed to it holds nothing
        for (holders in referrers) holders.remove(itemId);
        refreshReferrers(itemId);

    }

    /**
     * Remove all entities and item definitions from the fragment.
     * All entities will be destroyed.
     */
    public function removeAllItems():Void {

        #if plugin_schema
        for (entity in entities) Schema.unregisterSpawned(entity.id, entity);
        for (itemId in plainObjects.keys()) Schema.unregisterSpawned(itemId, plainObjects.get(itemId));
        #end

        for (entity in [].concat(entities)) {

            entities.remove(entity);
            entity.destroy();

        }

        for (item in [].concat(items)) {

            items.remove(item);

        }

        plainObjects = new Map();
        freshItems = new Map();
        referrers = new Map();

    }

    override function destroy() {

        super.destroy();

        if (timeline != null) {
            timeline.destroy();
            timeline = null;
        }

        removeAllItems();

    }

/// Fragment components

    // We need to override this setter to ensure a component is not accidentally destroyed
    // if provided from fragmentComponents property
    override function set_components(components:ReadOnlyMap<String,Component>):ReadOnlyMap<String,Component> {
        if (_components == components) return components;

        // Remove older components
        if (_components != null) {
            for (name in _components.keys()) {
                if (components == null || !components.exists(name)) {
                    if (fragmentComponents == null || !fragmentComponents.exists(name)) {
                        removeComponent(name);
                    }
                }
            }
        }

        // Add new components
        if (components != null) {
            for (name in components.keys()) {
                var newComponent = components.get(name);
                if (_components != null) {
                    var existing = _components.get(name);
                    if (existing != null) {
                        if (existing != newComponent) {
                            removeComponent(name);
                            component(name, newComponent);
                        }
                    } else {
                        component(name, newComponent);
                    }
                } else {
                    component(name, newComponent);
                }
            }
        }

        // Update mapping
        _components = components;

        return components;
    }

    /**
     * Components defined at the fragment level (not on individual entities).
     * These are separate from components added via `component()` or the components property.
     * Setting this property will add/remove/update components as needed.
     */
    public var fragmentComponents(default,set):ReadOnlyMap<String,Component> = null;
    function set_fragmentComponents(fragmentComponents:ReadOnlyMap<String,Component>):ReadOnlyMap<String,Component> {
        if (this.fragmentComponents == fragmentComponents) return fragmentComponents;

        // Remove older components
        if (this.fragmentComponents != null) {
            for (name in this.fragmentComponents.keys()) {
                if (fragmentComponents == null || !fragmentComponents.exists(name)) {
                    removeComponent(name);
                }
            }
        }

        // Add new components
        if (fragmentComponents != null) {
            for (name in fragmentComponents.keys()) {
                var newComponent = fragmentComponents.get(name);
                if (this.fragmentComponents != null) {
                    var existing = this.fragmentComponents.get(name);
                    if (existing != null) {
                        if (existing != newComponent) {
                            removeComponent(name);
                            component(name, newComponent);
                        }
                    } else {
                        component(name, newComponent);
                    }
                } else {
                    component(name, newComponent);
                }
            }
        }

        // Update mapping
        this.fragmentComponents = fragmentComponents;

        return fragmentComponents;
    }

    function isManagedComponent() {

    }

/// Timeline

    /**
     * Internal value used to hold timeline tracks created from `createTrack` events
     */
    static var _trackResult = new Value<TimelineTrack<TimelineKeyframe>>();

    /**
     * Internal value used to hold timeline keyframes created from `createKeyframe` events
     */
    static var _keyframeResult = new Value<TimelineKeyframe>();

    /**
     * Internal list used to keep track of used keyframes when updating a track,
     * then be able to remove the keyframes that are not used anymore
     */
    static var _usedKeyframes:Array<TimelineKeyframe> = [];

    /**
     * Create or update a timeline track for animating entity properties.
     * The track will be added to the fragment's timeline, creating it if needed.
     * 
     * @param entityType Optional entity type. If not provided, will be resolved from the entity ID.
     * @param track The track data containing entity ID, field name, and keyframes
     */
    public function putTrack(?entityType:String, track:TimelineTrackData):Void {

        //trace('put track: $track');

        var existingIndexes:Map<Int,Bool> = null;

        var existing = getTrack(track.entity, track.field);
        if (existing == null) {
            // Add track data
            if (tracks == null) {
                tracks = [];
            }
            tracks.push(track);
        }
        else {
            // Keep references of existing keyframes
            existingIndexes = new Map<Int,Bool>();
            for (keyframe in existing.keyframes) {
                existingIndexes.set(keyframe.index, true);
            }

            // Replace track data
            var indexOfTrack = tracks.indexOf(existing);
            tracks[indexOfTrack] = track;
        }

        // Retrieve entity instance
        var entityId = track.entity;
        var entity = get(entityId);

        // Update keyframes
        if (track.keyframes != null && track.keyframes.length > 0) {
            // Create timeline is not created already
            createTimelineIfNeeded();

            var field = track.field;
            var trackId = entityId + '#' + field;
            var trackOptions = track.options;

            if (entityType == null) {
                entityType = typeOfItem(track.entity);
            }
            if (entityType == null) {
                log.warning('Cannot update timeline track $trackId: failed to resolve entity type');
                return;
            }
            var trackItem = getItem(track.entity);
            var entityFieldType = trackItem != null && trackItem.type == entityType
                ? typeOfItemField(trackItem, field)
                : typeOfClassField(entityType, field);
            if (entityFieldType == null) {
                log.warning('Cannot update timeline track $trackId: failed to resolve info for $field of entity type $entityType');
                return;
            }

            // Create timeline track if not created yet
            var timelineTrack = timeline.get(trackId);
            if (timelineTrack == null) {
                if (entity == null) {
                    log.warning('Failed to create timeline track $trackId because there is no entity with id ${track.entity}');
                    return;
                }

                _trackResult.value = null;
                app.timelines.emitCreateTrack(entityFieldType, trackOptions, _trackResult);
                timelineTrack = _trackResult.value;
                if (timelineTrack == null) {
                    log.warning('Failed to create timeline track $trackId for $field of entity type $entityType');
                    return;
                }

                // When entity is destroyed, destroy track as well
                entity.onDestroy(timelineTrack, _ -> {
                    timelineTrack.destroy();
                });

                // Configure new track
                timelineTrack.id = trackId;
                app.timelines.emitBindTrack(entityFieldType, trackOptions, timelineTrack, entity, field);

                // Add track to timeline
                timeline.add(timelineTrack);
            }

            timelineTrack.loop = track.loop;

            // Add/update keyframes
            if (_usedKeyframes.length > 0) {
                for (i in 0..._usedKeyframes.length) {
                    _usedKeyframes.unsafeSet(i, null);
                }
                _usedKeyframes.setArrayLength(0);
            }
            var prevIndex:Int = -1;
            var isSorted = true;
            for (keyframe in track.keyframes) {
                var index = keyframe.index;

                if (index < prevIndex) {
                    isSorted = false;
                }
                prevIndex = index;

                var existing = timelineTrack.findKeyframeAtIndex(index);
                _keyframeResult.value = null;
                app.timelines.emitCreateKeyframe(entityFieldType, trackOptions, keyframe.value, index, EasingUtils.easingFromString(keyframe.easing), existing, _keyframeResult);
                var timelineKeyframe = _keyframeResult.value;

                if (timelineKeyframe != null) {
                    _usedKeyframes.push(timelineKeyframe);
                    if (existing != null) {
                        if (existing != timelineKeyframe) {
                            timelineTrack.remove(existing);
                            timelineTrack.add(timelineKeyframe);
                        }
                        else {
                            // Keeping the same keyframe, just changed its internal values!
                        }
                    }
                    else {
                        timelineTrack.add(timelineKeyframe);
                    }
                }
                else {
                    log.warning('Failed to create or update keyframe #$index of track $trackId for field $field of entity type $entityType');
                    return;
                }
            }

            // Check if some keyframes should be removed
            var toRemove:Array<TimelineKeyframe> = null;
            var timelineKeyframes = timelineTrack.keyframes;
            if (isSorted) {
                // When input keyframes array is properly sorted in ascending order, we can efficiently check keyframes
                // that should be kept and keyframes that should be removed
                var usedIndex = 0;
                for (i in 0...timelineKeyframes.length) {
                    var timelineKeyframe = timelineKeyframes[i];
                    if (_usedKeyframes[usedIndex] == timelineKeyframe) {
                        // Allright, this is a keyframe we want to keep
                        usedIndex++;
                    }
                    else {
                        // This keyframe is not used anymore, remove it
                        if (toRemove == null) {
                            toRemove = [];
                        }
                        toRemove.push(timelineKeyframe);
                    }
                }
            }
            else {
                // When input keyframes array is not sorted in ascending order,
                // we need to walk used keyframe array at each iteration!
                log.warning('Input keyframe array should be sorted by time in ascending order!');
                for (i in 0...timelineKeyframes.length) {
                    var timelineKeyframe = timelineKeyframes[i];
                    if (_usedKeyframes.indexOf(timelineKeyframe) == -1) {
                        // This keyframe is not used anymore, remove it
                        if (toRemove == null) {
                            toRemove = [];
                        }
                        toRemove.push(timelineKeyframe);
                    }
                }
            }

            // So, is there anything to remove?
            if (toRemove != null) {
                // Yes!
                for (timelineKeyframe in toRemove) {
                    timelineTrack.remove(timelineKeyframe);
                }
                toRemove = null;
            }

            // Cleanup used keyframes array
            if (_usedKeyframes.length > 0) {
                for (i in 0..._usedKeyframes.length) {
                    _usedKeyframes.unsafeSet(i, null);
                }
                _usedKeyframes.setArrayLength(0);
            }

            // Apply timeline track changes to entity
            timelineTrack.apply();
        }
        else if (timeline != null) {
            // No keyframe (anymore): nothing to play for that field
            var timelineTrack = timeline.get(entityId + '#' + track.field);
            if (timelineTrack != null) {
                timeline.remove(timelineTrack);
                timelineTrack.destroy();
            }
        }

    }

    function putTracksForItem(itemId:String):Void {

        if (tracks != null) {
            for (i in 0...tracks.length) {
                var track = tracks[i];
                if (track.entity == itemId) {
                    putTrack(track);
                }
            }
        }

    }

    /**
     * Get timeline track data for a specific entity field.
     * 
     * @param entity The entity ID
     * @param field The field name being animated
     * @return The track data, or null if not found
     */
    public function getTrack(entity:String, field:String):TimelineTrackData {

        if (tracks != null) {
            for (track in tracks) {
                if (track.entity == entity && track.field == field) {
                    return track;
                }
            }
        }

        return null;

    }

    /**
     * Remove a timeline track for a specific entity field.
     * 
     * @param entity The entity ID
     * @param field The field name being animated
     */
    public function removeTrack(entity:String, field:String):Void {

        if (tracks != null) {
            var index = -1;
            for (i in 0...tracks.length) {
                var track = tracks[i];
                if (track.entity == entity && track.field == field) {
                    index = i;
                    break;
                }
            }

            if (index != -1) {
                tracks.splice(index, 1);

                // Remove the actual timeline track
                if (timeline != null) {
                    var trackId = entity + '#' + field;
                    var timelineTrack = timeline.get(trackId);
                    if (timelineTrack != null) {
                        timeline.remove(timelineTrack);
                        timelineTrack.destroy();
                    }
                }
            }
        }

    }

    /**
     * Create the timeline instance if it doesn't exist yet.
     * Called automatically when tracks or labels are added.
     */
    public function createTimelineIfNeeded() {

        if (timeline == null) {
            timeline = new Timeline();
            timeline.fps = fps;
            timeline.autoUpdate = autoUpdateTimeline;
        }

    }

    /**
     * Create or update a timeline label at a specific position.
     * Labels can be used to mark important points in the animation.
     * 
     * @param index The timeline position (frame index)
     * @param name The label name
     */
    public function putLabel(index:Int, name:String):Void {

        // Create timeline is not created already
        createTimelineIfNeeded();

        // Update timeline with given label
        timeline.setLabel(index, name);

    }

    /**
     * Get the timeline position of a label by name.
     * 
     * @param name The label name
     * @return The frame index, or -1 if the label doesn't exist
     */
    public function indexOfLabel(name:String):Int {

        if (timeline != null) {
            return timeline.indexOfLabel(name);
        }

        return -1;

    }

    /**
     * Get the label name at a specific timeline position.
     * 
     * @param index The frame index
     * @return The label name, or null if no label exists at that position
     */
    public function labelAtIndex(index:Int):String {

        if (timeline != null) {
            return timeline.labelAtIndex(index);
        }

        return null;

    }

    /**
     * Remove a timeline label by name.
     * 
     * @param name The label name to remove
     */
    public function removeLabel(name:String):Void {

        if (timeline != null) {
            timeline.removeLabel(name);
        }

    }

    /**
     * Remove a timeline label at a specific position.
     * 
     * @param index The frame index where the label should be removed
     */
    public function removeLabelAtIndex(index:Int):Void {

        if (timeline != null) {
            timeline.removeLabelAtIndex(index);
        }

    }

    /**
     * Whether the timeline playback is paused.
     * Setting this to true stops all animations in the fragment.
     */
    public var paused(get, set):Bool;
    function get_paused():Bool {
        return timeline != null && timeline.paused;
    }
    function set_paused(paused:Bool):Bool {
        var prevPaused = timeline != null && timeline.paused;
        if (prevPaused != paused) {
            createTimelineIfNeeded();
            timeline.paused = paused;
        }
        return paused;
    }

    #if ceramic_fragment_float_events
    /**
     * Event emitted when floatA value changes.
     * Can be used for custom fragment behaviors.
     */
    @event function floatAChange(floatA:Float, prevFloatA:Float);

    /**
     * Event emitted when floatB value changes.
     * Can be used for custom fragment behaviors.
     */
    @event function floatBChange(floatB:Float, prevFloatB:Float);

    /**
     * Event emitted when floatC value changes.
     * Can be used for custom fragment behaviors.
     */
    @event function floatCChange(floatC:Float, prevFloatC:Float);

    /**
     * Event emitted when floatD value changes.
     * Can be used for custom fragment behaviors.
     */
    @event function floatDChange(floatD:Float, prevFloatD:Float);
    #end

    #if ceramic_fragment_location_event
    /**
     * Event for changing the current location/state of the fragment.
     * The behavior depends on how this event is handled by listeners.
     * Common uses include scene transitions or state changes.
     * 
     * @param location The new location identifier
     */
    @event public function location(location:String);
    #end

}
