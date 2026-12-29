package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;

/**
 * The format of `.levels` files, and its conversion from and to the JSON
 * of the LDtk editor.
 *
 * A `.levels` file holds what someone entered and nothing that can be
 * computed again: no auto tiles, none of the `__` keys of LDtk, no value
 * equal to its default. Definitions (layers, tilesets, enums, types of
 * entity, groups of rules) are named by a generated id that never changes,
 * with their name beside it, instead of the numbers LDtk takes from a
 * counter. Levels and entities keep the `iid` LDtk gave them. A rule keeps
 * its number, as `seed`: its random draws start from it, so an exported
 * rule gets it back as its uid and every other uid is numbered around.
 *
 * A tileset is a family of images that have the same size of tile: its
 * `images` list them, each with its file (`image`), its size in pixels
 * (`pxWid`, `pxHei`), its `spacing` and `padding`, and the number of its
 * first tile (`firstId`). A tile is one number in its tileset, wherever it
 * is written (a tile put down by hand, a tile of a rule, a tile that has
 * data or tags): the image whose `firstId` is the closest below it, and
 * the tile of that image counted from there. An editor gives an image the
 * next range of `IMAGE_RANGE` numbers, and the first image starts at 0.
 * A rectangle of pixels (the tile of a type of entity, of a value, of a
 * field of type Tile) says which image it is in: `image` beside `tileset`,
 * the file of the image. Without it, it is in the first one.
 *
 * A layer draws with one tileset. LDtk has one image for a tileset: an
 * export gives it a tileset for each image, and leaves out what a layer
 * draws with another image than its main one (see `withOneImagePerTileset`).
 *
 * Files written before a tileset had several images (version 1) are still
 * read: a tileset with its `image` at its root is a tileset of one image
 * that starts at 0 (see `images`), and a tile, a group of rules or a layer
 * of a level may name another tileset than the one of its layer (`tileset`
 * beside `t`, beside the `name` of the group, or in the layer of the
 * level). `withoutNamedTilesets` writes such a document as it is written
 * now: the tilesets a layer mixed become one tileset of several images,
 * and nothing but a layer names a tileset anymore.
 *
 * It keeps of LDtk what the runtime reads or what the Ceramic editor has
 * a use for, under shorter names (see `Kinds`). The settings of the LDtk
 * app are not kept: an export gives them the default of LDtk. The cells
 * of an IntGrid layer that is made from another one (`source`) are not
 * kept either: an export cuts them again from the cells of that layer.
 *
 * An IntGrid layer says how an editor shows its cells: `display` while it
 * is the layer being edited and `inactiveDisplay` while another one is,
 * each a list among `Fill`, `Hatch` and `Outline` (see `LAYER_DISPLAYS`).
 * A layer that says nothing is filled while it is edited and not shown
 * otherwise. LDtk has no such thing: an export writes the two keys as they
 * are, LDtk ignores them, and an import reads them back.
 *
 * A tileset gives a collision shape to its tiles: `collisions`, an object
 * with a key for each shape that has tiles and the list of these tiles
 * (`"TopHalf": [14, 15]`). A shape is one rectangle in the tile, written
 * by its name when it has one (see `COLLISIONS`) and as
 * `"Rect(left,top,width,height)"` otherwise, in 64ths of the tile whatever
 * its size: `"Rect(8,24,48,32)": [20]`. A layer that
 * says `"collides": true` collides: each tile it draws with the shape its
 * tileset gives it, and an IntGrid layer that has no rule with its cells,
 * whose values are then the shapes themselves (1 is `Full`, 2 is `Free`,
 * the place of the shape in `COLLISIONS`). LDtk has no such thing: an
 * export writes the two keys as they are, the shapes of a tileset of
 * several images shared between the tilesets its images become, LDtk
 * ignores them, and an import reads them back.
 *
 * This class is pure: it reads and gives trees (see `LevelsJson`) and never
 * touches a file. The auto tiles of an exported file are left empty: the
 * rule engine fills them (see `LevelsExport` in the runtime of the plugin).
 */
class LevelsFormat {

    /**
     * The version written in the `levels` key of a file: 2 since a tileset
     * has a list of images. A file of version 1 is still read (see
     * `withoutNamedTilesets`).
     */
    public static inline final VERSION = 2;

    /** The version of the JSON of LDtk an export writes. */
    public static inline final LDTK_VERSION = '1.5.4';

    /** The versions of LDtk a project is converted from: those that start with this. */
    public static inline final LDTK_SERIES = '1.5';

    /** The ways an editor draws the cells of an IntGrid layer, in the order its `display` and `inactiveDisplay` list them. */
    public static final LAYER_DISPLAYS:Array<String> = ['Fill', 'Hatch', 'Outline'];

    /** What the `display` of a layer is when the layer does not say: filled while it is the layer being edited. */
    public static final DEFAULT_LAYER_DISPLAY:Array<String> = ['Fill'];

    /**
     * The collision shapes that have a name, as the keys of the `collisions` of a tileset
     * name them, in the order `ceramic.TileCollision` declares them: the place of a shape
     * in this list is the value of a cell of an IntGrid layer that collides. A tile that
     * is in no key has the first one, `None`, which is never written. Any other rectangle
     * is written `Rect(left,top,width,height)` (see `collisionOfRect`).
     */
    public static final COLLISIONS:Array<String> = [
        'None', 'Full', 'Free', 'TopHalf', 'BottomHalf', 'LeftHalf', 'RightHalf', 'MiddleRow', 'MiddleColumn',
        'TopLeft', 'TopCenter', 'TopRight', 'LeftCenter', 'Center', 'RightCenter', 'BottomLeft', 'BottomCenter', 'BottomRight',
        'TopThin', 'BottomThin', 'LeftThin', 'RightThin', 'TopWide', 'BottomWide', 'LeftWide', 'RightWide'
    ];

    /** A tile is this many units wide and high for the rectangle of a collision shape. */
    public static inline final COLLISION_UNITS = 64;

    /**
     * The rectangle of each shape of `COLLISIONS`: left, top, width and height in 64ths
     * of a tile, one shape after the other. `None` and `Free` have none.
     */
    static final COLLISION_RECTS:Array<Int> = [
        0, 0, 0, 0, // None
        0, 0, 64, 64, // Full
        0, 0, 0, 0, // Free
        0, 0, 64, 32, // TopHalf
        0, 32, 64, 32, // BottomHalf
        0, 0, 32, 64, // LeftHalf
        32, 0, 32, 64, // RightHalf
        0, 16, 64, 32, // MiddleRow
        16, 0, 32, 64, // MiddleColumn
        0, 0, 32, 32, // TopLeft
        16, 0, 32, 32, // TopCenter
        32, 0, 32, 32, // TopRight
        0, 16, 32, 32, // LeftCenter
        16, 16, 32, 32, // Center
        32, 16, 32, 32, // RightCenter
        0, 32, 32, 32, // BottomLeft
        16, 32, 32, 32, // BottomCenter
        32, 32, 32, 32, // BottomRight
        0, 0, 64, 16, // TopThin
        0, 48, 64, 16, // BottomThin
        0, 0, 16, 64, // LeftThin
        48, 0, 16, 64, // RightThin
        0, 0, 64, 48, // TopWide
        0, 16, 64, 48, // BottomWide
        0, 0, 48, 64, // LeftWide
        16, 0, 48, 64 // RightWide
    ];

    /** The color of a type of entity that says none: the one LDtk gives a new type. */
    public static inline final DEFAULT_ENTITY_COLOR = '#94D9B3';

    /** How much a type of entity fills its entities when it does not say: a veil of its color. */
    public static inline final BACKGROUND_OPACITY:Float = 0.22;

    /** How much a type of entity that can be resized fills its entities when it does not say: not at all. */
    public static inline final ZONE_OPACITY:Float = 0;

    /**
     * How the entities of a type are drawn, from the `editor` of the type: the line around
     * them (`border`: `thin`, `double`, `thick`, `dashed` or `none`) and how much it shows
     * (`borderOpacity`), whether they are filled with the dark ink and not with the color of
     * the type (`dark`), and how much they are filled (`backgroundOpacity`, 0 for no
     * background).
     *
     * What a type leaves out is what its nature gives: a type that can be resized or that
     * has an image has a thin line, another one has none; a type that can be resized is not
     * filled, another one has a veil of `BACKGROUND_OPACITY`, and a dark background is full.
     *
     * Files written before are read too. `background` was `none`, `veil`, `fill` or `dark`
     * (nothing, `BACKGROUND_OPACITY`, full, dark and full). Before that the `background` of
     * the icon said the whole look of a type that could not be resized and had no image: it
     * is read when the type has none of `shape`, `border`, `borderOpacity`, `background`
     * and `backgroundOpacity`.
     */
    public static function entityLook(editor:LevelsJsonObject):{border:String, borderOpacity:Float, dark:Bool, backgroundOpacity:Float} {

        final sizes:LevelsJsonObject = editor.get('resizable') is LevelsJsonObject ? editor.get('resizable') : null;
        final sized = sizes != null && (sizes.get('x') == true || sizes.get('y') == true);
        final pictured = editor.get('tile') != null;
        var border:String = editor.get('border');
        var background:String = editor.get('background');
        var says = false;
        for (key in ['shape', 'border', 'borderOpacity', 'background', 'backgroundOpacity']) if (editor.exists(key)) says = true;
        if (!says && !sized && !pictured && editor.get('icon') is LevelsJsonObject) {
            final former:String = (editor.get('icon') : LevelsJsonObject).get('background');
            switch former {
                case 'none': background = 'none';
                case 'fill' | 'round': background = 'fill';
                case 'ring': background = 'fill'; border = 'double';
                case 'dark' | 'dark-round': background = 'dark'; border = 'thin';
                case 'dark-thick': background = 'dark'; border = 'thick';
                case 'dashed': background = 'none'; border = 'dashed';
                case _:
            }
        }
        if (border == null) border = sized || pictured ? 'thin' : 'none';
        final dark = background == 'dark';
        var opacity:Float = switch background {
            case 'none': 0;
            case 'fill' | 'dark': 1;
            case 'veil': BACKGROUND_OPACITY;
            case _: sized ? ZONE_OPACITY : BACKGROUND_OPACITY;
        }
        if (editor.exists('backgroundOpacity')) opacity = editor.get('backgroundOpacity');
        final line:Float = editor.exists('borderOpacity') ? editor.get('borderOpacity') : 1;
        return { border: border, borderOpacity: line, dark: dark, backgroundOpacity: opacity };

    }

    /** Whether a parsed document is a `.levels` file of this format. */
    public static function isLevels(doc:Dynamic):Bool {

        return (doc is LevelsJsonObject) && ((doc : LevelsJsonObject).get('levels') is Int);

    }

/// From LDtk

    /**
     * Converts the JSON of an LDtk project to a `.levels` document.
     * `newId` gives the id of a definition that has none yet: a random one
     * when it is not given. `externalLevel` reads the file of a level that
     * LDtk saved apart (`externalRelPath`, relative to the project).
     *
     * LDtk lets a level draw a layer with another tileset than the one of
     * the layer. Tiles put down by hand are kept: the two tilesets become
     * one (see `withoutNamedTilesets`). The tiles of rules are then drawn
     * with the tileset of the layer, and `leftOut` receives a line for it.
     */
    public static function fromLdtk(ldtk:LevelsJsonObject, ?newId:Void->String, ?externalLevel:(relPath:String)->LevelsJsonObject, ?leftOut:Array<String>):LevelsJsonObject {

        return new Importer(newId != null ? newId : randomId, externalLevel, leftOut).run(ldtk);

    }

/// To LDtk

    /**
     * Converts a `.levels` document to the JSON of an LDtk project, with
     * its derived values computed again and its auto tiles left empty.
     *
     * A tileset of LDtk has one image, and a layer draws with one tileset:
     * a tileset of several images becomes several tilesets, and what a
     * layer draws with another image than its main one is left out (see
     * `withOneImagePerTileset`).
     */
    public static function toLdtk(doc:LevelsJsonObject):LevelsJsonObject {

        return new Exporter().run(doc);

    }

    /**
     * The same document as LDtk can hold it, which is what an export to
     * LDtk is made from: every tileset has one image, written at its root,
     * and every layer draws with one tileset.
     *
     * A tileset of several images becomes one tileset for each image. The
     * first keeps the id of the tileset, the others get an id made from it
     * and from the name of their file, and all are named after the tileset
     * and their file (`world_water`). The numbers of tiles go back to the
     * ones of the image, in the levels, in the rules and in what the
     * tileset says of its tiles (`customData`, `tags`).
     *
     * A layer then draws with the image most of its tiles and of the tiles
     * of its rules are in. What it draws with another image is left out,
     * LDtk has no place for it: tiles put down by hand, and rules, with the
     * groups that have no rule left. So is, in a file written before a
     * tileset had several images, a tile or a group of rules that names
     * another tileset than the one of its layer. A rectangle of pixels
     * names the tileset of its image. The value of a field of type Tile
     * that is not in the first image of the tileset of its field is left
     * out too.
     *
     * The document given is not changed. It is returned as it is when
     * every tileset already has its image at its root and nothing names
     * another tileset. `leftOut` receives a line for each thing that was
     * left out, to tell the person who exports.
     */
    public static function withOneImagePerTileset(doc:LevelsJsonObject, ?leftOut:Array<String>):LevelsJsonObject {

        return new ImageSplit(leftOut).run(doc);

    }

/// Images of a tileset

    /**
     * How many numbers an editor gives the tiles of an image: an image
     * added to a tileset starts at the next multiple of it that is free,
     * and an image with more tiles takes as many ranges as it needs.
     */
    public static inline final IMAGE_RANGE = 10000;

    /**
     * The images of a tileset, in the order of the file: each one with
     * `image`, `firstId`, `pxWid`, `pxHei` and, when they are not zero,
     * `spacing` and `padding`.
     *
     * A tileset written before it had a list (`image`, `pxWid`, `pxHei`,
     * `spacing` and `padding` at its root) gives one image that starts at
     * 0, made for the occasion: the tileset is not changed.
     */
    public static function images(tileset:LevelsJsonObject):Array<LevelsJsonObject> {

        if (tileset.exists('images')) return items(tileset.get('images'));
        if (!tileset.exists('image') && !tileset.exists('pxWid') && !tileset.exists('pxHei')) return [];
        final image = new LevelsJsonObject();
        image.set('image', tileset.get('image'));
        image.set('firstId', 0);
        for (key in IMAGE_KEYS) if (tileset.exists(key)) image.set(key, tileset.get(key));
        return [image.inline_()];

    }

    /** What an image says beside its file and its first number. */
    static final IMAGE_KEYS = ['pxWid', 'pxHei', 'spacing', 'padding'];

    static inline function intOf(object:LevelsJsonObject, key:String):Int {

        final value:Dynamic = object.get(key);
        return (value is Int) || (value is Float) ? Std.int(value) : 0;

    }

    /** The number of the first tile of an image. */
    public static inline function imageFirstId(image:LevelsJsonObject):Int {

        return intOf(image, 'firstId');

    }

    /** How many tiles an image has in a row, for tiles of a size. An image without a file has none. */
    public static function imageCols(image:LevelsJsonObject, tileSize:Int):Int {

        if (image.get('image') == null) return 0;
        final step = tileSize + intOf(image, 'spacing');
        return step > 0 ? Math.ceil((intOf(image, 'pxWid') - intOf(image, 'padding') * 2) / step) : 0;

    }

    /** How many rows of tiles an image has. */
    public static function imageRows(image:LevelsJsonObject, tileSize:Int):Int {

        if (image.get('image') == null) return 0;
        final step = tileSize + intOf(image, 'spacing');
        return step > 0 ? Math.ceil((intOf(image, 'pxHei') - intOf(image, 'padding') * 2) / step) : 0;

    }

    /** How many tiles an image has. */
    public static function imageTileCount(image:LevelsJsonObject, tileSize:Int):Int {

        return imageCols(image, tileSize) * imageRows(image, tileSize);

    }

    /**
     * Which of the images of a tileset a tile is in: the one whose first
     * number is the closest below the number of the tile. -1 when there is
     * none.
     */
    public static function imageIndexOfTile(images:Array<LevelsJsonObject>, tile:Int):Int {

        var found = -1;
        var foundFirst = 0;
        for (i in 0...images.length) {
            final first = imageFirstId(images[i]);
            if (first <= tile && (found == -1 || first > foundFirst)) {
                found = i;
                foundFirst = first;
            }
        }
        return found;

    }

    /** Which of the images of a tileset has that file. -1 when there is none. */
    public static function imageIndexOfFile(images:Array<LevelsJsonObject>, file:String):Int {

        for (i in 0...images.length) {
            if (images[i].get('image') == file) return i;
        }
        return -1;

    }

    /**
     * The first number an image added to a tileset gets: the first range
     * of `IMAGE_RANGE` numbers after every image the tileset has, 0 when it
     * has none.
     */
    public static function nextFirstId(tileset:LevelsJsonObject):Int {

        final tileSize = intOf(tileset, 'tileSize');
        var next = 0;
        for (image in images(tileset)) {
            final count = imageTileCount(image, tileSize);
            final end = imageFirstId(image) + (count > 0 ? count : 1);
            final after = Math.ceil(end / IMAGE_RANGE) * IMAGE_RANGE;
            if (after > next) next = after;
        }
        return next;

    }

    /**
     * Gives every tileset of a document its list of `images`, in place: a
     * tileset written before it had one gets a list of one image that
     * starts at 0, and loses the keys that are now said by the image. A
     * tileset that has its list is not changed.
     */
    public static function toImages(doc:LevelsJsonObject):LevelsJsonObject {

        for (tileset in items(doc.get('tilesets'))) {
            if (tileset.exists('images')) continue;
            final list:Array<Dynamic> = [for (image in images(tileset)) image];
            final keys = tileset.keys.copy();
            final values = [for (key in keys) tileset.get(key)];
            for (key in keys) tileset.remove(key);
            // Its id and its name, the size of its tiles, its images, then what it says of its tiles
            for (i in 0...keys.length) {
                if (keys[i] == 'id' || keys[i] == 'name') tileset.set(keys[i], values[i]);
            }
            final size = keys.indexOf('tileSize');
            if (size != -1) tileset.set('tileSize', values[size]);
            tileset.set('images', list);
            for (i in 0...keys.length) {
                if (keys[i] == 'image' || IMAGE_KEYS.indexOf(keys[i]) != -1) continue;
                if (!tileset.exists(keys[i])) tileset.set(keys[i], values[i]);
            }
        }
        return doc;

    }

    /**
     * The rectangle of a collision shape as a key of `collisions` writes it: left, top,
     * width and height in 64ths of a tile (see `COLLISION_UNITS`). `"TopHalf"` and
     * `"Rect(0,0,64,32)"` both give `[0, 0, 64, 32]`. Null for `None`, for `Free`, and
     * for a text that is not a shape: a name that is not known, or a `Rect(...)` that is
     * not four whole numbers, that has no width or no height, or that goes out of the tile.
     */
    public static function collisionRect(shape:String):Null<Array<Int>> {

        if (shape == null) return null;
        final index = COLLISIONS.indexOf(shape);
        if (index != -1) {
            final at = index * 4;
            if (COLLISION_RECTS[at + 2] == 0) return null;
            return [COLLISION_RECTS[at], COLLISION_RECTS[at + 1], COLLISION_RECTS[at + 2], COLLISION_RECTS[at + 3]];
        }
        if (shape.length < 13 || shape.substr(0, 5) != 'Rect(' || shape.charAt(shape.length - 1) != ')') return null;
        final parts = shape.substring(5, shape.length - 1).split(',');
        if (parts.length != 4) return null;
        final rect:Array<Int> = [];
        for (part in parts) {
            final text = StringTools.trim(part);
            if (text.length == 0 || text.length > 2) return null;
            var value = 0;
            for (i in 0...text.length) {
                final code = StringTools.fastCodeAt(text, i);
                if (code < '0'.code || code > '9'.code) return null;
                value = value * 10 + (code - '0'.code);
            }
            rect.push(value);
        }
        if (rect[2] < 1 || rect[3] < 1 || rect[0] + rect[2] > COLLISION_UNITS || rect[1] + rect[3] > COLLISION_UNITS) return null;
        return rect;

    }

    /**
     * The key of `collisions` for a rectangle given in 64ths of a tile: the name of the
     * shape that is this rectangle when there is one (`"TopHalf"` for 0, 0, 64, 32),
     * `"Rect(left,top,width,height)"` otherwise. Null when the rectangle has no width or
     * no height, or goes out of the tile.
     */
    public static function collisionOfRect(left:Int, top:Int, width:Int, height:Int):Null<String> {

        if (left < 0 || top < 0 || width < 1 || height < 1 || left + width > COLLISION_UNITS || top + height > COLLISION_UNITS) return null;
        for (index in 0...COLLISIONS.length) {
            final at = index * 4;
            if (COLLISION_RECTS[at] == left && COLLISION_RECTS[at + 1] == top && COLLISION_RECTS[at + 2] == width && COLLISION_RECTS[at + 3] == height) {
                return COLLISIONS[index];
            }
        }
        return 'Rect($left,$top,$width,$height)';

    }

    /** Whether a text is a collision shape: a name of `COLLISIONS`, or a `Rect(...)` that is in the tile. */
    public static function isCollision(shape:String):Bool {

        return shape != null && (COLLISIONS.indexOf(shape) != -1 || collisionRect(shape) != null);

    }

    /**
     * A collision shape as a file writes it: a `Rect(...)` that is the rectangle of a
     * named shape becomes this name (`"Rect(0,0,64,32)"` gives `"TopHalf"`), and any
     * other one is written without spaces. Null when the text is not a shape (see
     * `collisionRect`).
     */
    public static function normalizedCollision(shape:String):Null<String> {

        if (shape == null) return null;
        if (COLLISIONS.indexOf(shape) != -1) return shape;
        final rect = collisionRect(shape);
        return rect != null ? collisionOfRect(rect[0], rect[1], rect[2], rect[3]) : null;

    }

    /** A key of `collisions` as the functions below give it: normalized, or as it is when it is not a shape. */
    static function collisionKey(name:String):String {

        final normalized = normalizedCollision(name);
        return normalized != null ? normalized : name;

    }

    /**
     * The collision shape a tileset gives a tile, or null when it gives it none: a name
     * of `COLLISIONS` or a `Rect(...)`, normalized (see `normalizedCollision`). A key
     * that is not a shape is given as it is.
     */
    public static function collisionOfTile(tileset:LevelsJsonObject, tile:Int):Null<String> {

        if (!(tileset.get('collisions') is LevelsJsonObject)) return null;
        final shapes:LevelsJsonObject = tileset.get('collisions');
        for (name in shapes.keys) {
            if (!(shapes.get(name) is Array)) continue;
            final tiles:Array<Dynamic> = shapes.get(name);
            for (held in tiles) if (Std.int(held) == tile) return collisionKey(name);
        }
        return null;

    }

