package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;
import haxe.DynamicAccess;

/**
 * What a field of a type or of the levels is, as its schema says it:
 * what reading the value of an entity or of a level needs.
 */
@:structInit
class LevelsFieldInfo {

    public var name:String;

    /** `Int`, `Float`, `Bool`, `String`, `Text`, `Path`, `Color`, `Enum`, `Ref`, `Point` or `Tile`. */
    public var kind:String;

    /** The name the plugin gives the type of the field (`LevelFieldDef.type`). */
    public var typeName:String;

    public var isArray:Bool;

    /**
     * A field the class of the type gets from a class of Ceramic and does
     * not expose: an entity has it only when it gives it a value.
     */
    public var inherited:Bool = false;

    public var canBeNull:Bool;

    /** The values of the enum of an `Enum` field, or null. */
    public var enumValues:Array<String>;

    public var min:Null<Float>;

    public var max:Null<Float>;

    public var hasDefault:Bool;

    /** The default of the field: a color is a number. */
    public var defaultValue:Dynamic;

    /** Whether the entities of the type list this field in the table of contents. */
    public var toc:Bool;

    /** The id of the tileset of a `Tile` field, or null. */
    public var tileset:String;

    public var uid:Int;

}

/**
 * Where an entity is in a document: its own description and the ones of
 * what holds it.
 */
@:structInit
class LevelsEntityPlace {

    public var node:LevelsJsonObject;

    public var layer:LevelsJsonObject;

    public var level:LevelsJsonObject;

    public var world:LevelsJsonObject;

}

/**
 * What is known of a whole `.levels` document while the objects of the
 * plugin are built from it: the number given to each definition, the
 * definitions by their id, where each entity is.
 *
 * The objects are built straight from the document. Each one reads its
 * own part of it and asks this for what is said elsewhere: the number of
 * the tileset a layer names, the entity a field points to.
 *
 * The numbers (`uid`) are not in a `.levels` file, where definitions are
 * named by an id. They are given here, in the order of the document, and
 * a rule keeps the number its random draws start from (`seed`).
 */
@:allow(ceramic)
class LevelsReading {

    /** The version of LDtk the data is the one of: what `Levels.version` says. */
    static inline final LDTK_VERSION:String = '1.5.4';

    /** The color of an app of LDtk, kept for `Levels.bgColor`: a `.levels` file has none. */
    static inline final APP_BG_COLOR:String = '#40465B';

    static inline final DEFAULT_LEVEL_BG_COLOR:String = '#696A79';

    final doc:LevelsJsonObject;

    final levels:Levels;

/// Numbers

    var nextUid:Int = 1;

    final ruleSeeds = new Map<Int,Bool>();

    final givenRuleSeeds = new Map<Int,Bool>();

    final tilesetUids = new Map<String,Int>();

    final enumUids = new Map<String,Int>();

    final entityUids = new Map<String,Int>();

    final layerUids = new Map<String,Int>();

    final groupUids = new Map<String,Int>();

    /** The number of each field of a type (`type/name`) and of the levels (`/name`). */
    final fieldUids = new Map<String,Int>();

    final ruleUids = new haxe.ds.ObjectMap<LevelsJsonObject,Int>();

    final levelUids = new haxe.ds.ObjectMap<LevelsJsonObject,Int>();

/// The document by id

    final tilesetNodes = new Map<String,LevelsJsonObject>();

    final layerNodes = new Map<String,LevelsJsonObject>();

    /** The types an entity can be of, by name, and their names in the order of the file. */
    final typeNodes = new Map<String,LevelsJsonObject>();

    final typeNames:Array<String> = [];

    /** The enums by name (a list of values, or an object that holds them), and their names in the order of the file. */
    final enumNodes = new Map<String,Dynamic>();

    final enumNames:Array<String> = [];

    /** The fields of each type, by its name: the ones of the levels under an empty name. */
    final fieldInfos = new Map<String,Array<LevelsFieldInfo>>();

    final entityPlaces = new Map<String,LevelsEntityPlace>();

    /** The entities built so far, by their id. */
    final entities = new Map<String,LevelEntity>();