    /**
     * Gives a tile of a tileset its collision shape: a name of `COLLISIONS`, or a
     * `Rect(...)` (see `collisionOfRect`). Null or `None` takes its shape away. The
     * `collisions` of the tileset are then written as `withCollisions` writes them.
     */
    public static function setCollisionOfTile(tileset:LevelsJsonObject, tile:Int, shape:Null<String>):Void {

        final byTile = collisionsByTile(tileset);
        if (shape == null || shape == COLLISIONS[0]) byTile.remove(tile);
        else byTile.set(tile, shape);
        withCollisions(tileset, byTile);

    }

    /**
     * The collision shape of each tile of a tileset that has one: a name of `COLLISIONS`
     * or a `Rect(...)`, normalized (see `normalizedCollision`). A key that is not a shape
     * is given as it is.
     */
    public static function collisionsByTile(tileset:LevelsJsonObject):Map<Int,String> {

        final result = new Map<Int,String>();
        if (!(tileset.get('collisions') is LevelsJsonObject)) return result;
        final shapes:LevelsJsonObject = tileset.get('collisions');
        for (name in shapes.keys) {
            if (!(shapes.get(name) is Array)) continue;
            final tiles:Array<Dynamic> = shapes.get(name);
            final key = collisionKey(name);
            for (held in tiles) if (!result.exists(Std.int(held))) result.set(Std.int(held), key);
        }
        return result;

    }

    /**
     * Writes the `collisions` of a tileset from the shape of each tile: a key for each
     * shape that has tiles, each with its tiles from the lowest. The named shapes come
     * first, in the order of `COLLISIONS`, then the other rectangles by their left, top,
     * width and height, then the keys that are not shapes, in the order of the alphabet.
     * A `Rect(...)` that is a named shape is written by this name. The key keeps its
     * place in the tileset, and goes when no tile has a shape.
     */
    public static function withCollisions(tileset:LevelsJsonObject, byTile:Map<Int,String>):Void {

        final lists = new Map<String,Array<Int>>();
        for (tile => given in byTile) {
            if (given == null || given == COLLISIONS[0]) continue;
            final name = collisionKey(given);
            if (!lists.exists(name)) lists.set(name, []);
            lists.get(name).push(tile);
        }
        final names = [for (name in lists.keys()) name];
        names.sort((a, b) -> {
            final ia = COLLISIONS.indexOf(a);
            final ib = COLLISIONS.indexOf(b);
            if (ia != -1 && ib != -1) return ia - ib;
            if (ia != -1) return -1;
            if (ib != -1) return 1;
            final ra = collisionRect(a);
            final rb = collisionRect(b);
            if (ra != null && rb != null) {
                for (i in 0...4) if (ra[i] != rb[i]) return ra[i] - rb[i];
                return 0;
            }
            if (ra != null) return -1;
            if (rb != null) return 1;
            return a < b ? -1 : (a > b ? 1 : 0);
        });
        if (names.length == 0) {
            tileset.remove('collisions');
            return;
        }
        final shapes = new LevelsJsonObject();
        for (name in names) {
            final tiles = lists.get(name);
            tiles.sort((a, b) -> a - b);
            shapes.set(name, ([for (tile in tiles) tile] : Array<Dynamic>));
        }
        tileset.set('collisions', shapes);

    }

    /**
     * Gives the tiles of a tileset other numbers, everywhere a document
     * writes one: the tiles put down by hand in the layers that draw with
     * the tileset, the tiles of the rules of these layers, and what the
     * tileset says of its tiles (`customData`, `tags`). `to` gives the new
     * number of a tile from the one it has.
     *
     * It is what follows a change of the first number of an image, or an
     * image that has more columns than before. A rectangle of pixels has
     * no number and does not change.
     *
     * A tile `to` gives a number below 0 goes: it is taken out of the
     * levels, of the rules and of what the tileset says of its tiles, and
     * is counted with the tiles that change. It is what follows an image
     * taken out of its tileset, or one that has fewer columns than before.
     *
     * The document is changed in place, unless `apply` is false: what
     * would change is then only counted. A level that is in a file of its
     * own is not seen: give the document with its levels read.
     */
    public static function renumberTiles(doc:LevelsJsonObject, tilesetId:String, to:(tile:Int)->Int, apply:Bool = true):LevelsRenumbering {

        final result = new LevelsRenumbering();
        final moved = (tile:Dynamic) -> to(Std.int(tile));

        for (tileset in items(doc.get('tilesets'))) {
            if (tileset.get('id') != tilesetId) continue;
            final data = items(tileset.get('customData'));
            final keptData:Array<Dynamic> = [];
            for (item in data) {
                final from:Int = intOf(item, 'tileId');
                final next = to(from);
                if (next != from) result.entries++;
                if (next < 0) continue;
                if (apply && next != from) item.set('tileId', next);
                keptData.push(item);
            }
            if (apply && keptData.length < data.length) tileset.set('customData', keptData);
            for (item in items(tileset.get('tags'))) {
                final ids:Array<Dynamic> = (item.get('tileIds') is Array) ? item.get('tileIds') : [];
                final kept:Array<Dynamic> = [];
                for (i in 0...ids.length) {
                    final next = moved(ids[i]);
                    if (next != Std.int(ids[i])) result.entries++;
                    if (next >= 0) kept.push(next);
                }
                if (apply) item.set('tileIds', kept);
            }
            final shapes = collisionsByTile(tileset);
            final keptShapes = new Map<Int,String>();
            var shapesChanged = false;
            for (from => name in shapes) {
                final next = to(from);
                if (next != from) {
                    result.entries++;
                    shapesChanged = true;
                }
                if (next >= 0 && !keptShapes.exists(next)) keptShapes.set(next, name);
            }
            if (apply && shapesChanged) withCollisions(tileset, keptShapes);
        }

        final layerTilesets = new Map<String,String>();
        for (def in items(doc.get('layers'))) {
            final defTileset:String = def.get('tileset');
            if (defTileset != null) layerTilesets.set(def.get('id'), defTileset);
            for (group in items(def.get('ruleGroups'))) {
                // (a group of a file of before may name its own tileset)
                final own:String = group.get('tileset');
                if ((own != null ? own : defTileset) != tilesetId) continue;
                for (rule in items(group.get('rules'))) {
                    var changed = false;
                    final rects:Array<Dynamic> = (rule.get('tiles') is Array) ? rule.get('tiles') : [];
                    for (r in 0...rects.length) {
                        if (!(rects[r] is Array)) continue;
                        final ids:Array<Dynamic> = rects[r];
                        final kept:Array<Dynamic> = [];
                        for (i in 0...ids.length) {
                            final next = moved(ids[i]);
                            if (next != Std.int(ids[i])) changed = true;
                            if (next >= 0) kept.push(next);
                        }
                        if (apply) rects[r] = kept;
                    }
                    if (changed) result.rules++;
                }
            }
        }

        for (world in items(doc.get('worlds'))) {
            for (level in items(world.get('levels'))) {
                var inLevel = 0;
                for (layer in items(level.get('layers'))) {
                    final own:String = layer.get('tileset');
                    final layerTileset = own != null ? own : layerTilesets.get(layer.get('layer'));
                    final tiles = items(layer.get('tiles'));
                    final kept:Array<Dynamic> = [];
                    for (tile in tiles) {
                        final named:String = tile.get('tileset');
                        if ((named != null ? named : layerTileset) != tilesetId) {
                            kept.push(tile);
                            continue;
                        }
                        final from:Int = intOf(tile, 't');
                        final next = to(from);
                        if (next != from) inLevel++;
                        if (next < 0) continue;
                        if (apply && next != from) tile.set('t', next);
                        kept.push(tile);
                    }
                    if (apply && kept.length < tiles.length) layer.set('tiles', kept);
                }
                if (inLevel > 0) {
                    result.tiles += inLevel;
                    result.levels++;
                }
            }
        }
        return result;

    }

    /**
     * Makes one tileset of several, in place: the first one named keeps
     * its images and its numbers, and gets the images of the others, each
     * at the next range of numbers that is free (see `nextFirstId`). An
     * image the tileset already has (the same file, cut the same way) is
     * not added again.
     *
     * Everything that named one of the others then names the one that is
     * left, with the numbers its tiles have there: the layers, the tiles
     * put down by hand, the tiles of the rules, what the tilesets said of
     * their tiles (`customData`, `tags`), the rectangles of pixels (which
     * say their image when it is not the first), and what the schema
     * names a tileset for.
     *
     * It is also what converts a file written before a tileset had
     * several images: a tile, a group of rules or a layer of a level that
     * named one of these tilesets beside the one of its layer loses that
     * key, its tiles are numbers of the tileset that is left.
     *
     * The tilesets must have tiles of the same size. `intoId` and `name`
     * give the tileset that is left another id and another name. A level
     * that is in a file of its own is not seen: give the document with its
     * levels read. `leftOut` receives a line for each thing that could not
     * be kept.
     */
    public static function mergeTilesets(doc:LevelsJsonObject, ids:Array<String>, ?intoId:String, ?name:String, ?leftOut:Array<String>):LevelsMerging {

        return new TilesetMerge(leftOut).run(doc, ids, intoId, name);

    }

    /**
     * Whether a document is written as it was before a tileset had several
     * images: a tileset with its image at its root, or a tile, a group of
     * rules or a layer of a level that names a tileset.
     */
    public static function namesTilesets(doc:LevelsJsonObject):Bool {

        for (tileset in items(doc.get('tilesets'))) {
            if (!tileset.exists('images')) return true;
        }
        for (def in items(doc.get('layers'))) {
            for (group in items(def.get('ruleGroups'))) {
                if (group.exists('tileset')) return true;
            }
        }
        for (world in items(doc.get('worlds'))) {
            for (level in items(world.get('levels'))) {
                for (layer in items(level.get('layers'))) {
                    if (layer.exists('tileset')) return true;
                    for (tile in items(layer.get('tiles'))) {
                        if (tile.exists('tileset')) return true;
                    }
                }
            }
        }
        return false;

    }

    /**
     * Writes a document of before as it is written now, in place: every
     * tileset gets its list of images (see `toImages`), and the tilesets
     * that a layer mixed (a tile, a group of rules or a layer of a level
     * that named another tileset than the one of its layer) become one
     * tileset (see `mergeTilesets`), the first of them in the file. No
     * tile, no group and no layer of a level names a tileset afterwards.
     *
     * A layer of a level that drew the tiles of its rules with another
     * tileset cannot be kept: rules are the same in every level. It then
     * draws them with the tileset of its layer, and `leftOut` is told.
     */
    public static function withoutNamedTilesets(doc:LevelsJsonObject, ?leftOut:Array<String>):LevelsJsonObject {

        return new TilesetMerge(leftOut).named(doc);

    }

/// Files of an older shape

    /**
     * Gives the keys of a document written before they were renamed their
     * name of today, in place: `pivotX` and `pivotY` became `anchorX` and
     * `anchorY` (an entity type, a rule), `tilePivotX` of a layer became
     * `tileAnchorX`, `bgPivotX` of a level became `bgAnchorX`. A document
     * of today is not changed. The levels of a document that are in files
     * of their own are given to `upgradeLevel` when they are read.
     */
    public static function upgrade(doc:LevelsJsonObject):LevelsJsonObject {

        if (doc.get('schema') is LevelsJsonObject) {
            final schema:LevelsJsonObject = doc.get('schema');
            if (schema.get('types') is LevelsJsonObject) {
                final types:LevelsJsonObject = schema.get('types');
                for (name in types.keys) {
                    final type:Dynamic = types.get(name);
                    if (type is LevelsJsonObject && (type : LevelsJsonObject).get('editor') is LevelsJsonObject) renameKeys((type : LevelsJsonObject).get('editor'), ANCHOR);
                }
            }
        }
        for (item in items(doc.get('entities'))) renameKeys(item, ANCHOR);
        for (layer in items(doc.get('layers'))) {
            renameKeys(layer, ['tilePivotX', 'tileAnchorX', 'tilePivotY', 'tileAnchorY']);
            for (group in items(layer.get('ruleGroups'))) {
                for (rule in items(group.get('rules'))) renameKeys(rule, ANCHOR);
            }
        }
        for (world in items(doc.get('worlds'))) {
            for (level in items(world.get('levels'))) upgradeLevel(level);
        }
        return doc;

    }

    /** The same for a level, in its document or in a file of its own. */
    public static function upgradeLevel(level:LevelsJsonObject):LevelsJsonObject {

        renameKeys(level, ['bgPivotX', 'bgAnchorX', 'bgPivotY', 'bgAnchorY']);
        return level;

    }

    static final ANCHOR = ['pivotX', 'anchorX', 'pivotY', 'anchorY'];

    /** Renames keys of an object, given as pairs: old name, new name. */
    static function renameKeys(object:LevelsJsonObject, pairs:Array<String>):Void {

        var i = 0;
        while (i < pairs.length) {
            object.rename(pairs[i], pairs[i + 1]);
            i += 2;
        }

    }

/// One file per level

    /**
     * Takes the levels marked `external` out of a document: each one is
     * given apart, under the path of its file (`<folder>/<name>.level`),
     * and the document keeps a line that names this file. The document
     * given is not changed.
     */
    public static function split(doc:LevelsJsonObject, folder:String):{ main:LevelsJsonObject, levels:Map<String,LevelsJsonObject> } {

        final main:LevelsJsonObject = LevelsJson.copy(doc);
        final levels = new Map<String,LevelsJsonObject>();
        for (world in items(main.get('worlds'))) {
            final list:Array<Dynamic> = world.get('levels');
            for (i in 0...list.length) {
                final level:LevelsJsonObject = list[i];
                if (level.get('external') != true) continue;
                var path = folder + '/' + level.get('name') + '.level';
                if (levels.exists(path)) path = folder + '/' + level.get('name') + '-' + level.get('id') + '.level';
                level.remove('external');
                levels.set(path, level);
                final line = new LevelsJsonObject();
                line.set('id', level.get('id'));
                line.set('file', path);
                list[i] = line;
            }
        }
        return { main: layout(main), levels: levels };

    }

    /**
     * Puts back in a document the levels that are in a file of their own.
     * `read` gives the parsed file of a path. The document given is changed.
     */
    public static function join(doc:LevelsJsonObject, read:(path:String)->LevelsJsonObject):LevelsJsonObject {

        for (world in items(doc.get('worlds'))) {
            final list:Array<Dynamic> = world.get('levels');
            for (i in 0...list.length) {
                final line:LevelsJsonObject = list[i];
                if (!line.exists('file')) continue;
                final path:String = line.get('file');
                final level = read(path);
                if (level == null) throw 'levels: the file of a level is missing ($path)';
                if (level.get('id') != line.get('id')) throw 'levels: $path holds level ${level.get('id')}, ${line.get('id')} was expected';
                // Right after the size, where the key is when the level is written in the document
                final joined = new LevelsJsonObject();
                for (key in level.keys) {
                    if (key == 'fields' || key == 'layers') {
                        if (!joined.exists('external')) joined.set('external', true);
                    }
                    joined.set(key, level.get(key));
                }
                if (!joined.exists('external')) joined.set('external', true);
                list[i] = joined;
            }
        }
        return layout(doc);

    }

    /**
     * Switches a whole document from one file to one file per level, or
     * back: sets what new levels get (`externalLevels`) and the `external`
     * key of every level that holds its content. The document given is
     * changed. With `names`, only the levels named are changed and what
     * new levels get is kept.
     */
    public static function setExternal(doc:LevelsJsonObject, external:Bool, ?names:Array<String>):LevelsJsonObject {

        if (names == null) withKey(doc, 'externalLevels', external, ['tilesets', 'enums', 'entities', 'layers', 'levelFields', 'worlds']);
        for (world in items(doc.get('worlds'))) {
            for (level in items(world.get('levels'))) {
                if (level.exists('file')) continue;
                if (names != null && !names.contains(level.get('name'))) continue;
                withKey(level, 'external', external, ['fields', 'layers']);
            }
        }
        return doc;

    }

    /**
     * Sets a key that is only written when `true`, before the first of the keys given.
     */
    static function withKey(object:LevelsJsonObject, key:String, value:Bool, before:Array<String>):Void {

        final keys = object.keys.copy();
        final values = [for (k in keys) object.get(k)];
        for (k in keys) object.remove(k);
        var done = !value;
        for (i in 0...keys.length) {
            if (keys[i] == key) continue;
            if (!done && before.contains(keys[i])) {
                object.set(key, true);
                done = true;
            }
            object.set(keys[i], values[i]);
        }
        if (!done) object.set(key, true);

    }

/// Layout

    /**
     * Marks what a `.levels` document writes on a single line: an entity,
     * a rule, a tile, a value of a grid, a field of a type, a value of an
     * enum. To call before `LevelsJson.print`.
     */
    public static function layout(doc:LevelsJsonObject):LevelsJsonObject {

        for (tileset in items(doc.get('tilesets'))) {
            inlineAll(tileset.get('images'));
            inlineAll(tileset.get('customData'));
            inlineAll(tileset.get('tags'));
        }
        if (doc.get('schema') is LevelsJsonObject) {
            final schema:LevelsJsonObject = doc.get('schema');
            if (schema.get('enums') is LevelsJsonObject) {
                final enums:LevelsJsonObject = schema.get('enums');
                for (name in enums.keys) {
                    if (!(enums.get(name) is LevelsJsonObject)) continue;
                    final node:LevelsJsonObject = enums.get(name);
                    inlineAll(node.get('values'));
                    if (node.get('editor') is LevelsJsonObject) (node.get('editor') : LevelsJsonObject).inlined = true;
                }
            }
            if (schema.get('types') is LevelsJsonObject) {
                final types:LevelsJsonObject = schema.get('types');
                for (name in types.keys) {
                    final type:LevelsJsonObject = types.get(name);
                    if (type.get('editor') is LevelsJsonObject) {
                        final editor:LevelsJsonObject = type.get('editor');
                        for (key in ['tile', 'uiTile', 'icon', 'resizable']) if (editor.get(key) is LevelsJsonObject) (editor.get(key) : LevelsJsonObject).inlined = true;
                    }
                    if (type.get('fields') is LevelsJsonObject) {
                        final fields:LevelsJsonObject = type.get('fields');
                        for (field in fields.keys) if (fields.get(field) is LevelsJsonObject) (fields.get(field) : LevelsJsonObject).inlined = true;
                    }
                }
            }
        }
        for (layer in items(doc.get('layers'))) {
            inlineAll(layer.get('intGridValues'));
            for (group in items(layer.get('ruleGroups'))) {
                for (key in ['tile', 'icon']) if (group.get(key) is LevelsJsonObject) (group.get(key) : LevelsJsonObject).inlined = true;
            }
            inlineAll(layer.get('intGridValuesGroups'));
            inlineItems(layer.get('ruleGroups'), 'rules');
        }
        for (world in items(doc.get('worlds'))) {
            for (level in items(world.get('levels'))) {
                if (level.exists('file')) level.inlined = true;
                for (layer in items(level.get('layers'))) {
                    inlineAll(layer.get('tiles'));
                    inlineAll(layer.get('entities'));
                }
            }
        }
        return doc;

    }

    /** The same for the document of a level that is in a file of its own. */
    public static function layoutLevel(level:LevelsJsonObject):LevelsJsonObject {

        for (layer in items(level.get('layers'))) {
            inlineAll(layer.get('tiles'));
            inlineAll(layer.get('entities'));
        }
        return level;

    }

    static function inlineItems(list:Dynamic, key:String):Void {

        for (item in items(list)) inlineAll(item.get(key));

    }

    static function inlineAll(list:Dynamic):Void {

        for (item in items(list)) item.inlined = true;

    }

/// Helpers shared by the two directions

    /**
     * The objects of a list, each with one of its keys under another
     * name, at the same place. An object that does not have the key is
     * given as it is.
     */
    public static function renamedKey(list:Dynamic, from:String, to:String):Array<Dynamic> {

        final result:Array<Dynamic> = [];
        for (item in items(list)) {
            if (!item.exists(from)) {
                result.push(item);
                continue;
            }
            final copy = new LevelsJsonObject();
            copy.inlined = item.inlined;
            for (key in item.keys) copy.set(key == from ? to : key, item.get(key));
            result.push(copy);
        }
        return result;

    }

    /** The objects of a list, or nothing when it is not a list. */
    public static function items(list:Dynamic):Array<LevelsJsonObject> {

        final result:Array<LevelsJsonObject> = [];
        if (list is Array) {
            final array:Array<Dynamic> = list;
            for (item in array) {
                if (item is LevelsJsonObject) result.push(item);
            }
        }
        return result;

    }

    static function randomId():String {

        // Same shape as the iid of LDtk
        final hex = '0123456789abcdef';
        final out = new StringBuf();
        for (i in 0...36) {
            if (i == 8 || i == 13 || i == 18 || i == 23) out.add('-');
            else out.add(hex.charAt(Std.random(16)));
        }
        return out.toString();

    }

}

/** What `LevelsFormat.renumberTiles` changed, or would change. */
class LevelsRenumbering {

    /** The tiles put down by hand that have another number. */
    public var tiles:Int = 0;

    /** The levels these tiles are in. */
    public var levels:Int = 0;

    /** The rules that have a tile with another number. */
    public var rules:Int = 0;

    /** The tiles with another number in what the tileset says of its tiles. */
    public var entries:Int = 0;

    public function new() {}

}

/** What `LevelsFormat.mergeTilesets` changed. */
class LevelsMerging {

    /** The images the tileset that is left got. */
    public var images:Int = 0;

    /** The tiles put down by hand that have another number. */
    public var tiles:Int = 0;

    /** The levels these tiles are in. */
    public var levels:Int = 0;

    /** The rules that have a tile with another number. */
    public var rules:Int = 0;

    /** The tiles that came with what a tileset said of them (`customData`, `tags`). */
    public var entries:Int = 0;

    /** The rectangles of pixels that name the tileset that is left. */
    public var rectangles:Int = 0;

    public function new() {}

}

/** Makes one tileset of several (see `LevelsFormat.mergeTilesets` and `LevelsFormat.withoutNamedTilesets`). */
private class TilesetMerge extends Conversion {

    final leftOut:Array<String>;

    public function new(leftOut:Array<String>) {

        this.leftOut = leftOut;

    }

    function told(line:String):Void {

        if (leftOut != null) leftOut.push(line);

    }