    var levelBgColor:String = DEFAULT_LEVEL_BG_COLOR;

    /** The cell the points of the fields of a level are counted in for the table of contents. */
    var defaultGridSize:Int = 16;

    function new(doc:LevelsJsonObject, levels:Levels) {

        this.doc = doc;
        this.levels = levels;

        if (!LevelsFormat.isLevels(doc)) fail('this is not a levels document (no "levels" version)');
        // A file written before the anchors were named so
        LevelsFormat.upgrade(doc);
        final version:Int = doc.get('levels');
        if (version > LevelsFormat.VERSION) fail('this file has version $version, this version of the plugin reads up to ${LevelsFormat.VERSION}');

        if (doc.exists('levelBgColor')) levelBgColor = doc.get('levelBgColor');
        if (doc.exists('defaultGridSize')) defaultGridSize = doc.get('defaultGridSize');

        final schema = object(doc.get('schema'));
        final schemaEnums = schema != null ? object(schema.get('enums')) : null;
        final schemaTypes = schema != null ? object(schema.get('types')) : null;
        final levelType:String = doc.get('levelType');
        var levelFields:LevelsJsonObject = null;
        if (schemaEnums != null) {
            for (name in schemaEnums.keys) {
                enumNames.push(name);
                enumNodes.set(name, schemaEnums.get(name));
            }
        }
        if (schemaTypes != null) {
            for (name in schemaTypes.keys) {
                final node:LevelsJsonObject = schemaTypes.get(name);
                if (name == levelType) {
                    levelFields = object(node.get('fields'));
                    continue;
                }
                if (object(node.get('editor')) == null) fail('type $name has no "editor": a type placed in a level needs at least a size');
                typeNames.push(name);
                typeNodes.set(name, node);
            }
        }

        #if plugin_schema
        // A type the file does not describe is one of the schema of the project: a class of the game marked `@schema`,
        // or a type of a `.schema` file. What the file would say of it is asked to the registry of the schema.
        final asked:Array<String> = [];
        if (levelType != null && schemaTypes != null && !schemaTypes.exists(levelType)) asked.push(levelType);
        else if (levelType != null && schemaTypes == null) asked.push(levelType);
        for (world in LevelsFormat.items(doc.get('worlds'))) {
            for (level in LevelsFormat.items(world.get('levels'))) {
                for (layer in LevelsFormat.items(level.get('layers'))) {
                    for (entity in LevelsFormat.items(layer.get('entities'))) {
                        final name:String = entity.get('type');
                        if (name != null && !typeNodes.exists(name) && asked.indexOf(name) == -1) asked.push(name);
                    }
                }
            }
        }
        // A type the file describes itself whose class extends a class of Ceramic (a visual): the fields it gets
        // from that class come with it, as they do for a type only the code describes
        for (name in typeNames) {
            final info = Schema.type(name);
            if (info == null) continue;
            final fromClass = object(nodeOf(info).get('fields'));
            if (fromClass == null) continue;
            final node = typeNodes.get(name);
            var own = object(node.get('fields'));
            for (fieldName in fromClass.keys) {
                final known = info.field(fieldName);
                if (known == null || known.owner == null || !StringTools.startsWith(known.owner, 'ceramic.')) continue;
                if (own != null && own.exists(fieldName)) continue;
                if (own == null) {
                    own = new LevelsJsonObject();
                    node.set('fields', own);
                }
                own.set(fieldName, fromClass.get(fieldName));
            }
        }
        for (name in asked) {
            final info = Schema.type(name);
            if (info == null) continue;
            final node = nodeOf(info);
            final fields = object(node.get('fields'));
            if (name == levelType) levelFields = fields;
            else {
                if (object(node.get('editor')) == null) fail('type $name of the schema of the project has no "editor": a type placed in a level needs at least a size');
                typeNames.push(name);
                typeNodes.set(name, node);
            }
            // The enums its fields are of come with it
            if (fields != null) {
                for (fieldName in fields.keys) {
                    var field = object(fields.get(fieldName));
                    if (field != null && field.get('type') == 'Array') field = object(field.get('of'));
                    final enumName:String = field != null && field.get('type') == 'Enum' ? field.get('enum') : null;
                    if (enumName == null || enumNodes.exists(enumName)) continue;
                    final values:Array<Dynamic> = [for (value in Schema.enumValues(enumName)) value];
                    enumNames.push(enumName);
                    enumNodes.set(enumName, values);
                }
            }
        }
        #end

        // Numbers first, in the order of the document: definitions name each other in any order
        for (layer in LevelsFormat.items(doc.get('layers'))) {
            for (group in LevelsFormat.items(layer.get('ruleGroups'))) {
                for (rule in LevelsFormat.items(group.get('rules'))) {
                    final seed:Dynamic = rule.get('seed');
                    if (seed is Int) ruleSeeds.set(seed, true);
                }
            }
        }
        for (item in LevelsFormat.items(doc.get('tilesets'))) {
            number('tileset', item, tilesetUids);
            tilesetNodes.set(item.get('id'), item);
        }
        for (name in enumNames) enumUids.set(name, newUid());
        final typeFieldUids = new Map<String,Array<Int>>();
        for (name in typeNames) {
            entityUids.set(name, newUid());
            final fields = object(typeNodes.get(name).get('fields'));
            typeFieldUids.set(name, fields != null ? [for (_ in fields.keys) newUid()] : []);
        }
        for (item in LevelsFormat.items(doc.get('layers'))) {
            number('layer', item, layerUids);
            layerNodes.set(item.get('id'), item);
            for (group in LevelsFormat.items(item.get('ruleGroups'))) groupUids.set(group.get('id'), newUid());
        }
        final levelFieldUids = levelFields != null ? [for (_ in levelFields.keys) newUid()] : [];
        for (layer in LevelsFormat.items(doc.get('layers'))) {
            for (group in LevelsFormat.items(layer.get('ruleGroups'))) {
                for (rule in LevelsFormat.items(group.get('rules'))) ruleUids.set(rule, ruleUid(rule));
            }
        }
        for (world in LevelsFormat.items(doc.get('worlds'))) {
            for (level in LevelsFormat.items(world.get('levels'))) {
                if (level.exists('file')) fail('level ${level.get('id')} is in a file of its own: give the document with its levels read');
                levelUids.set(level, newUid());
                for (layer in LevelsFormat.items(level.get('layers'))) {
                    for (entity in LevelsFormat.items(layer.get('entities'))) {
                        entityPlaces.set(entity.get('id'), { node: entity, layer: layer, level: level, world: world });
                    }
                }
            }
        }

        // What each field is: an enum is known by then
        for (name in typeNames) {
            fieldInfos.set(name, fieldsOf(object(typeNodes.get(name).get('fields')), name, typeFieldUids.get(name)));
        }
        fieldInfos.set('', fieldsOf(levelFields, null, levelFieldUids));
        for (name in typeNames) for (info in fieldInfos.get(name)) fieldUids.set(name + '/' + info.name, info.uid);
        for (info in fieldInfos.get('')) fieldUids.set('/' + info.name, info.uid);

    }

    function fail(message:String):Dynamic {

        throw 'levels: $message';

    }

    inline function object(value:Dynamic):LevelsJsonObject {

        return (value is LevelsJsonObject) ? (value : LevelsJsonObject) : null;

    }

    inline function list(value:Dynamic):Array<Dynamic> {

        return (value is Array) ? (value : Array<Dynamic>) : [];

    }

    function number(kind:String, item:LevelsJsonObject, into:Map<String,Int>):Void {

        final id:String = item.get('id');
        if (id == null) fail('a definition has no id ($kind ${item.get('name')})');
        if (into.exists(id)) fail('two definitions have the id $id ($kind)');
        into.set(id, newUid());

    }

    function newUid():Int {

        while (ruleSeeds.exists(nextUid)) nextUid++;
        return nextUid++;

    }

    /** The number of a rule: the one its random draws start from when it has one of its own, a new one otherwise. */
    function ruleUid(rule:LevelsJsonObject):Int {

        final seed:Dynamic = rule.get('seed');
        if ((seed is Int) && !givenRuleSeeds.exists(seed)) {
            givenRuleSeeds.set(seed, true);
            return seed;
        }
        final uid = newUid();
        givenRuleSeeds.set(uid, true);
        ruleSeeds.set(uid, true);
        return uid;

    }