    public function run(doc:LevelsJsonObject, ids:Array<String>, intoId:String, name:String):LevelsMerging {

        final result = new LevelsMerging();
        LevelsFormat.toImages(doc);
        final byId = new Map<String,LevelsJsonObject>();
        for (tileset in LevelsFormat.items(doc.get('tilesets'))) byId.set(tileset.get('id'), tileset);
        if (ids.length == 0) return result;
        final kept = byId.get(ids[0]);
        if (kept == null) fail('the file has no tileset ${ids[0]}');
        final finalId = intoId != null ? intoId : ids[0];
        if (finalId != ids[0] && byId.exists(finalId) && ids.indexOf(finalId) == -1) fail('another tileset has the id $finalId');
        final tileSize:Int = kept.get('tileSize');

        // The images of the others, each at the next range that is free
        final members = new Map<String,Bool>();
        members.set(ids[0], true);
        final oldImages = new Map<String,Array<LevelsJsonObject>>();
        final newFirsts = new Map<String,Array<Int>>();
        if (!(kept.get('images') is Array)) kept.set('images', []);
        final keptImages:Array<Dynamic> = kept.get('images');
        for (i in 1...ids.length) {
            final id = ids[i];
            if (members.exists(id)) continue;
            final other = byId.get(id);
            if (other == null) fail('the file has no tileset $id');
            if ((other.get('tileSize') : Int) != tileSize) {
                fail('tileset ${other.get('name')} has tiles of ${other.get('tileSize')} pixels and tileset ${kept.get('name')} tiles of $tileSize: the images of a tileset have tiles of the same size');
            }
            members.set(id, true);
            final images = LevelsFormat.images(other);
            final firsts:Array<Int> = [];
            for (image in images) {
                var first = -1;
                for (held in LevelsFormat.items(keptImages)) {
                    if (sameImage(held, image)) first = LevelsFormat.imageFirstId(held);
                }
                if (first == -1) {
                    first = LevelsFormat.nextFirstId(kept);
                    final added:LevelsJsonObject = LevelsJson.copy(image);
                    added.set('firstId', first);
                    keptImages.push(added);
                    result.images++;
                }
                firsts.push(first);
            }
            oldImages.set(id, images);
            newFirsts.set(id, firsts);
            entriesOf(other, kept, id, oldImages, newFirsts, result);
        }
        final moved = (id:String, tile:Dynamic) -> movedTile(id, Std.int(tile), oldImages, newFirsts);

        // The layers and their rules
        final defTilesets = new Map<String,String>();
        final defsWithRules = new Map<String,Bool>();
        final defNames = new Map<String,String>();
        for (def in LevelsFormat.items(doc.get('layers'))) {
            final defTileset:String = def.get('tileset');
            final defId:String = def.get('id');
            if (defTileset != null) defTilesets.set(defId, defTileset);
            defNames.set(defId, def.get('name'));
            final defMerged = defTileset != null && members.exists(defTileset);
            for (group in LevelsFormat.items(def.get('ruleGroups'))) {
                final own:String = group.get('tileset');
                final from = own != null ? own : defTileset;
                if (LevelsFormat.items(group.get('rules')).length > 0) defsWithRules.set(defId, true);
                if (from == null || !members.exists(from)) continue;
                for (rule in LevelsFormat.items(group.get('rules'))) {
                    var changed = false;
                    for (rect in list(rule.get('tiles'))) {
                        if (!(rect is Array)) continue;
                        final tiles:Array<Dynamic> = rect;
                        for (n in 0...tiles.length) {
                            final next = moved(from, tiles[n]);
                            if (next == Std.int(tiles[n])) continue;
                            tiles[n] = next;
                            changed = true;
                        }
                    }
                    if (changed) result.rules++;
                }
                if (own != null) {
                    if (defMerged) group.remove('tileset');
                    else group.set('tileset', finalId);
                }
            }
            if (defMerged) def.set('tileset', finalId);
        }

        // The tiles put down by hand
        for (world in LevelsFormat.items(doc.get('worlds'))) {
            for (level in LevelsFormat.items(world.get('levels'))) {
                var inLevel = 0;
                for (layer in LevelsFormat.items(level.get('layers'))) {
                    final defId:String = layer.get('layer');
                    final defTileset = defTilesets.get(defId);
                    final defMerged = defTileset != null && members.exists(defTileset);
                    final own:String = layer.get('tileset');
                    final from = own != null ? own : defTileset;
                    // What the layer draws with once the tilesets are one
                    final ownMerged = own != null && members.exists(own);
                    final drawsWithKept = own != null ? ownMerged && defMerged : defMerged;
                    for (tile in LevelsFormat.items(layer.get('tiles'))) {
                        final named:String = tile.get('tileset');
                        final of = named != null ? named : from;
                        if (of == null || !members.exists(of)) continue;
                        final next = moved(of, tile.get('t'));
                        if (next != Std.int(tile.get('t'))) {
                            tile.set('t', next);
                            inLevel++;
                        }
                        if (named != null) {
                            if (drawsWithKept) tile.remove('tileset');
                            else tile.set('tileset', finalId);
                        }
                    }
                    if (ownMerged) {
                        if (defMerged) {
                            layer.remove('tileset');
                            if (own != defTileset && defsWithRules.exists(defId)) {
                                told('layer ${defNames.get(defId)} of level ${level.get('name')} drew the tiles of its rules with tileset ${byId.get(own).get('name')}: it draws them with the tileset of its layer');
                            }
                        }
                        else layer.set('tileset', finalId);
                    }
                }
                if (inLevel > 0) {
                    result.tiles += inLevel;
                    result.levels++;
                }
            }
        }

        // Everything else that names a tileset: the rectangles of pixels, and the schema
        final firstFile:String = keptImages.length > 0 && (keptImages[0] is LevelsJsonObject) ? (keptImages[0] : LevelsJsonObject).get('image') : null;
        for (key in doc.keys) {
            if (key != 'tilesets') named_(doc.get(key), members, oldImages, ids[0], finalId, firstFile, result);
        }

        doc.set('tilesets', [for (tileset in LevelsFormat.items(doc.get('tilesets'))) if (tileset == kept || !members.exists(tileset.get('id'))) (tileset : Dynamic)]);
        kept.set('id', finalId);
        if (name != null) kept.set('name', name);
        // (what it says of its tiles, after its images)
        for (key in ['collisions', 'tagsEnum', 'tags', 'customData']) {
            if (!kept.exists(key)) continue;
            final value:Dynamic = kept.get(key);
            kept.remove(key);
            kept.set(key, value);
        }
        return result;

    }

    /** Whether two images are the same file, cut in tiles the same way. */
    function sameImage(a:LevelsJsonObject, b:LevelsJsonObject):Bool {

        if (a.get('image') == null || a.get('image') != b.get('image')) return false;
        for (key in ['pxWid', 'pxHei', 'spacing', 'padding']) {
            final one:Dynamic = a.get(key);
            final two:Dynamic = b.get(key);
            if ((one != null ? Std.int(one) : 0) != (two != null ? Std.int(two) : 0)) return false;
        }
        return true;

    }

    /** The number a tile of a tileset that goes has in the one that is left. A tile of the one that is left keeps its own. */
    function movedTile(id:String, tile:Int, oldImages:Map<String,Array<LevelsJsonObject>>, newFirsts:Map<String,Array<Int>>):Int {

        final images = oldImages.get(id);
        if (images == null) return tile;
        final index = LevelsFormat.imageIndexOfTile(images, tile);
        if (index == -1) return tile;
        return tile - LevelsFormat.imageFirstId(images[index]) + newFirsts.get(id)[index];

    }

    /** What a tileset that goes says of its tiles is said by the one that is left. */
    function entriesOf(other:LevelsJsonObject, kept:LevelsJsonObject, id:String, oldImages:Map<String,Array<LevelsJsonObject>>, newFirsts:Map<String,Array<Int>>, result:LevelsMerging):Void {

        final data = LevelsFormat.items(other.get('customData'));
        if (data.length > 0) {
            final all:Array<Dynamic> = (kept.get('customData') is Array) ? kept.get('customData') : [];
            for (item in data) {
                final copy:LevelsJsonObject = LevelsJson.copy(item);
                copy.set('tileId', movedTile(id, Std.int(item.get('tileId')), oldImages, newFirsts));
                all.push(copy);
                result.entries++;
            }
            kept.set('customData', all);
        }

        final shapes = LevelsFormat.collisionsByTile(other);
        var withShape = 0;
        for (_ in shapes) withShape++;
        if (withShape > 0) {
            final all = LevelsFormat.collisionsByTile(kept);
            for (tile => shape in shapes) {
                all.set(movedTile(id, tile, oldImages, newFirsts), shape);
                result.entries++;
            }
            LevelsFormat.withCollisions(kept, all);
        }

        final tags = LevelsFormat.items(other.get('tags'));
        var count = 0;
        for (item in tags) count += list(item.get('tileIds')).length;
        if (count == 0) return;
        final otherEnum:String = other.get('tagsEnum');
        final keptEnum:String = kept.get('tagsEnum');
        if (keptEnum != null && otherEnum != keptEnum) {
            told('the tags of $count tiles of tileset ${other.get('name')} (its enum is $otherEnum, the one of tileset ${kept.get('name')} is $keptEnum)');
            return;
        }
        if (keptEnum == null && otherEnum != null) kept.set('tagsEnum', otherEnum);
        final all:Array<Dynamic> = (kept.get('tags') is Array) ? kept.get('tags') : [];
        for (item in tags) {
            var into:LevelsJsonObject = null;
            for (held in LevelsFormat.items(all)) {
                if (held.get('enumValueId') == item.get('enumValueId')) into = held;
            }
            if (into == null) {
                into = new LevelsJsonObject();
                into.set('enumValueId', item.get('enumValueId'));
                into.set('tileIds', []);
                all.push(into);
            }
            final tiles:Array<Dynamic> = into.get('tileIds');
            for (tile in list(item.get('tileIds'))) {
                tiles.push(movedTile(id, Std.int(tile), oldImages, newFirsts));
                result.entries++;
            }
        }
        kept.set('tags', all);

    }

    /**
     * Gives what names a tileset that goes the tileset that is left,
     * through a whole value: a rectangle of pixels also says its image
     * when it is not the first of the tileset.
     */
    function named_(value:Dynamic, members:Map<String,Bool>, oldImages:Map<String,Array<LevelsJsonObject>>, keptId:String, finalId:String, firstFile:String, result:LevelsMerging):Void {

        if (value is Array) {
            final all:Array<Dynamic> = value;
            for (item in all) named_(item, members, oldImages, keptId, finalId, firstFile, result);
            return;
        }
        final node = object(value);
        if (node == null) return;
        final id:Dynamic = node.get('tileset');
        if ((id is String) && members.exists(id)) {
            final isRect = node.exists('x') && node.exists('y') && node.exists('w') && node.exists('h');
            if (isRect) {
                var file:String = node.get('image');
                if (file == null && id != keptId) {
                    final images = oldImages.get(id);
                    file = images != null && images.length > 0 ? images[0].get('image') : null;
                }
                // (the image right after the tileset, where a rectangle says it)
                final keys = node.keys.copy();
                final values = [for (key in keys) node.get(key)];
                for (key in keys) node.remove(key);
                for (n in 0...keys.length) {
                    if (keys[n] == 'image') continue;
                    if (keys[n] == 'tileset') {
                        node.set('tileset', finalId);
                        if (file != null && file != firstFile) node.set('image', file);
                    }
                    else node.set(keys[n], values[n]);
                }
                if (id != keptId) result.rectangles++;
            }
            else node.set('tileset', finalId);
        }
        for (key in node.keys) named_(node.get(key), members, oldImages, keptId, finalId, firstFile, result);

    }

    /** See `LevelsFormat.withoutNamedTilesets`. */
    public function named(doc:LevelsJsonObject):LevelsJsonObject {

        LevelsFormat.toImages(doc);
        final order:Array<String> = [];
        final parent = new Map<String,String>();
        final sizes = new Map<String,Int>();
        for (tileset in LevelsFormat.items(doc.get('tilesets'))) {
            final id:String = tileset.get('id');
            order.push(id);
            parent.set(id, id);
            final size:Null<Int> = tileset.get('tileSize');
            sizes.set(id, size != null ? size : 0);
        }
        function root(id:String):String {
            while (parent.get(id) != id) id = parent.get(id);
            return id;
        }
        // Two tilesets a layer mixed are one: the first of the two in the file is the one that is left.
        // Tilesets whose tiles do not have the same size stay two: what named the other one is left out
        function join(a:String, b:String):Void {
            if (!parent.exists(a) || !parent.exists(b) || sizes.get(a) != sizes.get(b)) return;
            final ra = root(a);
            final rb = root(b);
            if (ra == rb) return;
            if (order.indexOf(ra) < order.indexOf(rb)) parent.set(rb, ra);
            else parent.set(ra, rb);
        }

        final defs = new Map<String,LevelsJsonObject>();
        for (def in LevelsFormat.items(doc.get('layers'))) {
            defs.set(def.get('id'), def);
            for (group in LevelsFormat.items(def.get('ruleGroups'))) {
                final own:String = group.get('tileset');
                if (own == null) continue;
                // (a layer without a tileset draws with the first one that is named in it)
                if (def.get('tileset') == null && parent.exists(own)) def.set('tileset', own);
                join(def.get('tileset'), own);
            }
        }
        for (world in LevelsFormat.items(doc.get('worlds'))) {
            for (level in LevelsFormat.items(world.get('levels'))) {
                for (layer in LevelsFormat.items(level.get('layers'))) {
                    final def = defs.get(layer.get('layer'));
                    if (def == null) continue;
                    final own:String = layer.get('tileset');
                    if (own != null) {
                        if (def.get('tileset') == null && parent.exists(own)) def.set('tileset', own);
                        join(def.get('tileset'), own);
                    }
                    for (tile in LevelsFormat.items(layer.get('tiles'))) {
                        final named:String = tile.get('tileset');
                        if (named == null) continue;
                        if (def.get('tileset') == null && parent.exists(named)) def.set('tileset', named);
                        join(own != null ? own : def.get('tileset'), named);
                    }
                }
            }
        }

        for (id in order) {
            if (root(id) != id) continue;
            final ids = [for (other in order) if (root(other) == id) other];
            if (ids.length > 1) run(doc, ids, null, null);
        }

        // What still names a tileset names the one of its layer, or one the file does not have
        for (def in LevelsFormat.items(doc.get('layers'))) {
            for (group in LevelsFormat.items(def.get('ruleGroups'))) {
                if (!group.exists('tileset')) continue;
                if (group.get('tileset') != def.get('tileset')) told('the tileset of the group of rules ${group.get('name')} of layer ${def.get('name')} (${group.get('tileset')})');
                group.remove('tileset');
            }
        }
        for (world in LevelsFormat.items(doc.get('worlds'))) {
            for (level in LevelsFormat.items(world.get('levels'))) {
                for (layer in LevelsFormat.items(level.get('layers'))) {
                    final def = defs.get(layer.get('layer'));
                    final defTileset:String = def != null ? def.get('tileset') : null;
                    if (layer.exists('tileset')) {
                        if (layer.get('tileset') != defTileset) told('the tileset of layer ${def != null ? def.get('name') : layer.get('layer')} of level ${level.get('name')} (${layer.get('tileset')})');
                        layer.remove('tileset');
                    }
                    // (a tile of a tileset that could not join the one of its layer has no number in it: it goes)
                    var lost = 0;
                    final kept:Array<Dynamic> = [];
                    for (tile in LevelsFormat.items(layer.get('tiles'))) {
                        if (tile.exists('tileset') && tile.get('tileset') != defTileset) {
                            lost++;
                            continue;
                        }
                        tile.remove('tileset');
                        kept.push(tile);
                    }
                    if (lost > 0) {
                        layer.set('tiles', kept);
                        told('$lost tiles of layer ${def != null ? def.get('name') : layer.get('layer')} of level ${level.get('name')}, of a tileset that cannot join the one of the layer');
                    }
                }
            }
        }
        return doc;

    }

}

/** A tileset of the document `ImageSplit` works on: its images, and the tileset each one becomes. */
private class SplitTileset {

    public var id:String;

    public var images:Array<LevelsJsonObject>;

    /** The id of the tileset each image becomes: the one of the tileset for the first. */
    public var ids:Array<String> = [];

    public function new(id:String, images:Array<LevelsJsonObject>) {

        this.id = id;
        this.images = images;

    }

    /** The file of an image, as a line of what is left out names it. */
    public function file(index:Int):String {

        return index >= 0 && index < images.length ? images[index].get('image') : null;

    }

}

/**
 * Makes of a document the one LDtk can hold (see
 * `LevelsFormat.withOneImagePerTileset`).
 */
private class ImageSplit extends Conversion {

    final leftOut:Array<String>;

    final sets = new Map<String,SplitTileset>();

    /** The image a layer draws with, by the id of its definition and the one of its tileset. */
    final chosen = new Map<String,Int>();

    final counts = new Map<String,Array<Int>>();

    final layerDefs = new Map<String,LevelsJsonObject>();

    public function new(leftOut:Array<String>) {

        this.leftOut = leftOut;

    }

    function told(line:String):Void {

        if (leftOut != null) leftOut.push(line);

    }

    public function run(doc:LevelsJsonObject):LevelsJsonObject {

        if (!needed(doc)) return doc;
        final out:LevelsJsonObject = LevelsJson.copy(doc);

        // The tilesets, one for each image
        final usedIds = new Map<String,Bool>();
        final usedNames = new Map<String,Bool>();
        for (tileset in LevelsFormat.items(out.get('tilesets'))) {
            usedIds.set(tileset.get('id'), true);
            usedNames.set(tileset.get('name'), true);
        }
        final tilesets:Array<Dynamic> = [];
        for (tileset in LevelsFormat.items(out.get('tilesets'))) {
            final id:String = tileset.get('id');
            final images = LevelsFormat.images(tileset);
            final set = new SplitTileset(id, images);
            sets.set(id, set);
            if (!tileset.exists('images')) {
                set.ids.push(id);
                tilesets.push(tileset);
                continue;
            }
            if (images.length <= 1) {
                set.ids.push(id);
                tilesets.push(rooted(tileset, images, 0, id, tileset.get('name')));
                continue;
            }
            for (i in 0...images.length) {
                final file = fileName(images[i].get('image'), i);
                var ownId = id;
                if (i > 0) {
                    ownId = unique(id + '-' + file, usedIds);
                    usedIds.set(ownId, true);
                }
                final name = unique(tileset.get('name') + '_' + file, usedNames);
                usedNames.set(name, true);
                set.ids.push(ownId);
                tilesets.push(rooted(tileset, images, i, ownId, name));
            }
        }
        out.set('tilesets', tilesets);

        // The image each layer draws with: the one most of its tiles are in
        for (def in LevelsFormat.items(out.get('layers'))) {
            layerDefs.set(def.get('id'), def);
            if (def.get('tileset') != null) countRules(def, def.get('tileset'));
        }
        for (world in LevelsFormat.items(out.get('worlds'))) {
            for (level in LevelsFormat.items(world.get('levels'))) {
                for (layer in LevelsFormat.items(level.get('layers'))) {
                    final def = layerDefs.get(layer.get('layer'));
                    final tilesetId = tilesetOfLayer(layer, def);
                    final set = tilesetId != null ? sets.get(tilesetId) : null;
                    if (def == null || set == null) continue;
                    final into = countRules(def, tilesetId);
                    for (tile in LevelsFormat.items(layer.get('tiles'))) {
                        final named:String = tile.get('tileset');
                        if (named != null && named != tilesetId) continue;
                        final index = LevelsFormat.imageIndexOfTile(set.images, tile.get('t'));
                        if (index != -1) into[index]++;
                    }
                }
            }
        }
        for (key => into in counts) {
            var best = 0;
            for (i in 1...into.length) if (into[i] > into[best]) best = i;
            chosen.set(key, best);
        }

        // The definitions of layers: their tileset, their groups of rules, their rectangles
        final droppedGroups = new Map<String,Bool>();
        for (def in LevelsFormat.items(out.get('layers'))) {
            final defTileset:String = def.get('tileset');
            final set = defTileset != null ? sets.get(defTileset) : null;
            final index = set != null ? imageOf(def, defTileset) : -1;
            if (set != null && index != -1) def.set('tileset', set.ids[index]);
            for (value in LevelsFormat.items(def.get('intGridValues'))) rectangle(value.get('tile'));
            if (!def.exists('ruleGroups')) continue;
            final kept:Array<Dynamic> = [];
            for (group in LevelsFormat.items(def.get('ruleGroups'))) {
                rectangle(group.get('tile'));
                final own:String = group.get('tileset');
                if (own != null && own != defTileset) {
                    droppedGroups.set(group.get('id'), true);
                    told('the group of rules ${group.get('name')} of layer ${def.get('name')} (tileset $own)');
                    continue;
                }
                group.remove('tileset');
                if (set != null && index != -1 && !rulesOfImage(group, set, index, def.get('name'))) {
                    droppedGroups.set(group.get('id'), true);
                    told('the group of rules ${group.get('name')} of layer ${def.get('name')} (its tiles are not in ${set.file(index)})');
                    continue;
                }
                kept.push(group);
            }
            def.set('ruleGroups', kept);
        }

        // The layers of the levels: their tiles
        for (world in LevelsFormat.items(out.get('worlds'))) {
            for (level in LevelsFormat.items(world.get('levels'))) {
                for (layer in LevelsFormat.items(level.get('layers'))) layerOfLevel(layer, level, droppedGroups);
            }
        }

        rectangles(out);
        tileFields(out);
        return out;

    }

    /** Whether a document has something LDtk has no place for. */
    function needed(doc:LevelsJsonObject):Bool {

        for (tileset in LevelsFormat.items(doc.get('tilesets'))) {
            if (tileset.exists('images')) return true;
        }
        for (def in LevelsFormat.items(doc.get('layers'))) {
            for (group in LevelsFormat.items(def.get('ruleGroups'))) {
                if (group.exists('tileset')) return true;
            }
        }
        for (world in LevelsFormat.items(doc.get('worlds'))) {
            for (level in LevelsFormat.items(world.get('levels'))) {
                for (layer in LevelsFormat.items(level.get('layers'))) {
                    for (tile in LevelsFormat.items(layer.get('tiles'))) {
                        if (tile.exists('tileset')) return true;
                    }
                }
            }
        }
        return false;

    }

    /** The name of a file without its folders and its extension, with only what the name of a tileset of LDtk can hold. */
    function fileName(path:String, index:Int):String {

        if (path == null) return 'image' + (index + 1);
        var name = path;
        final slash = name.lastIndexOf('/');
        if (slash != -1) name = name.substr(slash + 1);
        final dot = name.lastIndexOf('.');
        if (dot > 0) name = name.substr(0, dot);
        final out = new StringBuf();
        for (i in 0...name.length) {
            final code = name.charCodeAt(i);
            final kept = (code >= 'a'.code && code <= 'z'.code) || (code >= 'A'.code && code <= 'Z'.code) || (code >= '0'.code && code <= '9'.code) || code == '_'.code;
            out.add(kept ? name.charAt(i) : '_');
        }
        return out.toString();

    }

    function unique(wanted:String, used:Map<String,Bool>):String {

        if (!used.exists(wanted)) return wanted;
        var n = 2;
        while (used.exists(wanted + '_' + n)) n++;
        return wanted + '_' + n;

    }