    /** The number of what an id names, or -1 when the id is null. Fails when nothing has that id. */
    function uidOf(kind:String, uids:Map<String,Int>, id:Dynamic):Int {

        if (id == null) return -1;
        final uid:Null<Int> = uids.get(id);
        if (uid == null) fail('nothing has the id $id among the definitions ($kind)');
        return uid;

    }

    inline function tilesetUid(id:Dynamic):Int {

        return uidOf('tileset', tilesetUids, id);

    }

    /** The tileset an id names, or null. Fails when the id names nothing. */
    function tilesetOf(id:Dynamic):LevelTileset {

        if (id == null) return null;
        return levels._findTilesetDefWithUid(tilesetUid(id));

    }

/// Values of a description, with what they are when they are left out

    inline function int(node:LevelsJsonObject, key:String, fallback:Int):Int {

        return node.get(key) != null ? Std.int(node.get(key)) : fallback;

    }

    inline function float(node:LevelsJsonObject, key:String, fallback:Float):Float {

        return node.get(key) != null ? (node.get(key) : Float) : fallback;

    }

    inline function bool(node:LevelsJsonObject, key:String, fallback:Bool):Bool {

        return node.get(key) != null ? node.get(key) == true : fallback;

    }

    inline function text(node:LevelsJsonObject, key:String, fallback:String):String {

        return node.get(key) != null ? (node.get(key) : String) : fallback;

    }

    inline function ceilDiv(size:Int, cell:Int):Int {

        return cell > 0 ? Math.ceil(size / cell) : 0;

    }

    /** `"#RRGGBB"` or a number as a number, or null. */
    function colorToInt(color:Dynamic):Null<Int> {

        if (color is Int) return color;
        if (!(color is String)) return null;
        var text:String = color;
        if (StringTools.startsWith(text, '#')) text = text.substr(1);
        return Std.parseInt('0x' + text);

    }

    function intToColor(color:Int):String {

        return '#' + StringTools.hex(color & 0xFFFFFF, 6);

    }

/// Tilesets

    /** The images of each tileset of the document, read once (see `LevelsFormat.images`). */
    final tilesetImages = new haxe.ds.ObjectMap<LevelsJsonObject,Array<LevelsJsonObject>>();

    /** The images of a tileset, whether it lists them or has one at its root as a file of before. */
    function imagesOf(tileset:LevelsJsonObject):Array<LevelsJsonObject> {

        var images = tilesetImages.get(tileset);
        if (images == null) {
            images = LevelsFormat.images(tileset);
            tilesetImages.set(tileset, images);
        }
        return images;

    }

    /** Where a tile is in its image, in pixels. */
    function tileSourceX(tileset:LevelsJsonObject, tileId:Int):Int {

        final images = imagesOf(tileset);
        final index = LevelsFormat.imageIndexOfTile(images, tileId);
        if (index == -1) return 0;
        final image = images[index];
        final local = tileId - LevelsFormat.imageFirstId(image);
        final cols = LevelsFormat.imageCols(image, int(tileset, 'tileSize', 0));
        final cx = cols > 0 ? local - cols * Std.int(local / cols) : 0;
        return int(image, 'padding', 0) + cx * (int(tileset, 'tileSize', 0) + int(image, 'spacing', 0));

    }

    function tileSourceY(tileset:LevelsJsonObject, tileId:Int):Int {

        final images = imagesOf(tileset);
        final index = LevelsFormat.imageIndexOfTile(images, tileId);
        if (index == -1) return 0;
        final image = images[index];
        final local = tileId - LevelsFormat.imageFirstId(image);
        final cols = LevelsFormat.imageCols(image, int(tileset, 'tileSize', 0));
        final cy = cols > 0 ? Std.int(local / cols) : 0;
        return int(image, 'padding', 0) + cy * (int(tileset, 'tileSize', 0) + int(image, 'spacing', 0));

    }

    /**
     * A rectangle of a tileset, from the tile a schema writes (`tileset`, `image`, `x`, `y`, `w`, `h`),
     * or one with nothing when there is none. A rectangle that names no image is in the first one.
     */
    function rectangle(tile:LevelsJsonObject):LevelTilesetRectangle {

        final rect = new LevelTilesetRectangle();
        if (tile == null) return rect;
        rect.tileset = tilesetOf(tile.get('tileset'));
        rect.image = imageOf(rect.tileset, tile.get('image'));
        rect.x = tile.get('x');
        rect.y = tile.get('y');
        rect.w = tile.get('w');
        rect.h = tile.get('h');
        return rect;

    }

    /** The image of a tileset a rectangle is in: the one of that file, the first one when no file is said or known. */
    function imageOf(tileset:LevelTileset, file:Dynamic):LevelTilesetImage {

        if (tileset == null) return null;
        final named = (file is String) ? tileset.image(file) : null;
        return named != null ? named : (tileset.images.length > 0 ? tileset.images[0] : null);

    }

/// Enums

    /** The values of an enum of the schema, each one a name or an object with a `name`. */
    function enumEntries(name:String):Array<Dynamic> {

        final node:Dynamic = enumNodes.get(name);
        if (node == null) return [];
        return (node is Array) ? node : list((node : LevelsJsonObject).get('values'));

    }

    function enumValueNames(name:String):Array<String> {

        return [for (entry in enumEntries(name)) {
            final asObject = object(entry);
            asObject != null ? (asObject.get('name') : String) : (entry : String);
        }];

    }

/// Types of the schema of the project

    #if plugin_schema
    /**
     * A type of the schema of the project, as a levels file would
     * describe it: what the rest of the reading takes a type from. A field
     * of a kind the schema has no name for is left out.
     */
    static function nodeOf(info:SchemaTypeInfo):LevelsJsonObject {

        final node = new LevelsJsonObject();
        final editor = info.editor;
        if (editor != null) {
            final placed = new LevelsJsonObject();
            if (editor.width >= 0) placed.set('width', editor.width);
            if (editor.height >= 0) placed.set('height', editor.height);
            if (editor.anchorX != 0) placed.set('anchorX', editor.anchorX);
            if (editor.anchorY != 0) placed.set('anchorY', editor.anchorY);
            if (editor.color != null) placed.set('color', editor.color);
            if (editor.nineSlice != null) placed.set('nineSlice', ([for (value in editor.nineSlice) value] : Array<Dynamic>));
            if (editor.tileMode != null) placed.set('tileMode', editor.tileMode);
            if (editor.tileset != null) placed.set('tileset', editor.tileset);
            if (editor.tile != null) {
                final tile = new LevelsJsonObject();
                if (editor.tile.tileset != null) tile.set('tileset', editor.tile.tileset);
                if (editor.tile.image != null) tile.set('image', editor.tile.image);
                tile.set('x', editor.tile.x);
                tile.set('y', editor.tile.y);
                tile.set('w', editor.tile.width);
                tile.set('h', editor.tile.height);
                placed.set('tile', tile);
            }
            if (editor.icon != null) {
                final icon = new LevelsJsonObject();
                final parts:Array<Dynamic> = [for (name in editor.icon) new LevelsJsonObject().set('name', name)];
                icon.set('parts', parts);
                placed.set('icon', icon);
            }
            if (editor.tags != null) placed.set('tags', ([for (tag in editor.tags) tag] : Array<Dynamic>));
            if (editor.toc) placed.set('toc', true);
            node.set('editor', placed);
        }
        final fields = new LevelsJsonObject();
        for (field in info.fields) {
            final kind = field.kind.toString();
            if (kind == null) continue;
            // The fields of a class of Ceramic a type extends (a visual): a level places an entity itself, so where
            // it is and its size are not fields. The others are fields of its entities when the class exposes them,
            // and otherwise only for the entities that give them a value (`inherited`)
            final fromCeramic = field.owner != null && StringTools.startsWith(field.owner, 'ceramic.');
            if (fromCeramic && (field.name == 'x' || field.name == 'y' || field.name == 'width' || field.name == 'height' || field.name == 'depth')) continue;
            // (an asset is not something a level holds)
            if (field.kind == ASSET) continue;
            // (an entity is of a type of the schema: a field that holds an object of another class is not for a level)
            if (field.kind == REF && field.target != null && Schema.type(field.target) == null) continue;
            final item = new LevelsJsonObject();
            item.set('type', kind);
            if (fromCeramic && info.exposed.indexOf(field.name) == -1) item.set('inherited', true);
            switch field.kind {
                case ENUM: item.set('enum', field.target);
                case REF: if (field.target != null) item.set('to', field.target);
                case ROW: item.set('collection', field.target);
                case TABLE:
                    item.set('key', field.keyKind.toString());
                    if (field.valueKind == ENUM && field.valueField != null) {
                        // (values of an enum: said the way a list of them is)
                        final of = new LevelsJsonObject();
                        of.set('type', 'Enum');
                        of.set('enum', field.valueField.target);
                        item.set('of', of);
                    }
                    else item.set('of', field.valueKind.toString());
                default:
            }
            if (field.multiline) item.set('multiline', true);
            if (field.asset != null) item.set('asset', field.asset);
            if (field.tileset != null) item.set('tileset', field.tileset);
            if (field.min != null) item.set('min', field.min);
            if (field.max != null) item.set('max', field.max);
            var outer = item;
            if (field.isArray) {
                outer = new LevelsJsonObject();
                outer.set('type', 'Array');
                outer.set('of', item);
            }
            if (field.optional) outer.set('optional', true);
            if (field.hasDefault) outer.set('default', field.defaultValue);
            if (field.toc) outer.set('editor', new LevelsJsonObject().set('toc', true));
            fields.set(field.name, outer);
        }
        node.set('fields', fields);
        return node;

    }
    #end

/// Fields