    /**
     * A tileset with one of its images at its root, as LDtk has it: the
     * numbers of what it says of its tiles are the ones of this image.
     */
    function rooted(tileset:LevelsJsonObject, images:Array<LevelsJsonObject>, index:Int, id:String, name:String):LevelsJsonObject {

        final image = index < images.length ? images[index] : null;
        final first = image != null ? LevelsFormat.imageFirstId(image) : 0;
        final out = new LevelsJsonObject();
        out.set('id', id);
        out.set('name', name);
        if (image != null) {
            out.set('image', image.get('image'));
            for (key in ['pxWid', 'pxHei']) if (image.exists(key)) out.set(key, image.get(key));
        }
        if (tileset.exists('tileSize')) out.set('tileSize', tileset.get('tileSize'));
        if (image != null) {
            for (key in ['spacing', 'padding']) if (image.exists(key)) out.set(key, image.get(key));
        }
        for (key in tileset.keys) {
            switch key {
                case 'id' | 'name' | 'tileSize' | 'images':
                case 'customData':
                    final kept:Array<Dynamic> = [];
                    for (item in LevelsFormat.items(tileset.get(key))) {
                        if (LevelsFormat.imageIndexOfTile(images, item.get('tileId')) != index) continue;
                        final copy:LevelsJsonObject = LevelsJson.copy(item);
                        copy.set('tileId', (item.get('tileId') : Int) - first);
                        kept.push(copy);
                    }
                    out.set(key, kept);
                case 'tags':
                    final kept:Array<Dynamic> = [];
                    for (item in LevelsFormat.items(tileset.get(key))) {
                        final copy:LevelsJsonObject = LevelsJson.copy(item);
                        final ids:Array<Dynamic> = [];
                        for (tile in list(item.get('tileIds'))) {
                            if (LevelsFormat.imageIndexOfTile(images, tile) == index) ids.push((tile : Int) - first);
                        }
                        copy.set('tileIds', ids);
                        kept.push(copy);
                    }
                    out.set(key, kept);
                case 'collisions':
                    // The shapes of the tiles of this image, under the numbers they have in it
                    final kept = new Map<Int,String>();
                    var any = false;
                    for (tile => shape in LevelsFormat.collisionsByTile(tileset)) {
                        if (LevelsFormat.imageIndexOfTile(images, tile) != index) continue;
                        kept.set(tile - first, shape);
                        any = true;
                    }
                    if (any) LevelsFormat.withCollisions(out, kept);
                default:
                    out.set(key, LevelsJson.copy(tileset.get(key)));
            }
        }
        return out;

    }

    /** The tileset a layer of a level draws with: its own, or the one of its definition. */
    function tilesetOfLayer(layer:LevelsJsonObject, def:LevelsJsonObject):String {

        final own:String = layer.get('tileset');
        return own != null ? own : (def != null ? (def.get('tileset') : String) : null);

    }

    /**
     * How many tiles a layer has in each image of a tileset it draws with,
     * which starts with the tiles of its rules.
     */
    function countRules(def:LevelsJsonObject, tilesetId:String):Array<Int> {

        final key = def.get('id') + '\n' + tilesetId;
        var into = counts.get(key);
        if (into != null) return into;
        final set = sets.get(tilesetId);
        into = [for (_ in 0...(set != null && set.images.length > 0 ? set.images.length : 1)) 0];
        counts.set(key, into);
        if (set == null) return into;
        final defTileset:String = def.get('tileset');
        for (group in LevelsFormat.items(def.get('ruleGroups'))) {
            final own:String = group.get('tileset');
            // (a group that names another tileset draws nothing with this one)
            if (own != null && own != defTileset) continue;
            for (rule in LevelsFormat.items(group.get('rules'))) {
                for (rect in list(rule.get('tiles'))) {
                    for (tile in list(rect)) {
                        final index = LevelsFormat.imageIndexOfTile(set.images, tile);
                        if (index != -1) into[index]++;
                    }
                }
            }
        }
        return into;

    }

    /** The image a layer draws with when its tileset is that one: -1 when the tileset has none. */
    function imageOf(def:LevelsJsonObject, tilesetId:String):Int {

        final set = sets.get(tilesetId);
        if (set == null || set.images.length == 0) return -1;
        final index:Null<Int> = chosen.get(def.get('id') + '\n' + tilesetId);
        return index != null ? index : 0;

    }

    /**
     * Keeps the rules of a group whose tiles are all in one image, with the
     * numbers of this image. Answers false when the group had rules and has
     * none left.
     */
    function rulesOfImage(group:LevelsJsonObject, set:SplitTileset, index:Int, layerName:String):Bool {

        if (!group.exists('rules')) return true;
        final first = LevelsFormat.imageFirstId(set.images[index]);
        final rules = LevelsFormat.items(group.get('rules'));
        final kept:Array<Dynamic> = [];
        for (rule in rules) {
            var inImage = true;
            final rects:Array<Dynamic> = [];
            for (rect in list(rule.get('tiles'))) {
                final ids:Array<Dynamic> = [];
                for (tile in list(rect)) {
                    if (LevelsFormat.imageIndexOfTile(set.images, tile) != index) inImage = false;
                    ids.push((tile : Int) - first);
                }
                rects.push(ids);
            }
            if (!inImage) continue;
            if (rule.exists('tiles')) rule.set('tiles', rects);
            kept.push(rule);
        }
        if (kept.length == rules.length) return true;
        group.set('rules', kept);
        if (kept.length == 0) return false;
        told('${rules.length - kept.length} rules of the group of rules ${group.get('name')} of layer $layerName (their tiles are not in ${set.file(index)})');
        return true;

    }

    function layerOfLevel(layer:LevelsJsonObject, level:LevelsJsonObject, droppedGroups:Map<String,Bool>):Void {

        final def = layerDefs.get(layer.get('layer'));
        final own:String = layer.get('tileset');
        final tilesetId = tilesetOfLayer(layer, def);
        final set = tilesetId != null ? sets.get(tilesetId) : null;
        final index = def != null && set != null ? imageOf(def, tilesetId) : -1;
        final first = index != -1 ? LevelsFormat.imageFirstId(set.images[index]) : 0;
        // The tileset of the definition was given its image: a layer that names its own names its image too
        if (own != null && index != -1) layer.set('tileset', set.ids[index]);

        if (layer.exists('tiles')) {
            final tiles = LevelsFormat.items(layer.get('tiles'));
            final kept:Array<Dynamic> = [];
            for (tile in tiles) {
                final named:String = tile.get('tileset');
                if (named != null && named != tilesetId) continue;
                tile.remove('tileset');
                if (index != -1) {
                    if (LevelsFormat.imageIndexOfTile(set.images, tile.get('t')) != index) continue;
                    if (first != 0) tile.set('t', (tile.get('t') : Int) - first);
                }
                kept.push(tile);
            }
            if (kept.length < tiles.length) {
                told('${tiles.length - kept.length} tiles of layer ${def != null ? def.get('name') : layer.get('layer')} of level ${level.get('name')}');
            }
            layer.set('tiles', kept);
        }

        // A level cannot turn on a group that is not there anymore
        if (layer.exists('optionalRules')) {
            final optional = list(layer.get('optionalRules'));
            final left:Array<Dynamic> = [for (id in optional) if (!(id is String) || !droppedGroups.exists(id)) id];
            if (left.length < optional.length) layer.set('optionalRules', left);
        }

    }

    /** A rectangle of pixels names the tileset its image became. */
    function rectangle(value:Dynamic):Void {

        final rect = object(value);
        if (rect == null) return;
        final file:String = rect.get('image');
        rect.remove('image');
        final set = rect.get('tileset') != null ? sets.get(rect.get('tileset')) : null;
        if (set == null || file == null) return;
        final index = LevelsFormat.imageIndexOfFile(set.images, file);
        if (index > 0) rect.set('tileset', set.ids[index]);

    }

    /** The rectangles of the schema: the tile of a type of entity, and the one of a value of an enum. */
    function rectangles(doc:LevelsJsonObject):Void {

        final schema = object(doc.get('schema'));
        if (schema == null) return;
        final types = object(schema.get('types'));
        if (types != null) {
            for (name in types.keys) {
                final type = object(types.get(name));
                final editor = type != null ? object(type.get('editor')) : null;
                if (editor != null) rectangle(editor.get('tile'));
                if (editor != null) rectangle(editor.get('uiTile'));
            }
        }
        final enums = object(schema.get('enums'));
        if (enums != null) {
            for (name in enums.keys) {
                final node = object(enums.get(name));
                if (node == null) continue;
                for (value in LevelsFormat.items(node.get('values'))) {
                    final editor = object(value.get('editor'));
                    if (editor != null) rectangle(editor.get('tile'));
                }
            }
        }

    }

    /**
     * The fields of type Tile of a type, by their name, with the tileset
     * of each: only the ones whose tileset has several images.
     */
    function tileFieldsOf(type:LevelsJsonObject):Map<String,SplitTileset> {

        final found = new Map<String,SplitTileset>();
        final fields = type != null ? object(type.get('fields')) : null;
        if (fields == null) return found;
        for (name in fields.keys) {
            var node = object(fields.get(name));
            if (node != null && node.get('type') == 'Array') node = object(node.get('of'));
            if (node == null || node.get('type') != 'Tile' || node.get('tileset') == null) continue;
            final set = sets.get(node.get('tileset'));
            if (set != null && set.images.length > 1) found.set(name, set);
        }
        return found;

    }

    /** The values of the fields of type Tile: LDtk has one tileset for a field, the first image here. */
    function tileFields(doc:LevelsJsonObject):Void {

        final schema = object(doc.get('schema'));
        final types = schema != null ? object(schema.get('types')) : null;
        if (types == null) return;
        final byType = new Map<String,Map<String,SplitTileset>>();
        for (name in types.keys) byType.set(name, tileFieldsOf(object(types.get(name))));
        final levelType:String = doc.get('levelType');
        for (world in LevelsFormat.items(doc.get('worlds'))) {
            for (level in LevelsFormat.items(world.get('levels'))) {
                if (levelType != null && byType.exists(levelType)) {
                    tileValues(object(level.get('fields')), byType.get(levelType), 'level ${level.get('name')}');
                }
                for (layer in LevelsFormat.items(level.get('layers'))) {
                    for (entity in LevelsFormat.items(layer.get('entities'))) {
                        final fields = byType.get(entity.get('type'));
                        if (fields != null) tileValues(object(entity.get('fields')), fields, 'entity ${entity.get('id')} of level ${level.get('name')}');
                    }
                }
            }
        }

    }

    function tileValues(entered:LevelsJsonObject, fields:Map<String,SplitTileset>, owner:String):Void {

        if (entered == null) return;
        for (name => set in fields) {
            if (!entered.exists(name)) continue;
            final value:Dynamic = entered.get(name);
            final inFirst = (item:Dynamic) -> {
                final tile = object(item);
                final file:String = tile != null ? tile.get('image') : null;
                return file == null || LevelsFormat.imageIndexOfFile(set.images, file) <= 0;
            };
            if (value is Array) {
                final all:Array<Dynamic> = value;
                final kept = [for (item in all) if (inFirst(item)) item];
                if (kept.length < all.length) {
                    entered.set(name, kept);
                    told('${all.length - kept.length} tiles of field $name of $owner');
                }
            }
            else if (!inFirst(value)) {
                entered.remove(name);
                told('the tile of field $name of $owner');
            }
        }

    }

}

/**
 * How an object of LDtk is converted: the order of its keys, the keys that
 * are left out of a `.levels` file when they have their default value, the
 * keys the conversion handles itself, the ones that get another name and
 * the ones that name a definition.
 */
private class Kind {

    public var order:Array<String>;

    public var defaults:Map<String,Dynamic> = new Map();

    public var handled:Map<String,Bool> = new Map();

    public var rename:Map<String,String> = new Map();

    public var refs:Map<String,String> = new Map();

    /** Keys of LDtk a `.levels` file does not keep: an export gives them their default. */
    public var dropped:Map<String,Bool> = new Map();

    public function new(order:Array<String>) {

        this.order = order;

    }

    public function withDefaults(pairs:Array<Dynamic>):Kind {

        var i = 0;
        while (i < pairs.length) {
            defaults.set(pairs[i], pairs[i + 1]);
            i += 2;
        }
        return this;

    }

    public function drops(keys:Array<String>):Kind {

        for (key in keys) dropped.set(key, true);
        return this;

    }

    public function handles(keys:Array<String>):Kind {

        for (key in keys) handled.set(key, true);
        return this;

    }

    public function renames(pairs:Array<String>):Kind {

        var i = 0;
        while (i < pairs.length) {
            rename.set(pairs[i], pairs[i + 1]);
            i += 2;
        }
        return this;

    }

    public function refers(pairs:Array<String>):Kind {

        var i = 0;
        while (i < pairs.length) {
            refs.set(pairs[i], pairs[i + 1]);
            i += 2;
        }
        return this;

    }

    public inline function nameOf(key:String):String {

        final renamed = rename.get(key);
        return renamed != null ? renamed : key;

    }

}

private class Kinds {

    public static final root = new Kind([
        '__header__', 'iid', 'jsonVersion', 'appBuildId', 'nextUid', 'identifierStyle', 'toc', 'worldLayout', 'worldGridWidth',
        'worldGridHeight', 'defaultLevelWidth', 'defaultLevelHeight', 'defaultPivotX', 'defaultPivotY', 'defaultGridSize',
        'defaultEntityWidth', 'defaultEntityHeight', 'bgColor', 'defaultLevelBgColor', 'minifyJson', 'jsonStyle', 'externalLevels',
        'exportTiled', 'simplifiedExport', 'imageExportMode', 'exportLevelBg', 'pngFilePattern', 'backupOnSave', 'backupLimit',
        'backupRelPath', 'levelNamePattern', 'tutorialDesc', 'customCommands', 'flags', 'defs', 'levels', 'worlds', 'dummyWorldIid'
    ]).handles([
        '__header__', 'iid', 'jsonVersion', 'nextUid', 'toc', 'worldLayout', 'worldGridWidth', 'worldGridHeight', 'defaultLevelWidth',
        'defaultLevelHeight', 'externalLevels', 'defs', 'levels', 'worlds', 'dummyWorldIid'
    ]).withDefaults([
        'identifierStyle', 'Capitalize', 'defaultPivotX', 0, 'defaultPivotY', 0, 'defaultGridSize', 16,
        'defaultEntityWidth', 16, 'defaultEntityHeight', 16, 'bgColor', '#40465B', 'defaultLevelBgColor', '#696A79',
        'minifyJson', false, 'jsonStyle', 'Minified', 'exportTiled', false, 'simplifiedExport', false, 'imageExportMode', 'None',
        'exportLevelBg', true, 'pngFilePattern', null, 'backupOnSave', false, 'backupLimit', 10, 'backupRelPath', null,
        'levelNamePattern', 'Level_%idx', 'tutorialDesc', null, 'customCommands', [], 'flags', [], 'appBuildId', 0
    ]).renames(['defaultLevelBgColor', 'levelBgColor']).drops([
        // Settings of the LDtk app, and what a new type of entity or a name of level starts with there
        'appBuildId', 'identifierStyle', 'defaultPivotX', 'defaultPivotY', 'defaultEntityWidth', 'defaultEntityHeight', 'bgColor',
        'minifyJson', 'jsonStyle', 'exportTiled', 'simplifiedExport', 'imageExportMode', 'exportLevelBg', 'pngFilePattern',
        'backupOnSave', 'backupLimit', 'backupRelPath', 'levelNamePattern', 'tutorialDesc', 'customCommands', 'flags'
    ]);

    public static final world = new Kind([
        'iid', 'identifier', 'defaultLevelWidth', 'defaultLevelHeight', 'worldGridWidth', 'worldGridHeight', 'worldLayout', 'levels'
    ]).handles(['iid', 'levels']).renames([
        'identifier', 'name', 'worldLayout', 'layout', 'worldGridWidth', 'gridWidth', 'worldGridHeight', 'gridHeight'
    ]).withDefaults([
        'worldLayout', 'Free', 'worldGridWidth', 256, 'worldGridHeight', 256, 'defaultLevelWidth', 256, 'defaultLevelHeight', 256
    ]);

    public static final tileset = new Kind([
        '__cWid', '__cHei', 'identifier', 'uid', 'relPath', 'embedAtlas', 'pxWid', 'pxHei', 'tileGridSize', 'spacing', 'padding',
        'tags', 'tagsSourceEnumUid', 'enumTags', 'customData', 'savedSelections', 'cachedPixelData'
    ]).handles(['__cWid', '__cHei', 'uid', 'cachedPixelData']).renames([
        'identifier', 'name', 'relPath', 'image', 'tileGridSize', 'tileSize'
    ]).drops(['embedAtlas', 'tags', 'savedSelections']).refers(['tagsSourceEnumUid', 'enum']).withDefaults([
        'embedAtlas', null, 'spacing', 0, 'padding', 0, 'tags', [], 'tagsSourceEnumUid', null, 'enumTags', [], 'customData', [],
        'savedSelections', []
    ]);

    public static final enumDef = new Kind([
        'identifier', 'uid', 'values', 'iconTilesetUid', 'externalRelPath', 'externalFileChecksum', 'tags'
    ]).handles(['uid']).renames(['identifier', 'name']).refers(['iconTilesetUid', 'tileset']).withDefaults([
        'iconTilesetUid', null, 'externalRelPath', null, 'externalFileChecksum', null, 'tags', []
    ]);

    public static final entityDef = new Kind([
        'identifier', 'uid', 'tags', 'exportToToc', 'allowOutOfBounds', 'doc', 'width', 'height', 'resizableX', 'resizableY',
        'minWidth', 'maxWidth', 'minHeight', 'maxHeight', 'keepAspectRatio', 'tileOpacity', 'fillOpacity', 'lineOpacity', 'hollow',
        'color', 'renderMode', 'showName', 'tilesetId', 'tileRenderMode', 'tileRect', 'uiTileRect', 'nineSliceBorders', 'maxCount',
        'limitScope', 'limitBehavior', 'pivotX', 'pivotY', 'fieldDefs'
    ]).handles(['uid', 'fieldDefs']).renames(['identifier', 'name']).refers(['tilesetId', 'tileset']).withDefaults([
        'tags', [], 'exportToToc', false, 'allowOutOfBounds', false, 'doc', null, 'resizableX', false, 'resizableY', false,
        'minWidth', null, 'maxWidth', null, 'minHeight', null, 'maxHeight', null, 'keepAspectRatio', false, 'tileOpacity', 1,
        'fillOpacity', 0.08, 'lineOpacity', 0, 'hollow', false, 'renderMode', 'Rectangle', 'showName', true, 'tilesetId', null,
        'tileRenderMode', 'FitInside', 'tileRect', null, 'uiTileRect', null, 'nineSliceBorders', [], 'maxCount', 0,
        'limitScope', 'PerLevel', 'limitBehavior', 'MoveLastOne', 'pivotX', 0, 'pivotY', 0
    ]).renames(['pivotX', 'anchorX', 'pivotY', 'anchorY']);

    public static final fieldDef = new Kind([
        'identifier', 'doc', '__type', 'uid', 'type', 'isArray', 'canBeNull', 'arrayMinLength', 'arrayMaxLength', 'editorDisplayMode',
        'editorDisplayScale', 'editorDisplayPos', 'editorLinkStyle', 'editorDisplayColor', 'editorAlwaysShow', 'editorShowInWorld',
        'editorCutLongValues', 'editorTextSuffix', 'editorTextPrefix', 'useForSmartColor', 'exportToToc', 'searchable', 'min', 'max',
        'regex', 'acceptFileTypes', 'defaultOverride', 'textLanguageMode', 'symmetricalRef', 'autoChainRef', 'allowOutOfLevelRef',
        'allowedRefs', 'allowedRefsEntityUid', 'allowedRefTags', 'tilesetUid'
    ]).handles(['__type', 'uid', 'type']).renames(['identifier', 'name']).refers(['allowedRefsEntityUid', 'entity', 'tilesetUid', 'tileset']).withDefaults([
        'doc', null, 'isArray', false, 'canBeNull', false, 'arrayMinLength', null, 'arrayMaxLength', null,
        'editorDisplayMode', 'ValueOnly', 'editorDisplayScale', 1, 'editorDisplayPos', 'Above', 'editorLinkStyle', 'StraightArrow',
        'editorDisplayColor', null, 'editorAlwaysShow', false, 'editorShowInWorld', true, 'editorCutLongValues', true,
        'editorTextSuffix', null, 'editorTextPrefix', null, 'useForSmartColor', false, 'exportToToc', false, 'searchable', false,
        'min', null, 'max', null, 'regex', null, 'acceptFileTypes', null, 'defaultOverride', null, 'textLanguageMode', null,
        'symmetricalRef', false, 'autoChainRef', true, 'allowOutOfLevelRef', true, 'allowedRefs', 'OnlySame',
        'allowedRefsEntityUid', null, 'allowedRefTags', [], 'tilesetUid', null
    ]);

    public static final layerDef = new Kind([
        '__type', 'identifier', 'type', 'uid', 'doc', 'uiColor', 'gridSize', 'guideGridWid', 'guideGridHei', 'guideColor',
        'guideOpacity', 'displayOpacity', 'inactiveOpacity', 'hideInList', 'hideFieldsWhenInactive', 'canSelectWhenInactive',
        'renderInWorldView', 'pxOffsetX', 'pxOffsetY', 'parallaxFactorX', 'parallaxFactorY', 'parallaxScaling', 'requiredTags',
        'excludedTags', 'autoTilesKilledByOtherLayerUid', 'uiFilterTags', 'useAsyncRender', 'intGridValues', 'intGridValuesGroups',
        'autoRuleGroups', 'autoSourceLayerDefUid', 'tilesetDefUid', 'tilePivotX', 'tilePivotY', 'biomeFieldUid',
        'intGridSourceLayerDefUid'
    ]).handles(['__type', 'uid', 'autoRuleGroups', 'biomeFieldUid', 'intGridSourceLayerDefUid']).renames([
        'identifier', 'name', 'uiColor', 'color', 'displayOpacity', 'opacity', 'pxOffsetX', 'offsetX', 'pxOffsetY', 'offsetY',
        'autoTilesKilledByOtherLayerUid', 'hiddenBy', 'autoSourceLayerDefUid', 'source', 'tilesetDefUid', 'tileset',
        'tilePivotX', 'tileAnchorX', 'tilePivotY', 'tileAnchorY'
    ]).drops([
        'guideGridWid', 'guideGridHei', 'guideColor', 'guideOpacity', 'hideFieldsWhenInactive', 'canSelectWhenInactive',
        'uiFilterTags', 'useAsyncRender'
    ]).refers([
        'autoTilesKilledByOtherLayerUid', 'layer', 'autoSourceLayerDefUid', 'layer', 'tilesetDefUid', 'tileset'
    ]).withDefaults([
        'doc', null, 'uiColor', null, 'guideGridWid', 0, 'guideGridHei', 0, 'guideColor', null, 'guideOpacity', 0.33,
        'displayOpacity', 1, 'inactiveOpacity', 1, 'hideInList', false, 'hideFieldsWhenInactive', true,
        'canSelectWhenInactive', true, 'renderInWorldView', true, 'pxOffsetX', 0, 'pxOffsetY', 0, 'parallaxFactorX', 0,
        'parallaxFactorY', 0, 'parallaxScaling', true, 'requiredTags', [], 'excludedTags', [],
        'autoTilesKilledByOtherLayerUid', null, 'uiFilterTags', [], 'useAsyncRender', false, 'intGridValues', [],
        'intGridValuesGroups', [], 'autoSourceLayerDefUid', null, 'tilesetDefUid', null, 'tilePivotX', 0, 'tilePivotY', 0
    ]);

    public static final ruleGroup = new Kind([
        'uid', 'name', 'color', 'icon', 'active', 'isOptional', 'rules', 'usesWizard', 'requiredBiomeValues', 'biomeRequirementMode'
    ]).handles(['uid', 'rules']).renames(['isOptional', 'optional']).drops(['usesWizard']).withDefaults([
        'color', null, 'icon', null, 'active', true, 'isOptional', false, 'usesWizard', false, 'requiredBiomeValues', [],
        'biomeRequirementMode', 0
    ]);

    public static final rule = new Kind([
        'uid', 'active', 'size', 'tileRectsIds', 'alpha', 'chance', 'breakOnMatch', 'pattern', 'patternAlt', 'flipX', 'flipY',
        'tileRandomFlipX', 'tileRandomFlipY', 'xModulo', 'yModulo', 'xOffset', 'yOffset', 'tileXOffset', 'tileYOffset',
        'tileRandomXMin', 'tileRandomXMax', 'tileRandomYMin', 'tileRandomYMax', 'checker', 'tileMode', 'pivotX', 'pivotY',
        'outOfBoundsValue', 'invalidated', 'perlinActive', 'perlinSeed', 'perlinScale', 'perlinOctaves'
    ]).handles(['uid']).renames(['tileRectsIds', 'tiles', 'pivotX', 'anchorX', 'pivotY', 'anchorY']).drops(['invalidated']).withDefaults([
        'active', true, 'alpha', 1, 'chance', 1, 'breakOnMatch', true, 'patternAlt', null, 'flipX', false, 'flipY', false,
        'tileRandomFlipX', false, 'tileRandomFlipY', false, 'xModulo', 1, 'yModulo', 1, 'xOffset', 0, 'yOffset', 0,
        'tileXOffset', 0, 'tileYOffset', 0, 'tileRandomXMin', 0, 'tileRandomXMax', 0, 'tileRandomYMin', 0, 'tileRandomYMax', 0,
        'checker', 'None', 'tileMode', 'Single', 'pivotX', 0, 'pivotY', 0, 'outOfBoundsValue', null, 'invalidated', false,
        'perlinActive', false, 'perlinScale', 0.2, 'perlinOctaves', 2
    ]);

    public static final level = new Kind([
        '__header__', 'identifier', 'iid', 'uid', 'worldX', 'worldY', 'worldDepth', 'seed', 'pxWid', 'pxHei', '__bgColor', 'bgColor',
        'useAutoIdentifier', 'bgRelPath', 'bgPos', 'bgPivotX', 'bgPivotY', '__smartColor', '__bgPos', 'externalRelPath',
        'fieldInstances', 'layerInstances', '__neighbours'
    ]).handles([
        '__header__', 'iid', 'uid', '__bgColor', '__smartColor', '__bgPos', 'externalRelPath', 'fieldInstances', 'layerInstances', '__neighbours'
    ]).renames([
        'identifier', 'name', 'worldX', 'x', 'worldY', 'y', 'worldDepth', 'depth', 'pxWid', 'width', 'pxHei', 'height',
        'bgRelPath', 'bgImage', 'bgPivotX', 'bgAnchorX', 'bgPivotY', 'bgAnchorY'
    ]).drops(['useAutoIdentifier']).withDefaults([
        'worldDepth', 0, 'seed', null, 'bgColor', null, 'useAutoIdentifier', false, 'bgRelPath', null, 'bgPos', null,
        'bgPivotX', 0.5, 'bgPivotY', 0.5
    ]);

    public static final layer = new Kind([
        '__identifier', '__type', '__cWid', '__cHei', '__gridSize', '__opacity', '__pxTotalOffsetX', '__pxTotalOffsetY',
        '__tilesetDefUid', '__tilesetRelPath', 'iid', 'levelId', 'layerDefUid', 'pxOffsetX', 'pxOffsetY', 'visible',
        'optionalRules', 'intGridCsv', 'autoLayerTiles', 'seed', 'overrideTilesetUid', 'gridTiles', 'entityInstances'
    ]).handles([
        '__identifier', '__type', '__cWid', '__cHei', '__gridSize', '__opacity', '__pxTotalOffsetX', '__pxTotalOffsetY',
        '__tilesetDefUid', '__tilesetRelPath', 'iid', 'levelId', 'layerDefUid', 'optionalRules', 'intGridCsv', 'autoLayerTiles',
        'gridTiles', 'entityInstances'
    ]).renames(['pxOffsetX', 'offsetX', 'pxOffsetY', 'offsetY', 'overrideTilesetUid', 'tileset']).refers(['overrideTilesetUid', 'tileset']).withDefaults([
        'pxOffsetX', 0, 'pxOffsetY', 0, 'visible', true, 'overrideTilesetUid', null
    ]);

}

private class Conversion {

    function fail(message:String):Dynamic {

        throw 'levels: $message';

    }

    inline function object(value:Dynamic):LevelsJsonObject {

        return (value is LevelsJsonObject) ? (value : LevelsJsonObject) : null;

    }

    inline function list(value:Dynamic):Array<Dynamic> {

        return (value is Array) ? (value : Array<Dynamic>) : [];

    }

    function sortedExtraKeys(source:LevelsJsonObject, known:Array<String>):Array<String> {

        final extra = [for (key in source.keys) if (known.indexOf(key) == -1) key];
        extra.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
        return extra;

    }

    /** `"#RRGGBB"` as a number, or null. */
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

    /** A color made brighter, the way LDtk does it. */
    function toWhite(color:Int, ratio:Float):Int {

        final r = (color >> 16) & 0xFF;
        final g = (color >> 8) & 0xFF;
        final b = color & 0xFF;
        return (Math.round(r + (255 - r) * ratio) << 16) | (Math.round(g + (255 - g) * ratio) << 8) | Math.round(b + (255 - b) * ratio);

    }

    /** A text as LDtk keeps it in the values of its editor. */
    function escape(text:String):String {

        return StringTools.replace(StringTools.replace(text, '\\', '\\\\'), '\n', '\\n');

    }

    function unescape(text:String):String {

        final out = new StringBuf();
        var i = 0;
        while (i < text.length) {
            final char = text.charAt(i);
            if (char == '\\' && i + 1 < text.length) {
                final next = text.charAt(i + 1);
                if (next == '\\') {
                    out.add('\\');
                    i += 2;
                    continue;
                }
                if (next == 'n') {
                    out.add('\n');
                    i += 2;
                    continue;
                }
            }
            out.add(char);
            i++;
        }
        return out.toString();

    }

    /** A float with three decimals at most, as LDtk writes them. */
    function float3(value:Float):Float {

        return Math.round(value * 1000) / 1000;

    }

    function ceilDiv(size:Int, cell:Int):Int {

        return cell > 0 ? Math.ceil(size / cell) : 0;

    }

}

private class Importer extends Conversion {

    final newId:Void->String;

    /** The id of each definition, by its number in the LDtk file. */
    final ids:Map<String,Map<Int,String>> = [
        'tileset' => new Map(), 'enum' => new Map(), 'entity' => new Map(), 'layer' => new Map(), 'group' => new Map()
    ];

    /** The definition of each field of LDtk, by its number. */
    final fieldDefs:Map<Int,LevelsJsonObject> = new Map();

    final layerDefs:Map<Int,LevelsJsonObject> = new Map();

    final entityDefs:Map<Int,LevelsJsonObject> = new Map();

    final externalLevel:(relPath:String)->LevelsJsonObject;

    final leftOut:Array<String>;

    public function new(newId:Void->String, externalLevel:(relPath:String)->LevelsJsonObject, ?leftOut:Array<String>) {

        this.newId = newId;
        this.externalLevel = externalLevel;
        this.leftOut = leftOut;

    }

    public function run(ldtk:LevelsJsonObject):LevelsJsonObject {

        final defs = object(ldtk.get('defs'));
        if (defs == null) fail('this is not the JSON of an LDtk project (no "defs")');

        // Older versions name and store things another way, and are not converted
        if (ldtk.get('defaultGridSize') != null) projectGrid = ldtk.get('defaultGridSize');
        final jsonVersion:String = ldtk.get('jsonVersion');
        if (jsonVersion == null || !StringTools.startsWith(jsonVersion, LevelsFormat.LDTK_SERIES + '.')) {
            fail('this project was saved by LDtk ' + (jsonVersion != null ? jsonVersion : 'of an unknown version')
                + ': only projects of LDtk ${LevelsFormat.LDTK_SERIES} are converted. Open it in LDtk ${LevelsFormat.LDTK_VERSION} and save it first');
        }

        // Ids first: definitions name each other in any order
        for (item in LevelsFormat.items(defs.get('tilesets'))) ids.get('tileset').set(item.get('uid'), newId());
        for (item in LevelsFormat.items(defs.get('enums'))) ids.get('enum').set(item.get('uid'), newId());
        for (item in LevelsFormat.items(defs.get('externalEnums'))) ids.get('enum').set(item.get('uid'), newId());
        for (item in LevelsFormat.items(defs.get('entities'))) {
            ids.get('entity').set(item.get('uid'), newId());
            entityDefs.set(item.get('uid'), item);
            for (field in LevelsFormat.items(item.get('fieldDefs'))) fieldDefs.set(field.get('uid'), field);
        }
        for (item in LevelsFormat.items(defs.get('layers'))) {
            ids.get('layer').set(item.get('uid'), newId());
            layerDefs.set(item.get('uid'), item);
            for (group in LevelsFormat.items(item.get('autoRuleGroups'))) ids.get('group').set(group.get('uid'), newId());
        }
        for (field in LevelsFormat.items(defs.get('levelFields'))) fieldDefs.set(field.get('uid'), field);

        final doc = new LevelsJsonObject();
        doc.set('levels', LevelsFormat.VERSION);
        doc.set('id', ldtk.get('iid'));

        copyIn(ldtk, Kinds.root, doc);
        // A setting of the world, even when LDtk keeps a single world at the root
        doc.remove('rulesReadNeighbours');
        final external = ldtk.get('externalLevels') == true;
        if (external) doc.set('externalLevels', true);

        doc.set('tilesets', [for (item in LevelsFormat.items(defs.get('tilesets'))) definition(item, Kinds.tileset, 'tileset')]);
        final enums = LevelsFormat.items(defs.get('enums')).concat(LevelsFormat.items(defs.get('externalEnums')));
        doc.set('enums', [for (item in enums) definition(item, Kinds.enumDef, 'enum')]);
        doc.set('entities', [for (item in LevelsFormat.items(defs.get('entities'))) entityDef(item)]);
        doc.set('layers', [for (item in LevelsFormat.items(defs.get('layers'))) layerDef(item)]);
        doc.set('levelFields', [for (item in LevelsFormat.items(defs.get('levelFields'))) fieldDef(item)]);

        final worlds:Array<Dynamic> = [];
        final ldtkWorlds = LevelsFormat.items(ldtk.get('worlds'));
        if (ldtkWorlds.length > 0) {
            for (item in ldtkWorlds) worlds.push(world(item, item.get('iid'), external));
        }
        else {
            // A file with a single world keeps its settings at the root
            final single = new LevelsJsonObject();
            single.set('identifier', 'World');
            for (key in ['defaultLevelWidth', 'defaultLevelHeight', 'worldGridWidth', 'worldGridHeight', 'worldLayout', 'rulesReadNeighbours']) {
                if (ldtk.exists(key)) single.set(key, ldtk.get(key));
            }
            single.set('levels', ldtk.get('levels'));
            worlds.push(world(single, ldtk.get('dummyWorldIid'), external));
        }
        doc.set('worlds', worlds);

        final shape = new SchemaShape();
        for (item in LevelsFormat.items(defs.get('tilesets'))) {
            if (item.get('embedAtlas') != null) shape.embedded.set(ids.get('tileset').get(item.get('uid')), true);
        }
        // (LDtk lets a level draw a layer with another tileset: said the way a file is written now)
        return LevelsFormat.layout(LevelsFormat.withoutNamedTilesets(shape.toSchema(doc), leftOut));

    }

    /** Copies the keys of an LDtk object that are plain values, without the ones equal to their default. */
    function copyIn(source:LevelsJsonObject, kind:Kind, out:LevelsJsonObject):Void {

        final keys = kind.order.concat(sortedExtraKeys(source, kind.order));
        for (key in keys) {
            if (kind.handled.exists(key) || kind.dropped.exists(key) || !source.exists(key)) continue;
            var value:Dynamic = source.get(key);
            final ref = kind.refs.get(key);
            if (ref != null) value = idOf(ref, value);
            else value = refsIn(LevelsJson.copy(value));
            if (kind.defaults.exists(key) && LevelsJson.equal(value, kind.defaults.get(key))) continue;
            out.set(kind.nameOf(key), value);
        }

    }

    function idOf(kind:String, uid:Dynamic):Dynamic {

        if (uid == null) return null;
        final id = ids.get(kind).get(uid);
        if (id == null) fail('nothing has the number $uid among the definitions ($kind)');
        return id;

    }

    /** In a copied value, the tileset a rectangle of tiles names becomes its id. */
    function refsIn(value:Dynamic):Dynamic {

        if (value is LevelsJsonObject) {
            final item:LevelsJsonObject = value;
            for (key in item.keys) {
                if (key == 'tilesetUid' && (item.get(key) is Int)) item.set(key, idOf('tileset', item.get(key)));
                else refsIn(item.get(key));
            }
        }
        else if (value is Array) {
            final array:Array<Dynamic> = value;
            for (item in array) refsIn(item);
        }
        return value;

    }

    function definition(item:LevelsJsonObject, kind:Kind, idKind:String):LevelsJsonObject {

        final out = new LevelsJsonObject();
        out.set('id', ids.get(idKind).get(item.get('uid')));
        copyIn(item, kind, out);
        return out;

    }

    function entityDef(item:LevelsJsonObject):LevelsJsonObject {

        final out = definition(item, Kinds.entityDef, 'entity');
        out.set('fields', [for (field in LevelsFormat.items(item.get('fieldDefs'))) fieldDef(field)]);
        return out;

    }

    function fieldDef(item:LevelsJsonObject):LevelsJsonObject {

        final out = new LevelsJsonObject();
        out.set('name', item.get('identifier'));
        // "F_Enum(12)" names its enum by number
        final type:String = item.get('type');
        if (StringTools.startsWith(type, 'F_Enum(')) {
            out.set('type', 'F_Enum');
            out.set('enum', idOf('enum', Std.parseInt(type.substring(7, type.length - 1))));
        }
        else out.set('type', type);
        copyIn(item, Kinds.fieldDef, out);
        return out;

    }

    function layerDef(item:LevelsJsonObject):LevelsJsonObject {

        final out = definition(item, Kinds.layerDef, 'layer');
        // (a value of a grid layer and a group of values have a name, like every other definition)
        for (key in ['intGridValues', 'intGridValuesGroups']) {
            if (out.exists(key)) out.set(key, LevelsFormat.renamedKey(out.get(key), 'identifier', 'name'));
        }
        if (item.get('biomeFieldUid') != null) {
            final field = fieldDefs.get(item.get('biomeFieldUid'));
            if (field != null) out.set('biomeField', field.get('identifier'));
        }
        if (item.get('type') == 'IntGrid' && item.get('intGridSourceLayerDefUid') != null) {
            // Its cells are those of another IntGrid layer, cut smaller
            if (out.exists('source')) fail('layer ${item.get('identifier')} both reads a layer for its rules and copies one');
            out.set('source', idOf('layer', item.get('intGridSourceLayerDefUid')));
        }
        final groups:Array<Dynamic> = [];
        for (group in LevelsFormat.items(item.get('autoRuleGroups'))) {
            final outGroup = new LevelsJsonObject();
            outGroup.set('id', ids.get('group').get(group.get('uid')));
            copyIn(group, Kinds.ruleGroup, outGroup);
            final rules:Array<Dynamic> = [];
            for (rule in LevelsFormat.items(group.get('rules'))) {
                final outRule = new LevelsJsonObject();
                // The random draws of a rule start from this number
                outRule.set('seed', rule.get('uid'));
                copyIn(rule, Kinds.rule, outRule);
                rules.push(outRule);
            }
            outGroup.set('rules', rules);
            groups.push(outGroup);
        }
        if (groups.length > 0) out.set('ruleGroups', groups);
        return out;

    }

    function world(item:LevelsJsonObject, id:String, external:Bool):LevelsJsonObject {

        final out = new LevelsJsonObject();
        out.set('id', id);
        copyIn(item, Kinds.world, out);
        // The rules of LDtk do not read the level next to their own: a project that comes
        // from it keeps the tiles it shows there, unless it says otherwise
        if (item.get('rulesReadNeighbours') == true) out.remove('rulesReadNeighbours');
        else out.set('rulesReadNeighbours', false);
        out.set('levels', [for (level in LevelsFormat.items(item.get('levels'))) this.level(level, external)]);
        return out;

    }

    function level(item:LevelsJsonObject, external:Bool):LevelsJsonObject {

        if (item.get('layerInstances') == null) {
            // LDtk saved this level in a file of its own
            final relPath:String = item.get('externalRelPath');
            final loaded = relPath != null && externalLevel != null ? externalLevel(relPath) : null;
            if (loaded == null || loaded.get('layerInstances') == null) fail('level ${item.get('identifier')} is in a file of its own that was not given ($relPath)');
            item = loaded;
        }

        final out = new LevelsJsonObject();
        out.set('id', item.get('iid'));
        copyIn(item, Kinds.level, out);
        if (external) out.set('external', true);
        pointGrid = projectGrid;
        final fields = fieldValues(item.get('fieldInstances'));
        if (fields.keys.length > 0) out.set('fields', fields);

        final layers:Array<Dynamic> = [];
        for (layer in LevelsFormat.items(item.get('layerInstances'))) layers.push(this.layer(layer, item));
        out.set('layers', layers);
        return out;

    }

    function layer(item:LevelsJsonObject, level:LevelsJsonObject):LevelsJsonObject {

        final def = layerDefs.get(item.get('layerDefUid'));
        if (def == null) fail('a layer of level ${level.get('identifier')} has no definition');

        final out = new LevelsJsonObject();
        out.set('layer', idOf('layer', item.get('layerDefUid')));
        out.set('id', item.get('iid'));
        out.set('seed', item.get('seed'));
        copyIn(item, Kinds.layer, out);
        out.remove('seed');
        out.set('seed', item.get('seed'));

        final optional = list(item.get('optionalRules'));
        if (optional.length > 0) out.set('optionalRules', [for (uid in optional) idOf('group', uid)]);

        // The grid, one row of cells per line
        final cells = list(item.get('intGridCsv'));
        if (def.get('type') == 'IntGrid' && cells.length > 0 && def.get('intGridSourceLayerDefUid') == null) {
            final gridSize:Int = def.get('gridSize');
            final cols = ceilDiv(level.get('pxWid'), gridSize);
            final rows = ceilDiv(level.get('pxHei'), gridSize);
            if (cells.length != cols * rows) fail('the grid of a layer of level ${level.get('identifier')} has ${cells.length} cells, ${cols * rows} were expected');
            final outRows:Array<Dynamic> = [];
            for (y in 0...rows) outRows.push(cells.slice(y * cols, (y + 1) * cols));
            out.set('cells', outRows);
        }

        // Placed tiles: the cell, the tile and how it is flipped
        final tiles = LevelsFormat.items(item.get('gridTiles'));
        if (tiles.length > 0) {
            final gridSize:Int = def.get('gridSize');
            final outTiles:Array<Dynamic> = [];
            for (tile in tiles) {
                final px:Array<Dynamic> = tile.get('px');
                final outTile = new LevelsJsonObject();
                outTile.set('x', Std.int(px[0] / gridSize));
                outTile.set('y', Std.int(px[1] / gridSize));
                outTile.set('t', tile.get('t'));
                if (tile.get('f') != 0) outTile.set('f', tile.get('f'));
                outTiles.push(outTile);
            }
            sortTiles(outTiles);
            out.set('tiles', outTiles);
        }

        final entities = LevelsFormat.items(item.get('entityInstances'));
        pointGrid = def.get('gridSize');
        if (entities.length > 0) out.set('entities', [for (entity in entities) this.entity(entity)]);
        return out;

    }

    /** By row then by column. Tiles of a same cell keep their order: they are stacked. */
    function sortTiles(tiles:Array<Dynamic>):Void {

        final indexed = [for (i in 0...tiles.length) { index: i, tile: (tiles[i] : LevelsJsonObject) }];
        indexed.sort((a, b) -> {
            final ay:Int = a.tile.get('y');
            final by:Int = b.tile.get('y');
            if (ay != by) return ay - by;
            final ax:Int = a.tile.get('x');
            final bx:Int = b.tile.get('x');
            if (ax != bx) return ax - bx;
            return a.index - b.index;
        });
        for (i in 0...indexed.length) tiles[i] = indexed[i].tile;

    }

    function entity(item:LevelsJsonObject):LevelsJsonObject {

        final def = entityDefs.get(item.get('defUid'));
        if (def == null) fail('entity ${item.get('iid')} has no definition');

        final out = new LevelsJsonObject();
        out.set('id', item.get('iid'));
        out.set('type', idOf('entity', item.get('defUid')));
        final px:Array<Dynamic> = item.get('px');
        out.set('x', px[0]);
        out.set('y', px[1]);
        if (item.get('width') != def.get('width')) out.set('width', item.get('width'));
        if (item.get('height') != def.get('height')) out.set('height', item.get('height'));
        final fields = fieldValues(item.get('fieldInstances'));
        if (fields.keys.length > 0) out.set('fields', fields);
        for (key in sortedExtraKeys(item, ['__identifier', '__grid', '__pivot', '__tags', '__tile', '__smartColor', 'iid', 'width', 'height', 'defUid', 'px', 'fieldInstances', '__worldX', '__worldY'])) {
            out.set(key, refsIn(LevelsJson.copy(item.get(key))));
        }
        return out;

    }

    /**
     * The values someone entered, by name of field. A field left at its
     * default is not there.
     */
    var projectGrid:Int = 16;

    /** The size of a cell where the points being read are: the grid of the layer of an entity, the one of the project for a level. */
    var pointGrid:Int = 16;