    /** What the fields of a type are, in the order of the file. `owner` is the name of the type, null for the levels. */
    function fieldsOf(fields:LevelsJsonObject, owner:String, uids:Array<Int>):Array<LevelsFieldInfo> {

        final result:Array<LevelsFieldInfo> = [];
        if (fields == null) return result;
        var index = 0;
        for (name in fields.keys) {
            final outer:LevelsJsonObject = fields.get(name);
            final isArray = outer.get('type') == 'Array';
            var node:LevelsJsonObject = outer;
            if (isArray) {
                final of:Dynamic = outer.get('of');
                if (of is String) {
                    node = new LevelsJsonObject();
                    node.set('type', of);
                }
                else node = of;
            }
            final type:String = node.get('type');
            var kind = type;
            var typeName = 'Unknown';
            var enumValues:Array<String> = null;
            switch type {
                case 'Int': typeName = 'Int';
                case 'Float': typeName = 'Float';
                case 'Bool': typeName = 'Bool';
                case 'String':
                    if (node.get('multiline') == true) {
                        kind = 'Text';
                        typeName = 'Multilines';
                    }
                    else if (node.get('asset') != null) {
                        kind = 'Path';
                        typeName = 'FilePath';
                    }
                    else typeName = 'String';
                case 'Color': typeName = 'Color';
                case 'Enum':
                    final enumName:String = node.get('enum');
                    if (enumName != null && enumNodes.exists(enumName)) {
                        typeName = 'LocalEnum.' + enumName;
                        enumValues = enumValueNames(enumName);
                    }
                case 'Ref': typeName = 'EntityRef';
                case 'Point': typeName = 'Point';
                case 'Tile': typeName = 'Tile';
                // Values by key: the object the file writes, given as it is to what fills the object of the entity
                case 'Table': typeName = 'Table';
                default: fail('field $name has a type a level cannot hold ($type)');
            }
            var defaultValue:Dynamic = null;
            final hasDefault = outer.exists('default');
            if (hasDefault) {
                defaultValue = outer.get('default');
                if (type == 'Color' && (defaultValue is String)) defaultValue = colorToInt(defaultValue);
            }
            final editor = object(outer.get('editor'));
            result.push({
                name: name,
                kind: kind,
                typeName: isArray ? 'Array<$typeName>' : typeName,
                isArray: isArray,
                inherited: outer.get('inherited') == true,
                canBeNull: outer.get('optional') == true,
                enumValues: enumValues,
                min: node.get('min') != null ? (node.get('min') : Float) : null,
                max: node.get('max') != null ? (node.get('max') : Float) : null,
                hasDefault: hasDefault,
                defaultValue: defaultValue,
                toc: editor != null && editor.get('toc') == true,
                tileset: type == 'Tile' ? node.get('tileset') : null,
                uid: uids[index++]
            });
        }
        return result;

    }

    /**
     * The values of a field of an entity or of a level, one for a field
     * that holds one and one for each item of a list, as plain data: a
     * color is `"#RRGGBB"`, a point holds its cell and its pixels, a
     * reference says where its entity is, a tile is a rectangle of its
     * tileset. Null stands for no value. It is what the table of contents
     * holds, and what `LevelField` makes its value from.
     *
     * `entered` is what the entity or the level gives for its fields,
     * `grid` the size of the cell a point is in.
     */
    function plainValues(info:LevelsFieldInfo, entered:LevelsJsonObject, grid:Int):{ values:Array<Dynamic>, entered:Bool } {

        final has = entered != null && entered.exists(info.name);
        var raw:Array<Dynamic>;
        if (info.isArray) raw = has ? list(entered.get(info.name)) : [];
        else raw = [has ? entered.get(info.name) : null];

        final defaultValue:Dynamic = info.defaultValue;
        final canBeNull = info.canBeNull;
        final values:Array<Dynamic> = [];
        var given = false;
        for (item in raw) {
            if (item != null) given = true;
            var value:Dynamic = null;
            switch info.kind {
                case 'Int':
                    final number:Null<Int> = item != null ? Std.int(item) : (defaultValue is Int || defaultValue is Float ? Std.int(defaultValue) : (canBeNull ? null : 0));
                    if (number != null) {
                        var clamped:Int = number;
                        if (info.min != null && clamped < Math.round(info.min)) clamped = Math.round(info.min);
                        if (info.max != null && clamped > Math.round(info.max)) clamped = Math.round(info.max);
                        value = clamped;
                    }
                case 'Float':
                    final number:Null<Float> = item != null ? (item : Float) : (defaultValue is Int || defaultValue is Float ? (defaultValue : Float) : (canBeNull ? null : 0.0));
                    if (number != null) {
                        var clamped:Float = number;
                        if (info.min != null && clamped < info.min) clamped = info.min;
                        if (info.max != null && clamped > info.max) clamped = info.max;
                        value = clamped;
                    }
                case 'Bool':
                    value = item != null ? item : (defaultValue is Bool ? defaultValue : (canBeNull ? null : false));
                case 'Color':
                    final color:Null<Int> = item != null ? colorToInt(item) : (defaultValue is Int ? (defaultValue : Int) : (canBeNull ? null : 0));
                    value = color == null ? null : intToColor(color);
                case 'String', 'Text':
                    value = item != null ? item : (defaultValue is String ? defaultValue : (canBeNull ? null : ''));
                case 'Path':
                    value = item;
                case 'Table':
                    final table = object(item);
                    value = table != null ? LevelsJson.toDynamic(table) : null;
                case 'Point':
                    // A point of a file is in pixels: its cell is told too. (`"cx,cy"` is a point told by its cell alone)
                    final point = object(item);
                    if (point != null) {
                        final plain:DynamicAccess<Dynamic> = {};
                        plain.set('cx', Std.int((point.get('x') : Float) / grid));
                        plain.set('cy', Std.int((point.get('y') : Float) / grid));
                        plain.set('x', point.get('x'));
                        plain.set('y', point.get('y'));
                        value = plain;
                    }
                    else if (item is String) {
                        final parts = (item : String).split(',');
                        final plain:DynamicAccess<Dynamic> = {};
                        plain.set('cx', Std.parseInt(parts[0]));
                        plain.set('cy', Std.parseInt(parts[1]));
                        value = plain;
                    }
                case 'Enum':
                    if (item != null) value = item;
                    else if ((defaultValue is String) && info.enumValues != null && info.enumValues.indexOf(defaultValue) != -1) value = defaultValue;
                case 'Ref':
                    if (item != null) {
                        final place = entityPlaces.get(item);
                        final plain:DynamicAccess<Dynamic> = {};
                        plain.set('entityId', item);
                        plain.set('layerId', place != null ? place.layer.get('id') : '?');
                        plain.set('levelId', place != null ? place.level.get('id') : '?');
                        plain.set('worldId', place != null ? place.world.get('id') : '?');
                        value = plain;
                    }
                case 'Tile':
                    value = plainTile(item, defaultValue, info);
                default:
                    value = item;
            }
            values.push(value);
        }
        return { values: values, entered: given };

    }