    function fieldValues(instances:Dynamic):LevelsJsonObject {

        final out = new LevelsJsonObject();
        for (instance in LevelsFormat.items(instances)) {
            final def = fieldDefs.get(instance.get('defUid'));
            if (def == null) continue;
            final type:String = def.get('type');
            final values = [for (entry in list(instance.get('realEditorValues'))) entered(entry, type)];
            if (def.get('isArray') == true) {
                if (values.length > 0) out.set(def.get('identifier'), values);
            }
            else if (values.length > 0 && values[0] != null) {
                out.set(def.get('identifier'), values[0]);
            }
        }
        return out;

    }

    function entered(entry:Dynamic, type:String):Dynamic {

        final item = object(entry);
        if (item == null) return null;
        final params = list(item.get('params'));
        if (params.length == 0) return null;
        final value:Dynamic = params[0];
        if (type == 'F_Color' && (value is Int)) return intToColor(value);
        // LDtk writes a point as "cx,cy", in cells: the file holds pixels from the corner of the level
        if (type == 'F_Point' && (value is String)) {
            final parts = (value : String).split(',');
            if (parts.length == 2) {
                final point = new LevelsJsonObject();
                point.set('x', Std.parseInt(parts[0]) * pointGrid);
                point.set('y', Std.parseInt(parts[1]) * pointGrid);
                return point;
            }
        }
        // And a tile as "x,y,w,h", in pixels of the image of its tileset
        if (type == 'F_Tile' && (value is String)) {
            final parts = (value : String).split(',');
            if (parts.length == 4) {
                final tile = new LevelsJsonObject();
                final keys = ['x', 'y', 'w', 'h'];
                for (i in 0...4) tile.set(keys[i], Std.parseInt(parts[i]));
                return tile;
            }
        }
        // LDtk keeps the line breaks of a text escaped: the file holds the text itself
        if ((type == 'F_String' || type == 'F_Text' || type == 'F_Path') && (value is String)) return unescape(value);
        return value;

    }

}

private class Exporter extends Conversion {

    var nextUid = 1;

    /**
     * The numbers rules have: the random draws of a rule start from its
     * number, so a rule keeps it and nothing else takes it.
     */
    final ruleSeeds = new Map<Int,Bool>();

    final givenRuleSeeds = new Map<Int,Bool>();

    function newUid():Int {

        while (ruleSeeds.exists(nextUid)) nextUid++;
        return nextUid++;

    }

    /**
     * The number after every number given.
     */
    function lastUid():Int {

        var last = nextUid;
        for (seed in ruleSeeds.keys()) if (seed >= last) last = seed + 1;
        return last;

    }

    function ruleUid(rule:LevelsJsonObject):Int {

        final seed:Dynamic = rule.get('seed');
        if ((seed is Int) && !givenRuleSeeds.exists(seed)) {
            givenRuleSeeds.set(seed, true);
            return seed;
        }
        // No number, or the number of another rule: a new one
        final uid = newUid();
        givenRuleSeeds.set(uid, true);
        ruleSeeds.set(uid, true);
        return uid;

    }

    function reserveRuleSeeds(doc:LevelsJsonObject):Void {

        for (layer in LevelsFormat.items(doc.get('layers'))) {
            for (group in LevelsFormat.items(layer.get('ruleGroups'))) {
                for (rule in LevelsFormat.items(group.get('rules'))) {
                    final seed:Dynamic = rule.get('seed');
                    if (seed is Int) ruleSeeds.set(seed, true);
                }
            }
        }

    }

    /** The number given to each definition, by its id. */
    final uids:Map<String,Map<String,Int>> = [
        'tileset' => new Map(), 'enum' => new Map(), 'entity' => new Map(), 'layer' => new Map(), 'group' => new Map()
    ];

    final tilesets:Map<String,LevelsJsonObject> = new Map();

    final enums:Map<String,LevelsJsonObject> = new Map();

    final entityDefs:Map<String,LevelsJsonObject> = new Map();

    final layerDefs:Map<String,LevelsJsonObject> = new Map();

    /** The number given to each field of a type of entity (`entity id/name`) and of the levels (`/name`). */
    final fieldUids:Map<String,Int> = new Map();

    /** Where each entity is: what a reference to it holds. */
    final entityPlaces:Map<String,LevelsJsonObject> = new Map();

    var doc:LevelsJsonObject;

    var flags:Array<Dynamic> = [];

    var defaultLevelBgColor = '#696A79';

    public function new() {}

    public function run(doc:LevelsJsonObject):LevelsJsonObject {

        if (!LevelsFormat.isLevels(doc)) fail('this is not a levels document (no "levels" version)');
        LevelsFormat.upgrade(doc);
        // LDtk has one image per tileset and one tileset per layer: what a layer draws with another image is left out
        doc = LevelsFormat.withOneImagePerTileset(doc);
        doc = new SchemaShape().toDefs(doc);
        this.doc = doc;
        final version:Int = doc.get('levels');
        if (version > LevelsFormat.VERSION) fail('this file has version $version, this version of the plugin reads up to ${LevelsFormat.VERSION}');

        if (doc.exists('levelBgColor')) defaultLevelBgColor = doc.get('levelBgColor');

        // Numbers first: definitions name each other in any order
        reserveRuleSeeds(doc);
        for (item in LevelsFormat.items(doc.get('tilesets'))) number('tileset', item, tilesets);
        for (item in LevelsFormat.items(doc.get('enums'))) number('enum', item, enums);
        for (item in LevelsFormat.items(doc.get('entities'))) {
            number('entity', item, entityDefs);
            for (field in LevelsFormat.items(item.get('fields'))) fieldUids.set(item.get('id') + '/' + field.get('name'), newUid());
        }
        for (item in LevelsFormat.items(doc.get('layers'))) {
            number('layer', item, layerDefs);
            for (group in LevelsFormat.items(item.get('ruleGroups'))) uids.get('group').set(group.get('id'), newUid());
        }
        for (field in LevelsFormat.items(doc.get('levelFields'))) fieldUids.set('/' + field.get('name'), newUid());

        final worlds = LevelsFormat.items(doc.get('worlds'));
        for (world in worlds) {
            for (level in LevelsFormat.items(world.get('levels'))) {
                if (level.exists('file')) fail('level ${level.get('id')} is in a file of its own: give the document with its levels read');
                for (layer in LevelsFormat.items(level.get('layers'))) {
                    for (entity in LevelsFormat.items(layer.get('entities'))) {
                        final place = new LevelsJsonObject();
                        place.set('entityIid', entity.get('id'));
                        place.set('layerIid', layer.get('id'));
                        place.set('levelIid', level.get('id'));
                        place.set('worldIid', world.get('id'));
                        entityPlaces.set(entity.get('id'), place);
                    }
                }
            }
        }

        final out = new LevelsJsonObject();
        final values = new LevelsJsonObject();
        copyOut(doc, Kinds.root, values);
        final multiWorlds = worlds.length != 1;
        // What LDtk does for a project made today
        flags = multiWorlds ? ['MultiWorlds', 'UseMultilinesType'] : ['UseMultilinesType'];
        values.set('flags', flags.copy());

        final header = new LevelsJsonObject();
        header.set('fileType', 'LDtk Project JSON');
        header.set('app', 'LDtk');
        header.set('doc', 'https://ldtk.io/json');
        header.set('schema', 'https://ldtk.io/files/JSON_SCHEMA.json');
        header.set('appAuthor', "Sebastien 'deepnight' Benard");
        header.set('appVersion', LevelsFormat.LDTK_VERSION);
        header.set('url', 'https://ldtk.io');
        values.set('__header__', header);
        values.set('iid', doc.get('id'));
        values.set('jsonVersion', LevelsFormat.LDTK_VERSION);
        values.set('externalLevels', false);

        final defs = new LevelsJsonObject();
        defs.set('layers', [for (item in LevelsFormat.items(doc.get('layers'))) layerDef(item)]);
        defs.set('entities', [for (item in LevelsFormat.items(doc.get('entities'))) entityDef(item)]);
        defs.set('tilesets', [for (item in LevelsFormat.items(doc.get('tilesets'))) tileset(item)]);
        final ownEnums:Array<Dynamic> = [];
        final externalEnums:Array<Dynamic> = [];
        for (item in LevelsFormat.items(doc.get('enums'))) {
            (item.get('externalRelPath') != null ? externalEnums : ownEnums).push(definition(item, Kinds.enumDef, 'enum'));
        }
        defs.set('enums', ownEnums);
        defs.set('externalEnums', externalEnums);
        defs.set('levelFields', [for (item in LevelsFormat.items(doc.get('levelFields'))) fieldDef(item, '')]);
        values.set('defs', defs);

        final outWorlds:Array<LevelsJsonObject> = [for (item in worlds) world(item)];
        if (multiWorlds) {
            for (key in ['worldLayout', 'worldGridWidth', 'worldGridHeight', 'defaultLevelWidth', 'defaultLevelHeight']) values.set(key, null);
            values.set('levels', []);
            values.set('worlds', outWorlds);
            values.set('dummyWorldIid', doc.get('id'));
        }
        else {
            final single = outWorlds[0];
            for (key in ['worldLayout', 'worldGridWidth', 'worldGridHeight', 'defaultLevelWidth', 'defaultLevelHeight']) values.set(key, single.get(key));
            if (single.exists('rulesReadNeighbours')) values.set('rulesReadNeighbours', single.get('rulesReadNeighbours'));
            values.set('levels', single.get('levels'));
            values.set('worlds', []);
            values.set('dummyWorldIid', single.get('iid'));
        }
        values.set('toc', tableOfContent(worlds));
        values.set('nextUid', lastUid());

        ordered(values, Kinds.root, out);
        return out;

    }

    function number(kind:String, item:LevelsJsonObject, into:Map<String,LevelsJsonObject>):Void {

        final id:String = item.get('id');
        if (id == null) fail('a definition has no id ($kind ${item.get('name')})');
        if (uids.get(kind).exists(id)) fail('two definitions have the id $id ($kind)');
        uids.get(kind).set(id, newUid());
        into.set(id, item);

    }

    function hasFlag(flag:String):Bool {

        return flags.indexOf(flag) != -1;

    }

    /** The keys of `values` in the order LDtk writes them, then the ones it does not know. */
    function ordered(values:LevelsJsonObject, kind:Kind, out:LevelsJsonObject):LevelsJsonObject {

        for (key in kind.order) {
            if (values.exists(key)) out.set(key, values.get(key));
        }
        for (key in sortedExtraKeys(values, kind.order)) out.set(key, values.get(key));
        return out;

    }

    /** Gives back the plain keys of an LDtk object, with the defaults a `.levels` file leaves out. */
    function copyOut(source:LevelsJsonObject, kind:Kind, out:LevelsJsonObject):Void {

        final known:Array<String> = [];
        for (key in kind.order) {
            if (kind.handled.exists(key)) continue;
            final name = kind.nameOf(key);
            known.push(name);
            var value:Dynamic;
            if (source.exists(name)) {
                value = source.get(name);
                final ref = kind.refs.get(key);
                if (ref != null) value = uidOf(ref, value);
                else value = refsOut(LevelsJson.copy(value));
            }
            else if (kind.defaults.exists(key)) value = LevelsJson.copy(kind.defaults.get(key));
            else continue;
            out.set(key, value);
        }

    }

    /** The keys of a `.levels` object the conversion does not know: kept as they are. */
    function copyUnknown(source:LevelsJsonObject, kind:Kind, own:Array<String>, out:LevelsJsonObject):Void {

        final known = own.copy();
        for (key in kind.order) known.push(kind.nameOf(key));
        for (key in sortedExtraKeys(source, known)) out.set(key, refsOut(LevelsJson.copy(source.get(key))));

    }

    function uidOf(kind:String, id:Dynamic):Dynamic {

        if (id == null) return null;
        final uid = uids.get(kind).get(id);
        if (uid == null) fail('nothing has the id $id among the definitions ($kind)');
        return uid;

    }

    function refsOut(value:Dynamic):Dynamic {

        if (value is LevelsJsonObject) {
            final item:LevelsJsonObject = value;
            for (key in item.keys) {
                if (key == 'tilesetUid' && (item.get(key) is String)) item.set(key, uidOf('tileset', item.get(key)));
                else refsOut(item.get(key));
            }
        }
        else if (value is Array) {
            final array:Array<Dynamic> = value;
            for (item in array) refsOut(item);
        }
        return value;

    }

    function definition(item:LevelsJsonObject, kind:Kind, idKind:String):LevelsJsonObject {

        final values = new LevelsJsonObject();
        copyOut(item, kind, values);
        values.set('uid', uids.get(idKind).get(item.get('id')));
        copyUnknown(item, kind, ['id'], values);
        return ordered(values, kind, new LevelsJsonObject());

    }

    function tileset(item:LevelsJsonObject):LevelsJsonObject {

        final out = definition(item, Kinds.tileset, 'tileset');
        final values = new LevelsJsonObject();
        for (key in out.keys) values.set(key, out.get(key));
        values.set('__cWid', tilesetCols(item));
        values.set('__cHei', tilesetRows(item));
        values.set('cachedPixelData', null);
        return ordered(values, Kinds.tileset, new LevelsJsonObject());

    }

    function tilesetCols(tileset:LevelsJsonObject):Int {

        // No image, no tile
        if (tileset.get('image') == null) return 0;
        final padding:Int = tileset.exists('padding') ? tileset.get('padding') : 0;
        final spacing:Int = tileset.exists('spacing') ? tileset.get('spacing') : 0;
        return ceilDiv((tileset.get('pxWid') : Int) - padding * 2, (tileset.get('tileSize') : Int) + spacing);

    }

    function tilesetRows(tileset:LevelsJsonObject):Int {

        if (tileset.get('image') == null) return 0;
        final padding:Int = tileset.exists('padding') ? tileset.get('padding') : 0;
        final spacing:Int = tileset.exists('spacing') ? tileset.get('spacing') : 0;
        return ceilDiv((tileset.get('pxHei') : Int) - padding * 2, (tileset.get('tileSize') : Int) + spacing);

    }

    function entityDef(item:LevelsJsonObject):LevelsJsonObject {

        final values = new LevelsJsonObject();
        copyOut(item, Kinds.entityDef, values);
        values.set('uid', uids.get('entity').get(item.get('id')));
        values.set('fieldDefs', [for (field in LevelsFormat.items(item.get('fields'))) fieldDef(field, item.get('id'))]);
        copyUnknown(item, Kinds.entityDef, ['id', 'fields'], values);
        return ordered(values, Kinds.entityDef, new LevelsJsonObject());

    }

    function fieldDef(item:LevelsJsonObject, owner:String):LevelsJsonObject {

        final values = new LevelsJsonObject();
        copyOut(item, Kinds.fieldDef, values);
        values.set('uid', fieldUids.get(owner + '/' + item.get('name')));
        values.set('type', ldtkFieldType(item));
        values.set('__type', fieldTypeName(item));
        copyUnknown(item, Kinds.fieldDef, ['type', 'enum'], values);
        return ordered(values, Kinds.fieldDef, new LevelsJsonObject());

    }

    function ldtkFieldType(field:LevelsJsonObject):String {

        final type:String = field.get('type');
        return type == 'F_Enum' ? 'F_Enum(' + uidOf('enum', field.get('enum')) + ')' : type;

    }

    /** The type of a field as the games read it (`__type`). */
    function fieldTypeName(field:LevelsJsonObject):String {

        final name = switch (field.get('type') : String) {
            case 'F_Int': 'Int';
            case 'F_Float': 'Float';
            case 'F_String': 'String';
            case 'F_Text': hasFlag('UseMultilinesType') ? 'Multilines' : 'String';
            case 'F_Bool': 'Bool';
            case 'F_Color': 'Color';
            case 'F_Point': 'Point';
            case 'F_Path': 'FilePath';
            case 'F_EntityRef': 'EntityRef';
            case 'F_Tile': 'Tile';
            case 'F_Enum':
                final enumDef = enums.get(field.get('enum'));
                enumDef == null ? 'Unknown' : (enumDef.get('externalRelPath') != null ? 'ExternEnum.' : 'LocalEnum.') + enumDef.get('name');
            default: 'Unknown';
        }
        return field.get('isArray') == true ? 'Array<$name>' : name;

    }

    function layerDef(item:LevelsJsonObject):LevelsJsonObject {

        final values = new LevelsJsonObject();
        copyOut(item, Kinds.layerDef, values);
        for (key in ['intGridValues', 'intGridValuesGroups']) {
            if (values.exists(key)) values.set(key, LevelsFormat.renamedKey(values.get(key), 'name', 'identifier'));
        }
        values.set('uid', uids.get('layer').get(item.get('id')));
        values.set('__type', item.get('type'));
        values.set('biomeFieldUid', item.get('biomeField') != null ? fieldUids.get('/' + item.get('biomeField')) : null);
        // Only a grid layer has this key
        if (item.get('type') == 'IntGrid') {
            // What a grid layer names as its source is the layer it is made from, not one its rules read
            values.set('intGridSourceLayerDefUid', uidOf('layer', item.get('source')));
            values.set('autoSourceLayerDefUid', null);
        }
        final groups:Array<Dynamic> = [];
        for (group in LevelsFormat.items(item.get('ruleGroups'))) {
            final groupValues = new LevelsJsonObject();
            copyOut(group, Kinds.ruleGroup, groupValues);
            groupValues.set('uid', uids.get('group').get(group.get('id')));
            final rules:Array<Dynamic> = [];
            for (rule in LevelsFormat.items(group.get('rules'))) {
                final ruleValues = new LevelsJsonObject();
                copyOut(rule, Kinds.rule, ruleValues);
                ruleValues.set('uid', ruleUid(rule));
                copyUnknown(rule, Kinds.rule, ['seed'], ruleValues);
                rules.push(ordered(ruleValues, Kinds.rule, new LevelsJsonObject()));
            }
            groupValues.set('rules', rules);
            copyUnknown(group, Kinds.ruleGroup, ['id'], groupValues);
            groups.push(ordered(groupValues, Kinds.ruleGroup, new LevelsJsonObject()));
        }
        values.set('autoRuleGroups', groups);
        copyUnknown(item, Kinds.layerDef, ['id', 'ruleGroups', 'biomeField'], values);
        return ordered(values, Kinds.layerDef, new LevelsJsonObject());

    }

    function world(item:LevelsJsonObject):LevelsJsonObject {

        final values = new LevelsJsonObject();
        copyOut(item, Kinds.world, values);
        values.set('iid', item.get('id'));
        final levels = LevelsFormat.items(item.get('levels'));
        final layout:String = values.get('worldLayout');
        final free = layout == 'Free' || layout == 'GridVania';
        // Numbers of the levels first: a layer holds the one of its level
        final levelUids = [for (level in levels) newUid()];
        values.set('levels', [for (i in 0...levels.length) level(levels[i], levelUids[i], item, levels, free)]);
        if (!free) {
            for (level in LevelsFormat.items(values.get('levels'))) {
                level.set('worldX', -1);
                level.set('worldY', -1);
            }
        }
        copyUnknown(item, Kinds.world, ['id'], values);
        // What a `.levels` file does by default is not what LDtk does: said in the LDtk file
        if (item.get('rulesReadNeighbours') == false) values.remove('rulesReadNeighbours');
        else values.set('rulesReadNeighbours', true);
        return ordered(values, Kinds.world, new LevelsJsonObject());

    }

    function level(item:LevelsJsonObject, uid:Int, world:LevelsJsonObject, siblings:Array<LevelsJsonObject>, free:Bool):LevelsJsonObject {

        final values = new LevelsJsonObject();
        copyOut(item, Kinds.level, values);
        values.set('iid', item.get('id'));
        values.set('uid', uid);
        values.set('externalRelPath', null);

        final levelFields = LevelsFormat.items(doc.get('levelFields'));
        pointGrid = doc.exists('defaultGridSize') ? doc.get('defaultGridSize') : 16;
        final entered = object(item.get('fields'));
        final instances = [for (field in levelFields) fieldInstance(field, '', entered)];
        values.set('fieldInstances', instances.map(instance -> instance.json));

        final bgColor:Int = colorToInt(item.get('bgColor') != null ? item.get('bgColor') : defaultLevelBgColor);
        values.set('__bgColor', intToColor(bgColor));
        var smart:Null<Int> = null;
        for (instance in instances) {
            if (instance.smartColor != null) {
                smart = instance.smartColor;
                break;
            }
        }
        values.set('__smartColor', intToColor(toWhite(smart != null ? smart : bgColor, 0.45)));
        // Needs the size of the image: left to the app that draws it
        values.set('__bgPos', null);

        values.set('layerInstances', [for (layer in LevelsFormat.items(item.get('layers'))) this.layer(layer, item, uid, free)]);
        values.set('__neighbours', free ? neighbours(item, siblings) : []);
        copyUnknown(item, Kinds.level, ['id', 'external', 'fields', 'layers'], values);
        return ordered(values, Kinds.level, new LevelsJsonObject());

    }

    function neighbours(level:LevelsJsonObject, siblings:Array<LevelsJsonObject>):Array<Dynamic> {

        final x:Int = level.get('x');
        final y:Int = level.get('y');
        final w:Int = level.get('width');
        final h:Int = level.get('height');
        final depth:Int = level.exists('depth') ? level.get('depth') : 0;
        final overlapping:Array<Dynamic> = [];
        final touching:Array<Dynamic> = [];
        for (other in siblings) {
            if (other == level) continue;
            final ox:Int = other.get('x');
            final oy:Int = other.get('y');
            final ow:Int = other.get('width');
            final oh:Int = other.get('height');
            final otherDepth:Int = other.exists('depth') ? other.get('depth') : 0;
            final overlaps = ox < x + w && ox + ow > x && oy < y + h && oy + oh > y;
            if (overlaps && Math.abs(depth - otherDepth) <= 1) {
                overlapping.push(neighbour(other, otherDepth == depth ? 'o' : (otherDepth > depth ? '>' : '<')));
            }
            final gapX = imax(0, x - (ox + ow)) + imax(0, ox - (x + w));
            final gapY = imax(0, y - (oy + oh)) + imax(0, oy - (y + h));
            if (imax(gapX, gapY) == 0 && otherDepth == depth && !overlaps) {
                final dir = ox == x + w && oy == y + h ? 'se'
                    : ox + ow == x && oy == y + h ? 'sw'
                    : ox == x + w && oy + oh == y ? 'ne'
                    : ox + ow == x && oy + oh == y ? 'nw'
                    : ox >= x + w ? 'e'
                    : ox + ow <= x ? 'w'
                    : oy + oh <= y ? 'n'
                    : 's';
                touching.push(neighbour(other, dir));
            }
        }
        return overlapping.concat(touching);

    }

    inline function imax(a:Int, b:Int):Int {

        return a > b ? a : b;

    }

    function neighbour(level:LevelsJsonObject, dir:String):LevelsJsonObject {

        final out = new LevelsJsonObject();
        out.set('levelIid', level.get('id'));
        out.set('dir', dir);
        return out;

    }

    function layer(item:LevelsJsonObject, level:LevelsJsonObject, levelUid:Int, free:Bool):LevelsJsonObject {

        final def = layerDefs.get(item.get('layer'));
        if (def == null) fail('a layer of level ${level.get('name')} names a definition that is not in the file (${item.get('layer')})');
        final gridSize:Int = def.get('gridSize');
        final cols = ceilDiv(level.get('width'), gridSize);
        final rows = ceilDiv(level.get('height'), gridSize);
        final tilesetId:String = item.get('tileset') != null ? item.get('tileset') : def.get('tileset');
        final tileset = tilesetId != null ? tilesets.get(tilesetId) : null;

        final values = new LevelsJsonObject();
        copyOut(item, Kinds.layer, values);
        values.set('__identifier', def.get('name'));
        values.set('__type', def.get('type'));
        values.set('__cWid', cols);
        values.set('__cHei', rows);
        values.set('__gridSize', gridSize);
        values.set('__opacity', def.exists('opacity') ? def.get('opacity') : 1);
        final offsetX:Int = item.exists('offsetX') ? item.get('offsetX') : 0;
        final offsetY:Int = item.exists('offsetY') ? item.get('offsetY') : 0;
        values.set('__pxTotalOffsetX', offsetX + (def.exists('offsetX') ? (def.get('offsetX') : Int) : 0));
        values.set('__pxTotalOffsetY', offsetY + (def.exists('offsetY') ? (def.get('offsetY') : Int) : 0));
        values.set('__tilesetDefUid', tileset != null ? uidOf('tileset', tilesetId) : null);
        values.set('__tilesetRelPath', tileset != null ? tileset.get('image') : null);
        values.set('iid', item.get('id'));
        values.set('levelId', levelUid);
        values.set('layerDefUid', uidOf('layer', item.get('layer')));
        values.set('optionalRules', [for (id in list(item.get('optionalRules'))) uidOf('group', id)]);

        final csv:Array<Dynamic> = [];
        if (def.get('type') == 'IntGrid') {
            final source = def.get('source') != null ? sourceCells(def, level, cols, rows) : null;
            if (source != null) {
                for (value in source) csv.push(value);
            }
            else {
                final cells = list(item.get('cells'));
                for (y in 0...rows) {
                    final row:Array<Dynamic> = y < cells.length ? list(cells[y]) : [];
                    for (x in 0...cols) csv.push(x < row.length ? row[x] : 0);
                }
            }
        }
        values.set('intGridCsv', csv);
        // Computed by the rule engine, which this class does not have
        values.set('autoLayerTiles', []);
        values.set('seed', item.get('seed'));

        final tiles:Array<Dynamic> = [];
        for (tile in LevelsFormat.items(item.get('tiles'))) {
            final x:Int = tile.get('x');
            final y:Int = tile.get('y');
            final tileId:Int = tile.get('t');
            final out = new LevelsJsonObject();
            out.set('px', [x * gridSize, y * gridSize]);
            out.set('src', tileset == null ? [-1, -1] : [tileSourceX(tileset, tileId), tileSourceY(tileset, tileId)]);
            out.set('f', tile.exists('f') ? tile.get('f') : 0);
            out.set('t', tileId);
            out.set('d', [x + y * cols]);
            out.set('a', 1);
            tiles.push(out);
        }
        values.set('gridTiles', tiles);
        values.set('entityInstances', [for (entity in LevelsFormat.items(item.get('entities'))) this.entity(entity, def, level, free)]);
        copyUnknown(item, Kinds.layer, ['layer', 'id', 'optionalRules', 'cells', 'tiles', 'entities', 'seed'], values);
        return ordered(values, Kinds.layer, new LevelsJsonObject());

    }

    /**
     * The cells of an IntGrid layer that is made from another one: each
     * cell of its source, cut in smaller cells that hold the same value.
     * Null when the two grids do not fit (LDtk then leaves the layer as it is).
     */
    function sourceCells(def:LevelsJsonObject, level:LevelsJsonObject, cols:Int, rows:Int):Null<Array<Int>> {

        var sourceDef:LevelsJsonObject = null;
        var sourceLayer:LevelsJsonObject = null;
        for (other in LevelsFormat.items(level.get('layers'))) {
            if (other.get('layer') == def.get('source')) sourceLayer = other;
        }
        for (other in LevelsFormat.items(doc.get('layers'))) {
            if (other.get('id') == def.get('source')) sourceDef = other;
        }
        if (sourceDef == null || sourceLayer == null) return null;
        final sourceGrid:Int = sourceDef.get('gridSize');
        final gridSize:Int = def.get('gridSize');
        final ratio = Std.int(sourceGrid / gridSize);
        if (sourceGrid % gridSize != 0 || ratio <= 0) return null;

        final result = [for (_ in 0...cols * rows) 0];
        final sourceRows = list(sourceLayer.get('cells'));
        for (sy in 0...sourceRows.length) {
            final row:Array<Dynamic> = list(sourceRows[sy]);
            for (sx in 0...row.length) {
                final value:Int = row[sx];
                if (value <= 0) continue;
                for (dy in 0...ratio) {
                    for (dx in 0...ratio) {
                        final x = sx * ratio + dx;
                        final y = sy * ratio + dy;
                        if (x < cols && y < rows) result[x + y * cols] = value;
                    }
                }
            }
        }
        return result;

    }

    function tileSourceX(tileset:LevelsJsonObject, tileId:Int):Int {

        final cols = tilesetCols(tileset);
        final padding:Int = tileset.exists('padding') ? tileset.get('padding') : 0;
        final spacing:Int = tileset.exists('spacing') ? tileset.get('spacing') : 0;
        final cx = cols > 0 ? tileId - cols * Std.int(tileId / cols) : 0;
        return padding + cx * ((tileset.get('tileSize') : Int) + spacing);

    }

    function tileSourceY(tileset:LevelsJsonObject, tileId:Int):Int {

        final cols = tilesetCols(tileset);
        final padding:Int = tileset.exists('padding') ? tileset.get('padding') : 0;
        final spacing:Int = tileset.exists('spacing') ? tileset.get('spacing') : 0;
        final cy = cols > 0 ? Std.int(tileId / cols) : 0;
        return padding + cy * ((tileset.get('tileSize') : Int) + spacing);

    }

    function entity(item:LevelsJsonObject, layerDef:LevelsJsonObject, level:LevelsJsonObject, free:Bool):LevelsJsonObject {

        final def = entityDefs.get(item.get('type'));
        if (def == null) fail('entity ${item.get('id')} names a type that is not in the file (${item.get('type')})');
        final x:Int = item.get('x');
        final y:Int = item.get('y');
        final anchorX:Float = def.exists('anchorX') ? def.get('anchorX') : 0;
        final anchorY:Float = def.exists('anchorY') ? def.get('anchorY') : 0;
        final gridSize:Int = layerDef.get('gridSize');
        pointGrid = gridSize;
        final entered = object(item.get('fields'));
        final instances = [for (field in LevelsFormat.items(def.get('fields'))) fieldInstance(field, def.get('id'), entered)];

        final out = new LevelsJsonObject();
        out.set('__identifier', def.get('name'));
        out.set('__grid', [Std.int((x + (anchorX == 1 ? -1 : 0)) / gridSize), Std.int((y + (anchorY == 1 ? -1 : 0)) / gridSize)]);
        out.set('__pivot', [float3(anchorX), float3(anchorY)]);
        out.set('__tags', def.exists('tags') ? LevelsJson.copy(def.get('tags')) : []);

        var tile:Dynamic = null;
        var smart:Null<Int> = null;
        for (instance in instances) {
            if (tile == null && instance.entityTile != null) tile = instance.entityTile;
            if (smart == null && instance.smartColor != null) smart = instance.smartColor;
        }
        if (tile == null) tile = defaultTile(def);
        out.set('__tile', tile);
        final typeColor = colorToInt(def.get('color'));
        out.set('__smartColor', intToColor(smart != null ? smart : (typeColor != null ? typeColor : colorToInt(LevelsFormat.DEFAULT_ENTITY_COLOR))));
        out.set('iid', item.get('id'));
        out.set('width', item.exists('width') ? item.get('width') : def.get('width'));
        out.set('height', item.exists('height') ? item.get('height') : def.get('height'));
        out.set('defUid', uidOf('entity', item.get('type')));
        out.set('px', [x, y]);
        out.set('fieldInstances', instances.map(instance -> instance.json));
        if (free) {
            out.set('__worldX', x + (level.get('x') : Int));
            out.set('__worldY', y + (level.get('y') : Int));
        }
        // (the components and the name of an entity are not something LDtk has: they stay in the levels file)
        for (key in sortedExtraKeys(item, ['id', 'name', 'type', 'x', 'y', 'width', 'height', 'fields', 'components'])) {
            out.set(key, refsOut(LevelsJson.copy(item.get(key))));
        }
        return out;

    }

    /** The tile a type of entity shows when none of its fields gives one. */
    function defaultTile(def:LevelsJsonObject):Dynamic {

        for (field in LevelsFormat.items(def.get('fields'))) {
            if (field.get('type') == 'F_Tile' && field.get('editorDisplayMode') == 'EntityTile') {
                final rect = tileRect(defaultOf(field), field);
                if (rect != null) return rect;
            }
        }
        if (def.get('tilesetId') != null && def.get('tileRect') != null) return refsOut(LevelsJson.copy(def.get('tileRect')));
        return null;

    }

    /** The value of `defaultOverride`, or null. */
    function defaultOf(field:LevelsJsonObject):Dynamic {

        final override_ = object(field.get('defaultOverride'));
        if (override_ == null) return null;
        final params = list(override_.get('params'));
        return params.length > 0 ? params[0] : null;

    }

    /** `"x,y,w,h"` as the rectangle LDtk writes. */
    /** The size of a cell where the points being written are. */
    var pointGrid:Int = 16;

    function tileRect(raw:Dynamic, field:LevelsJsonObject):Dynamic {

        if (!(raw is String)) return null;
        final parts = (raw : String).split(',');
        if (parts.length != 4) return null;
        final out = new LevelsJsonObject();
        out.set('tilesetUid', uidOf('tileset', field.get('tilesetUid')));
        out.set('x', Std.parseInt(parts[0]));
        out.set('y', Std.parseInt(parts[1]));
        out.set('w', Std.parseInt(parts[2]));
        out.set('h', Std.parseInt(parts[3]));
        return out;

    }

    /**
     * The instance of a field as LDtk writes it, with the color and the
     * tile it gives to what holds it.
     */
    function fieldInstance(field:LevelsJsonObject, owner:String, entered:LevelsJsonObject):{ json:LevelsJsonObject, smartColor:Null<Int>, entityTile:Dynamic } {

        final name:String = field.get('name');
        final type:String = field.get('type');
        final isArray = field.get('isArray') == true;
        final canBeNull = field.get('canBeNull') == true;
        final has = entered != null && entered.exists(name);

        // What was entered, one item per value: null stands for the default
        var raw:Array<Dynamic>;
        if (isArray) raw = has ? list(entered.get(name)) : [];
        else raw = [has ? entered.get(name) : null];

        final defaultValue:Dynamic = defaultOf(field);
        final enumDef = type == 'F_Enum' ? enums.get(field.get('enum')) : null;

        final values:Array<Dynamic> = [];
        final editorValues:Array<Dynamic> = [];
        var smartColor:Null<Int> = null;
        final smart = field.get('useForSmartColor') == true;
        for (given in raw) {
            var item:Dynamic = given;
            // LDtk writes a point as "cx,cy" in cells, and a tile as "x,y,w,h"
            if (type == 'F_Point' && (item is LevelsJsonObject)) {
                final point:LevelsJsonObject = item;
                item = Std.int((point.get('x') : Float) / pointGrid) + ',' + Std.int((point.get('y') : Float) / pointGrid);
            }
            else if (type == 'F_Tile' && (item is LevelsJsonObject)) {
                final tile:LevelsJsonObject = item;
                item = tile.get('x') + ',' + tile.get('y') + ',' + tile.get('w') + ',' + tile.get('h');
            }
            var value:Dynamic = null;
            var editorKind = 'V_String';
            switch type {
                case 'F_Int':
                    editorKind = 'V_Int';
                    final number:Null<Int> = item != null ? Std.int(item) : (defaultValue is Int || defaultValue is Float ? Std.int(defaultValue) : (canBeNull ? null : 0));
                    value = number == null ? null : clampInt(number, field);
                case 'F_Float':
                    editorKind = 'V_Float';
                    final number:Null<Float> = item != null ? (item : Float) : (defaultValue is Int || defaultValue is Float ? (defaultValue : Float) : (canBeNull ? null : 0.0));
                    value = number == null ? null : float3(clampFloat(number, field));
                case 'F_Bool':
                    editorKind = 'V_Bool';
                    value = item != null ? item : (defaultValue is Bool ? defaultValue : (canBeNull ? null : false));
                case 'F_Color':
                    editorKind = 'V_Int';
                    final color:Null<Int> = item != null ? colorToInt(item) : (defaultValue is Int ? (defaultValue : Int) : (canBeNull ? null : 0));
                    value = color == null ? null : intToColor(color);
                    if (smart && smartColor == null && color != null) smartColor = color;
                case 'F_String', 'F_Text':
                    value = item != null ? item : (defaultValue is String ? defaultValue : (canBeNull ? null : ''));
                case 'F_Path':
                    value = item;
                case 'F_Point':
                    if (item is String) {
                        final parts = (item : String).split(',');
                        final point = new LevelsJsonObject();
                        point.set('cx', Std.parseInt(parts[0]));
                        point.set('cy', Std.parseInt(parts[1]));
                        value = point;
                    }
                case 'F_Enum':
                    if (item != null) value = item;
                    else if (defaultValue is String && enumValue(enumDef, defaultValue) != null) value = defaultValue;
                    if (smart && smartColor == null && value != null) {
                        final found = enumValue(enumDef, value);
                        if (found != null && found.get('color') != null) smartColor = colorToInt(found.get('color'));
                    }
                case 'F_EntityRef':
                    if (item != null) {
                        final place = entityPlaces.get(item);
                        if (place != null) value = LevelsJson.copy(place);
                        else {
                            final missing = new LevelsJsonObject();
                            missing.set('entityIid', item);
                            missing.set('layerIid', '?');
                            missing.set('levelIid', '?');
                            missing.set('worldIid', '?');
                            value = missing;
                        }
                    }
                case 'F_Tile':
                    value = tileRect(item != null ? item : defaultValue, field);
                default:
                    value = item;
            }
            values.push(value);
            if (item == null) editorValues.push(null);
            else {
                final editorValue = new LevelsJsonObject();
                editorValue.set('id', editorKind);
                final isText = (type == 'F_String' || type == 'F_Text' || type == 'F_Path') && (item is String);
                editorValue.set('params', [type == 'F_Color' ? colorToInt(item) : (isText ? escape(item) : item)]);
                editorValues.push(editorValue);
            }
        }

        // The tile this field gives to its entity
        var entityTile:Dynamic = null;
        var ownTile:Dynamic = null;
        if (values.length > 0 && values[0] != null) {
            if (type == 'F_Enum' && enumDef != null && enumDef.get('iconTilesetUid') != null) {
                final found = enumValue(enumDef, values[0]);
                if (found != null && found.get('tileRect') != null) ownTile = refsOut(LevelsJson.copy(found.get('tileRect')));
            }
            else if (type == 'F_Tile') ownTile = values[0];
        }
        if (field.get('editorDisplayMode') == 'EntityTile') entityTile = ownTile;

        final json = new LevelsJsonObject();
        json.set('__identifier', name);
        json.set('__type', fieldTypeName(field));
        json.set('__value', isArray ? values : values[0]);
        json.set('__tile', entityTile);
        json.set('defUid', fieldUids.get(owner + '/' + name));
        json.set('realEditorValues', (!isArray && editorValues[0] == null) ? [] : editorValues);
        return { json: json, smartColor: smartColor, entityTile: entityTile };

    }

    function enumValue(enumDef:LevelsJsonObject, id:Dynamic):LevelsJsonObject {

        if (enumDef == null) return null;
        for (value in LevelsFormat.items(enumDef.get('values'))) {
            if (value.get('id') == id) return value;
        }
        return null;

    }

    function clampInt(value:Int, field:LevelsJsonObject):Int {

        if (field.get('min') != null && value < Math.round(field.get('min'))) value = Math.round(field.get('min'));
        if (field.get('max') != null && value > Math.round(field.get('max'))) value = Math.round(field.get('max'));
        return value;

    }

    function clampFloat(value:Float, field:LevelsJsonObject):Float {

        if (field.get('min') != null && value < (field.get('min') : Float)) value = field.get('min');
        if (field.get('max') != null && value > (field.get('max') : Float)) value = field.get('max');
        return value;

    }

    /** The entities their type lists in the table of content, with where they are. */
    function tableOfContent(worlds:Array<LevelsJsonObject>):Array<Dynamic> {

        final toc:Array<Dynamic> = [];
        for (def in LevelsFormat.items(doc.get('entities'))) {
            if (def.get('exportToToc') != true) continue;
            final entry = new LevelsJsonObject();
            entry.set('identifier', def.get('name'));
            final places:Array<Dynamic> = [];
            final data:Array<Dynamic> = [];
            for (world in worlds) {
                final layout:String = world.exists('layout') ? world.get('layout') : 'Free';
                final free = layout == 'Free' || layout == 'GridVania';
                // LDtk lines up the levels of a linear world itself, 48 pixels apart
                var along = 0;
                for (level in LevelsFormat.items(world.get('levels'))) {
                    var levelX:Int = level.get('x');
                    var levelY:Int = level.get('y');
                    if (!free) {
                        levelX = layout == 'LinearHorizontal' ? along : 0;
                        levelY = layout == 'LinearVertical' ? along : 0;
                        along += (layout == 'LinearHorizontal' ? (level.get('width') : Int) : (level.get('height') : Int)) + 48;
                    }
                    for (layer in LevelsFormat.items(level.get('layers'))) {
                        for (layerDef in LevelsFormat.items(doc.get('layers'))) {
                            if (layerDef.get('id') == layer.get('layer')) pointGrid = layerDef.get('gridSize');
                        }
                        for (entity in LevelsFormat.items(layer.get('entities'))) {
                            if (entity.get('type') != def.get('id')) continue;
                            final place = entityPlaces.get(entity.get('id'));
                            final iids = new LevelsJsonObject();
                            for (key in ['worldIid', 'levelIid', 'layerIid', 'entityIid']) iids.set(key, place.get(key));
                            if (hasFlag('ExportOldTableOfContentData')) places.push(LevelsJson.copy(iids));
                            final entered = object(entity.get('fields'));
                            final fields = new LevelsJsonObject();
                            for (field in LevelsFormat.items(def.get('fields'))) {
                                if (field.get('exportToToc') == true) fields.set(field.get('name'), fieldInstance(field, def.get('id'), entered).json.get('__value'));
                            }
                            final item = new LevelsJsonObject();
                            item.set('iids', iids);
                            item.set('worldX', (entity.get('x') : Int) + levelX);
                            item.set('worldY', (entity.get('y') : Int) + levelY);
                            item.set('widPx', entity.exists('width') ? entity.get('width') : def.get('width'));
                            item.set('heiPx', entity.exists('height') ? entity.get('height') : def.get('height'));
                            item.set('fields', fields);
                            data.push(item);
                        }
                    }
                }
            }
            entry.set('instances', places);
            entry.set('instancesData', data);
            toc.push(entry);
        }
        return toc;

    }

}

/**
 * The enums, the types of entity and the fields of levels of a document,
 * between the two shapes they have.
 *
 * In a file they are a schema, as a `.schema` file writes it: `schema`
 * holds `enums` and `types` by name, each type with its `fields` and with
 * what the editor needs to place it in a level under `editor`. The fields
 * of levels are those of the type `levelType` names. A type, an enum and
 * a field are named by their name: nothing else names them.
 *
 * The conversion from and to LDtk works on the other shape: lists of
 * definitions close to the ones of LDtk (`enums`, `entities`,
 * `levelFields`), where the id of a definition is its name.
 *
 * Of a field, a schema keeps what it is and three options of the editor
 * (shown on the entity, gives its color to the entity, listed with the
 * entity in the table of contents). The other options of display of LDtk
 * are not kept.
 */
private class SchemaShape extends Conversion {

    public function new() {}

    /** The ids of the tilesets that were drawn from the atlas of icons of LDtk: a tile of theirs becomes an icon. */
    public final embedded = new Map<String,Bool>();

/// Icons

    /**
     * The icon that stands for a tile of the atlas of LDtk, or null when
     * the rectangle is a tile of a tileset of the project. `color` is
     * given when what holds the icon has its own color.
     */
    function iconOf(rect:Null<LevelsJsonObject>, ownColor:Bool):Null<LevelsJsonObject> {

        if (rect == null || !embedded.exists(rect.get('tilesetUid'))) return null;
        final found = LevelsLdtkIcons.at(rect.get('x'), rect.get('y'));
        final icon = new LevelsJsonObject();
        if (!ownColor && found != null) icon.set('color', found.color);
        // A veil is what an icon has when it says nothing
        if (found != null && found.background != null && found.background != 'veil') icon.set('background', found.background);
        final parts:Array<Dynamic> = [];
        if (found == null || found.name != null) {
            final part = new LevelsJsonObject();
            part.set('name', found != null ? found.name : 'square');
            if (found != null && found.rotate != 0) part.set('rotate', found.rotate);
            if (found != null && found.flipX) part.set('flipX', true);
            if (found != null && found.flipY) part.set('flipY', true);
            parts.push(part);
        }
        icon.set('parts', parts);
        return icon.inline_();

    }

    /** A rectangle of tiles as a file writes it, or as the definitions do. */
    function tileKey(item:LevelsJsonObject, from:String, tile:String, ownColor:Bool):Void {

        final rect:LevelsJsonObject = object(item.get(from));
        if (rect == null) {
            // Shown with nothing: the key is left out
            item.remove(from);
            return;
        }
        var icon = iconOf(rect, ownColor);
        // A tile of LDtk that is only a pattern draws nothing here
        final nothing = icon != null && list(icon.get('parts')).length == 0;
        // The same object, the key replaced where it was
        final keys = item.keys.copy();
        final values = [for (key in keys) item.get(key)];
        for (key in keys) item.remove(key);
        for (i in 0...keys.length) {
            if (keys[i] != from) item.set(keys[i], values[i]);
            else if (nothing) continue;
            else if (icon != null) item.set('icon', icon);
            else item.set(tile, tileOf(rect));
        }

    }

/// From definitions to a schema