    /**
     * The rectangle of a tile as plain data: from the object an entity or a
     * level gives, or from `"x,y,w,h"`, which is also how a default is told.
     * An object may say which image of the tileset it is in (`image`).
     */
    function plainTile(item:Dynamic, defaultValue:Dynamic, info:LevelsFieldInfo):Dynamic {

        var parts:Array<String> = null;
        final tile = object(item);
        if (tile != null) parts = [for (key in ['x', 'y', 'w', 'h']) Std.string(tile.get(key))];
        else {
            final raw:Dynamic = item != null ? item : defaultValue;
            if (!(raw is String)) return null;
            parts = (raw : String).split(',');
            if (parts.length != 4) return null;
        }
        final x = Std.parseInt(parts[0]);
        final y = Std.parseInt(parts[1]);
        final w = Std.parseInt(parts[2]);
        final h = Std.parseInt(parts[3]);
        final plain:DynamicAccess<Dynamic> = {};
        plain.set('tilesetUid', info.tileset != null ? (tilesetUid(info.tileset) : Dynamic) : null);
        if (tile != null && (tile.get('image') is String)) plain.set('image', tile.get('image'));
        plain.set('x', x);
        plain.set('y', y);
        plain.set('w', w);
        plain.set('h', h);
        return plain;

    }

    /** The value a field of the plugin holds, from its plain data. `kind` is the one of the field. */
    function fieldValue(plain:Dynamic, info:LevelsFieldInfo):Any {

        if (plain == null) return null;
        switch info.kind {
            case 'Int':
                return Std.int(plain);
            case 'Color':
                return Color.fromString(plain);
            case 'Point':
                if (Reflect.hasField(plain, 'x') && Reflect.hasField(plain, 'y')) {
                    return new Point(Reflect.field(plain, 'x'), Reflect.field(plain, 'y'));
                }
                return new Point(Std.int(Reflect.field(plain, 'cx')), Std.int(Reflect.field(plain, 'cy')));
            case 'Tile':
                final rect = new LevelTilesetRectangle();
                final uid:Dynamic = Reflect.field(plain, 'tilesetUid');
                rect.tileset = levels._findTilesetDefWithUid(uid != null ? Std.int(uid) : 0);
                rect.image = imageOf(rect.tileset, Reflect.field(plain, 'image'));
                rect.x = Reflect.field(plain, 'x');
                rect.y = Reflect.field(plain, 'y');
                rect.w = Reflect.field(plain, 'w');
                rect.h = Reflect.field(plain, 'h');
                return rect;
            case 'Ref':
                return entity(Reflect.field(plain, 'entityId'));
            default:
                return plain;
        }

    }

/// Entities

    /**
     * The entity of an id, built when it is asked for the first time: a
     * field can point to an entity of a layer that is not built yet. Null
     * when no entity of the document has that id.
     */
    function entity(id:String):LevelEntity {

        if (id == null) return null;
        final built = entities.get(id);
        if (built != null) return built;
        final place = entityPlaces.get(id);
        if (place == null) return null;
        return new LevelEntity(levels, place, this);

    }

}