    public function toSchema(doc:LevelsJsonObject):LevelsJsonObject {

        final enumNames = new Map<String,String>();
        final typeNames = new Map<String,String>();
        for (item in LevelsFormat.items(doc.get('enums'))) enumNames.set(item.get('id'), item.get('name'));
        for (item in LevelsFormat.items(doc.get('entities'))) typeNames.set(item.get('id'), item.get('name'));

        final enums = new LevelsJsonObject();
        for (item in LevelsFormat.items(doc.get('enums'))) {
            final node = new LevelsJsonObject();
            final values:Array<Dynamic> = [];
            for (value in LevelsFormat.items(item.get('values'))) {
                final out = new LevelsJsonObject();
                out.set('name', value.get('id'));
                final editor = new LevelsJsonObject();
                // LDtk writes -1 for a value that has no color
                if (value.get('color') != null && (value.get('color') : Int) >= 0) editor.set('color', intToColor(value.get('color')));
                final valueIcon = iconOf(object(value.get('tileRect')), true);
                if (valueIcon != null) editor.set('icon', valueIcon);
                else if (value.get('tileRect') != null) editor.set('tile', tileOf(value.get('tileRect')));
                if (editor.keys.length > 0) out.set('editor', editor.inline_());
                // Its name alone when nothing else is said of it
                values.push(editor.keys.length > 0 ? out : value.get('id'));
            }
            node.set('values', values);
            if (item.get('iconTilesetUid') != null && !embedded.exists(item.get('iconTilesetUid'))) {
                final editor = new LevelsJsonObject();
                editor.set('tileset', item.get('iconTilesetUid'));
                node.set('editor', editor.inline_());
            }
            enums.set(item.get('name'), node);
        }

        final types = new LevelsJsonObject();
        for (item in LevelsFormat.items(doc.get('entities'))) {
            final name:String = item.get('name');
            final node = new LevelsJsonObject();
            if (item.get('doc') != null) node.set('doc', item.get('doc'));
            node.set('editor', editorOf(item));
            node.set('fields', fieldsOf(item.get('fields'), name, enumNames, typeNames));
            types.set(name, node);
        }

        var levelType:String = null;
        final levelFields = LevelsFormat.items(doc.get('levelFields'));
        if (levelFields.length > 0) {
            levelType = types.exists('Level') ? 'LevelFields' : 'Level';
            final node = new LevelsJsonObject();
            node.set('fields', fieldsOf(doc.get('levelFields'), null, enumNames, typeNames));
            types.set(levelType, node);
        }

        final schema = new LevelsJsonObject();
        if (enums.keys.length > 0) schema.set('enums', enums);
        if (types.keys.length > 0) schema.set('types', types);

        // The same document, with the schema where the definitions were
        final out = new LevelsJsonObject();
        for (key in doc.keys) {
            switch key {
                case 'enums':
                    if (schema.keys.length > 0) out.set('schema', schema);
                    if (levelType != null) out.set('levelType', levelType);
                case 'entities' | 'levelFields':
                case 'tilesets':
                    out.set(key, [for (tileset in LevelsFormat.items(doc.get(key))) {
                        final copy = new LevelsJsonObject();
                        for (k in tileset.keys) {
                            switch k {
                                case 'tagsSourceEnumUid': copy.set('tagsEnum', enumNames.get(tileset.get(k)));
                                case 'enumTags': copy.set('tags', tileset.get(k));
                                default: copy.set(k, tileset.get(k));
                            }
                        }
                        copy;
                    }]);
                default:
                    out.set(key, doc.get(key));
            }
        }
        // A group of rules and a value of a grid are shown with a tile, or with an icon
        for (layer in LevelsFormat.items(out.get('layers'))) {
            for (value in LevelsFormat.items(layer.get('intGridValues'))) tileKey(value, 'tile', 'tile', true);
            for (group in LevelsFormat.items(layer.get('ruleGroups'))) tileKey(group, 'icon', 'tile', false);
        }
        // An entity names its type
        for (world in LevelsFormat.items(out.get('worlds'))) {
            for (level in LevelsFormat.items(world.get('levels'))) {
                for (layer in LevelsFormat.items(level.get('layers'))) {
                    for (entity in LevelsFormat.items(layer.get('entities'))) {
                        if (typeNames.exists(entity.get('type'))) entity.set('type', typeNames.get(entity.get('type')));
                    }
                }
            }
        }
        return out;

    }

    function tileOf(rect:LevelsJsonObject):LevelsJsonObject {

        final out = new LevelsJsonObject();
        out.set('tileset', rect.get('tilesetUid'));
        for (key in ['x', 'y', 'w', 'h']) out.set(key, rect.get(key));
        return out.inline_();

    }

    function rectOf(tile:LevelsJsonObject):LevelsJsonObject {

        final out = new LevelsJsonObject();
        out.set('tilesetUid', tile.get('tileset'));
        for (key in ['x', 'y', 'w', 'h']) out.set(key, tile.get(key));
        return out;

    }

    /** What the editor needs to place an entity of a type in a level. */
    function editorOf(item:LevelsJsonObject):LevelsJsonObject {

        final editor = new LevelsJsonObject();
        editor.set('width', item.get('width'));
        editor.set('height', item.get('height'));
        for (key in ['anchorX', 'anchorY']) if (item.exists(key)) editor.set(key, item.get(key));
        editor.set('color', item.get('color'));
        final rect:LevelsJsonObject = object(item.get('tileRect'));
        // The picture of LDtk had its own colors, whatever the color of the type: the drawing that stands for it keeps the main one
        var icon = iconOf(rect, false);
        final ownTile = rect != null && icon == null;
        if (icon == null && !ownTile) {
            // Drawn as a shape by LDtk: the icon of that shape
            icon = new LevelsJsonObject();
            final part = new LevelsJsonObject();
            part.set('name', switch (item.get('renderMode') : String) {
                case 'Ellipse': 'circle';
                case 'Cross': 'x';
                default: 'square';
            });
            icon.set('parts', [part]);
            icon.inline_();
        }
        final sized = item.get('resizableX') == true || item.get('resizableY') == true;
        if (icon == null) {
            if (item.get('tilesetId') != null && rect.get('tilesetUid') != item.get('tilesetId') && !embedded.exists(item.get('tilesetId'))) editor.set('tileset', item.get('tilesetId'));
            editor.set('tile', tileOf(rect));
            if (item.exists('tileRenderMode')) editor.set('tileMode', item.get('tileRenderMode'));
        }
        // (a value LDtk leaves out has its default there: an image that shows fully)
        final shown:Float = item.exists('tileOpacity') ? item.get('tileOpacity') : 1;
        if (shown != 1) editor.set('imageOpacity', shown);
        // The tile LDtk shows the type with in its own lists: kept as it is
        final listed:LevelsJsonObject = object(item.get('uiTileRect'));
        if (listed != null) editor.set('uiTile', tileOf(listed));
        if (icon != null) {
            // (how much LDtk filled the entity says its background, not the tile that was its picture)
            icon.remove('background');
            editor.set('icon', icon);
        }
        // Its line: none at 0, else a line that shows that much. Written when it is not what the type has by its nature
        final line:Float = item.exists('lineOpacity') ? item.get('lineOpacity') : 0;
        final lined = sized || icon == null;
        if (line <= 0) {
            if (lined) editor.set('border', 'none');
        }
        else {
            if (!lined) editor.set('border', 'thin');
            if (line != 1) editor.set('borderOpacity', line);
        }
        // How much it is filled, when it is not what the type has by its nature
        final fill:Float = item.exists('fillOpacity') ? item.get('fillOpacity') : 0.08;
        if (fill != (sized ? LevelsFormat.ZONE_OPACITY : LevelsFormat.BACKGROUND_OPACITY)) editor.set('backgroundOpacity', fill);
        // (LDtk shows the name of a type over its entities unless told not to)
        if (!item.exists('showName') || item.get('showName') == true) editor.set('showName', true);
        if (item.exists('nineSliceBorders')) editor.set('nineSlice', item.get('nineSliceBorders'));
        final resizable = new LevelsJsonObject();
        if (item.exists('resizableX')) resizable.set('x', item.get('resizableX'));
        if (item.exists('resizableY')) resizable.set('y', item.get('resizableY'));
        for (key in ['minWidth', 'maxWidth', 'minHeight', 'maxHeight', 'keepAspectRatio']) if (item.exists(key)) resizable.set(key, item.get(key));
        if (resizable.keys.length > 0) editor.set('resizable', resizable.inline_());
        for (key in ['tags', 'maxCount', 'limitScope', 'limitBehavior', 'hollow']) if (item.exists(key)) editor.set(key, item.get(key));
        if (item.exists('exportToToc')) editor.set('toc', item.get('exportToToc'));
        if (item.get('allowOutOfBounds') == true) editor.set('allowOutOfBounds', true);
        return editor;

    }

    function fieldsOf(defs:Dynamic, owner:Null<String>, enumNames:Map<String,String>, typeNames:Map<String,String>):LevelsJsonObject {

        final fields = new LevelsJsonObject();
        for (def in LevelsFormat.items(defs)) {
            final type:String = def.get('type');
            // What the field is, or what each of its items is for an array, in the order a schema file writes it
            final what = new LevelsJsonObject();
            switch type {
                case 'F_Int': what.set('type', 'Int');
                case 'F_Float': what.set('type', 'Float');
                case 'F_Bool': what.set('type', 'Bool');
                case 'F_String': what.set('type', 'String');
                case 'F_Text':
                    what.set('type', 'String');
                    what.set('multiline', true);
                case 'F_Path':
                    what.set('type', 'String');
                    what.set('asset', 'file');
                case 'F_Color': what.set('type', 'Color');
                case 'F_Enum':
                    what.set('type', 'Enum');
                    what.set('enum', enumNames.get(def.get('enum')));
                case 'F_EntityRef':
                    what.set('type', 'Ref');
                    final allowed:String = def.exists('allowedRefs') ? def.get('allowedRefs') : 'OnlySame';
                    switch allowed {
                        case 'OnlySame': if (owner != null) what.set('to', owner);
                        case 'OnlySpecificEntity': if (def.get('allowedRefsEntityUid') != null) what.set('to', typeNames.get(def.get('allowedRefsEntityUid')));
                        case 'OnlyTags': what.set('toTags', def.exists('allowedRefTags') ? def.get('allowedRefTags') : []);
                        default:
                    }
                    if (def.get('allowOutOfLevelRef') == false) what.set('sameLevel', true);
                case 'F_Point': what.set('type', 'Point');
                case 'F_Tile':
                    what.set('type', 'Tile');
                    if (def.get('tilesetUid') != null) what.set('tileset', def.get('tilesetUid'));
                default: fail('field ${def.get('name')} has a type the schema does not have ($type)');
            }
            var node = what;
            final isArray = def.get('isArray') == true;
            if (isArray) {
                // The range of a number is said of the items
                for (key in ['min', 'max']) if (def.get(key) != null) what.set(key, def.get(key));
                node = new LevelsJsonObject();
                node.set('type', 'Array');
                // The type alone when nothing else is said of the items
                node.set('of', what.keys.length == 1 ? what.get('type') : what);
            }
            if (def.get('canBeNull') == true) node.set('optional', true);
            final given:LevelsJsonObject = object(def.get('defaultOverride'));
            if (given != null) {
                final params = list(given.get('params'));
                var value:Dynamic = params.length > 0 ? params[0] : null;
                if (type == 'F_Color' && (value is Int)) value = intToColor(value);
                node.set('default', value);
            }
            if (isArray) {
                if (def.get('arrayMinLength') != null) node.set('min', def.get('arrayMinLength'));
                if (def.get('arrayMaxLength') != null) node.set('max', def.get('arrayMaxLength'));
            }
            else {
                for (key in ['min', 'max']) if (def.get(key) != null) node.set(key, def.get(key));
            }
            final editor = new LevelsJsonObject();
            if (def.get('useForSmartColor') == true) editor.set('tint', true);
            if (def.get('exportToToc') == true) editor.set('toc', true);
            // A field LDtk writes the value of next to its entity is a pinned one: its value is told without opening the entity
            // (no mode said: the one LDtk has by default, the value. The other ways LDtk has to show a field, a path of
            // points or a radius, are not kept. A reference is shown by its link, which is always drawn)
            final shownAs:String = def.get('editorDisplayMode');
            if (type != 'Ref' && (shownAs == null || shownAs == 'ValueOnly' || shownAs == 'NameAndValue' || shownAs == 'ArrayCountWithLabel' || shownAs == 'ArrayCountNoLabel')) editor.set('pinned', true);
            if (editor.keys.length > 0) node.set('editor', editor);
            if (def.get('doc') != null) node.set('doc', def.get('doc'));
            fields.set(def.get('name'), node);
        }
        return fields;

    }

/// From a schema to definitions

    public function toDefs(doc:LevelsJsonObject):LevelsJsonObject {

        final schema:LevelsJsonObject = object(doc.get('schema'));
        final enumNodes:LevelsJsonObject = schema != null ? object(schema.get('enums')) : null;
        final typeNodes:LevelsJsonObject = schema != null ? object(schema.get('types')) : null;
        final levelType:String = doc.get('levelType');

        final enums:Array<Dynamic> = [];
        if (enumNodes != null) {
            for (name in enumNodes.keys) {
                final node:Dynamic = enumNodes.get(name);
                final item = new LevelsJsonObject();
                item.set('id', name);
                item.set('name', name);
                final values:Array<Dynamic> = [];
                final given:Array<Dynamic> = (node is Array) ? node : list((node : LevelsJsonObject).get('values'));
                for (entry in given) {
                    final value = new LevelsJsonObject();
                    final asObject:LevelsJsonObject = object(entry);
                    final editor:LevelsJsonObject = asObject != null ? object(asObject.get('editor')) : null;
                    value.set('id', asObject != null ? asObject.get('name') : entry);
                    value.set('tileRect', editor != null && editor.get('tile') != null ? rectOf(editor.get('tile')) : null);
                    value.set('color', editor != null && editor.get('color') != null ? colorToInt(editor.get('color')) : -1);
                    values.push(value);
                }
                item.set('values', values);
                final editor:LevelsJsonObject = (node is LevelsJsonObject) ? object((node : LevelsJsonObject).get('editor')) : null;
                if (editor != null && editor.get('tileset') != null) item.set('iconTilesetUid', editor.get('tileset'));
                enums.push(item);
            }
        }

        final entities:Array<Dynamic> = [];
        var levelFields:Array<Dynamic> = [];
        if (typeNodes != null) {
            for (name in typeNodes.keys) {
                final node:LevelsJsonObject = typeNodes.get(name);
                if (name == levelType) {
                    levelFields = defsOf(object(node.get('fields')), null);
                    continue;
                }
                final item = new LevelsJsonObject();
                item.set('id', name);
                item.set('name', name);
                if (node.get('doc') != null) item.set('doc', node.get('doc'));
                final editor:LevelsJsonObject = object(node.get('editor'));
                if (editor == null) fail('type $name has no "editor": a type placed in a level needs at least a size');
                for (key in ['width', 'height', 'anchorX', 'anchorY', 'color', 'tags', 'maxCount', 'limitScope', 'limitBehavior', 'hollow']) {
                    if (editor.exists(key) && (key != 'color' || editor.get(key) != null)) item.set(key, editor.get(key));
                    // (LDtk wants a color: a type that says none has the one a new type of entity gets)
                    else if (key == 'color') item.set(key, LevelsFormat.DEFAULT_ENTITY_COLOR);
                }
                final tile:LevelsJsonObject = object(editor.get('tile'));
                final icon:LevelsJsonObject = object(editor.get('icon'));
                if (tile != null) item.set('renderMode', 'Tile');
                else if (icon != null) {
                    // LDtk has three shapes
                    final parts = LevelsFormat.items(icon.get('parts'));
                    final first:String = parts.length > 0 ? parts[0].get('name') : null;
                    if (first == 'circle') item.set('renderMode', 'Ellipse');
                    else if (first == 'x') item.set('renderMode', 'Cross');
                }
                if (editor.get('tileset') != null) item.set('tilesetId', editor.get('tileset'));
                else if (tile != null) item.set('tilesetId', tile.get('tileset'));
                if (tile != null) item.set('tileRect', rectOf(tile));
                if (editor.exists('tileMode')) item.set('tileRenderMode', editor.get('tileMode'));
                if (editor.exists('nineSlice')) item.set('nineSliceBorders', editor.get('nineSlice'));
                final resizable:LevelsJsonObject = object(editor.get('resizable'));
                if (resizable != null) {
                    if (resizable.exists('x')) item.set('resizableX', resizable.get('x'));
                    if (resizable.exists('y')) item.set('resizableY', resizable.get('y'));
                    for (key in ['minWidth', 'maxWidth', 'minHeight', 'maxHeight', 'keepAspectRatio']) if (resizable.exists(key)) item.set(key, resizable.get(key));
                }
                if (editor.exists('toc')) item.set('exportToToc', editor.get('toc'));
                // How the entity shows: LDtk has how much it is filled, how much its line and its image show, and its name
                final look = LevelsFormat.entityLook(editor);
                item.set('fillOpacity', look.backgroundOpacity);
                item.set('lineOpacity', look.border == 'none' ? 0 : look.borderOpacity);
                item.set('tileOpacity', editor.exists('imageOpacity') ? editor.get('imageOpacity') : 1);
                item.set('showName', editor.get('showName') == true);
                final listed:LevelsJsonObject = object(editor.get('uiTile'));
                if (listed != null) item.set('uiTileRect', rectOf(listed));
                if (editor.get('allowOutOfBounds') == true) item.set('allowOutOfBounds', true);
                item.set('fields', defsOf(object(node.get('fields')), name));
                entities.push(item);
            }
        }

        final out = new LevelsJsonObject();
        var placed = false;
        final place = () -> {
            if (placed) return;
            placed = true;
            out.set('enums', enums);
            out.set('entities', entities);
        };
        for (key in doc.keys) {
            switch key {
                case 'schema': place();
                case 'levelType':
                case 'layers':
                    place();
                    out.set(key, [for (layer in LevelsFormat.items(doc.get(key))) layerDefs(layer)]);
                    out.set('levelFields', levelFields);
                case 'tilesets':
                    out.set(key, [for (tileset in LevelsFormat.items(doc.get(key))) {
                        final copy = new LevelsJsonObject();
                        for (k in tileset.keys) {
                            switch k {
                                case 'tagsEnum': copy.set('tagsSourceEnumUid', tileset.get(k));
                                case 'tags': copy.set('enumTags', tileset.get(k));
                                default: copy.set(k, tileset.get(k));
                            }
                        }
                        copy;
                    }]);
                default:
                    out.set(key, doc.get(key));
            }
        }
        place();
        if (!out.exists('levelFields')) out.set('levelFields', levelFields);
        return out;

    }

    /** A layer whose groups and values name their tile the way LDtk does: an icon has no tile there. */
    function layerDefs(layer:LevelsJsonObject):LevelsJsonObject {

        final swap = (item:LevelsJsonObject, to:String) -> {
            final copy = new LevelsJsonObject();
            for (key in item.keys) {
                if (key == 'tile') copy.set(to, item.get(key) != null ? rectOf(item.get(key)) : null);
                else if (key != 'icon') copy.set(key, item.get(key));
            }
            return copy;
        };
        final out = new LevelsJsonObject();
        for (key in layer.keys) {
            switch key {
                case 'intGridValues':
                    out.set(key, [for (value in LevelsFormat.items(layer.get(key))) {
                        final copy = swap(value, 'tile');
                        // LDtk always writes the key, before the group of the value
                        if (!copy.exists('tile')) {
                            final again = new LevelsJsonObject();
                            for (k in copy.keys) {
                                if (k == 'groupUid') again.set('tile', null);
                                again.set(k, copy.get(k));
                            }
                            if (!again.exists('tile')) again.set('tile', null);
                            again;
                        }
                        else copy;
                    }]);
                case 'ruleGroups':
                    out.set(key, [for (group in LevelsFormat.items(layer.get(key))) swap(group, 'icon')]);
                default:
                    out.set(key, layer.get(key));
            }
        }
        return out;

    }

    function defsOf(fields:Null<LevelsJsonObject>, owner:Null<String>):Array<Dynamic> {

        final defs:Array<Dynamic> = [];
        if (fields == null) return defs;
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
            final def = new LevelsJsonObject();
            def.set('name', name);
            final type:String = node.get('type');
            var ldtkType = '';
            switch type {
                case 'Int': ldtkType = 'F_Int';
                case 'Float': ldtkType = 'F_Float';
                case 'Bool': ldtkType = 'F_Bool';
                case 'String': ldtkType = node.get('multiline') == true ? 'F_Text' : (node.get('asset') != null ? 'F_Path' : 'F_String');
                case 'Color': ldtkType = 'F_Color';
                case 'Enum': ldtkType = 'F_Enum';
                case 'Ref': ldtkType = 'F_EntityRef';
                case 'Point': ldtkType = 'F_Point';
                case 'Tile': ldtkType = 'F_Tile';
                // (a table is not something LDtk has: the field stays in the levels file)
                case 'Table': continue;
                default: fail('field $name has a type a level cannot hold ($type)');
            }
            def.set('type', ldtkType);
            if (type == 'Enum') def.set('enum', node.get('enum'));
            if (outer.get('doc') != null) def.set('doc', outer.get('doc'));
            if (isArray) {
                def.set('isArray', true);
                if (outer.get('min') != null) def.set('arrayMinLength', outer.get('min'));
                if (outer.get('max') != null) def.set('arrayMaxLength', outer.get('max'));
            }
            if (outer.get('optional') == true) def.set('canBeNull', true);
            final editor:LevelsJsonObject = object(outer.get('editor'));
            if (type == 'Ref') def.set('editorDisplayMode', 'RefLinkBetweenCenters');
            else if (editor == null || editor.get('pinned') != true) def.set('editorDisplayMode', 'Hidden');
            if (editor != null && editor.get('tint') == true) def.set('useForSmartColor', true);
            if (editor != null && editor.get('toc') == true) def.set('exportToToc', true);
            for (key in ['min', 'max']) if (node.get(key) != null) def.set(key, node.get(key));
            if (outer.exists('default')) {
                var value:Dynamic = outer.get('default');
                final given = new LevelsJsonObject();
                given.set('id', switch type {
                    case 'Int' | 'Color': 'V_Int';
                    case 'Float': 'V_Float';
                    case 'Bool': 'V_Bool';
                    default: 'V_String';
                });
                if (type == 'Color' && (value is String)) value = colorToInt(value);
                given.set('params', [value]);
                def.set('defaultOverride', given);
            }
            if (type == 'Ref') {
                final to:String = node.get('to');
                if (node.exists('toTags')) {
                    def.set('allowedRefs', 'OnlyTags');
                    def.set('allowedRefTags', node.get('toTags'));
                }
                else if (to == null) def.set('allowedRefs', 'Any');
                else if (to == owner) def.set('allowedRefs', 'OnlySame');
                else {
                    def.set('allowedRefs', 'OnlySpecificEntity');
                    def.set('allowedRefsEntityUid', to);
                }
                if (node.get('sameLevel') == true) def.set('allowOutOfLevelRef', false);
            }
            if (type == 'Tile' && node.get('tileset') != null) def.set('tilesetUid', node.get('tileset'));
            defs.push(def);
        }
        return defs;

    }

}
