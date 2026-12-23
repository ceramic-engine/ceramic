package ceramic;

import ceramic.Shortcuts.*;

/**
 * Shows a level of a `.levels` file in a `PixelViewport`: its tilemap, a camera that
 * follows a visual, and a place for the actors between the layers.
 *
 * ```haxe
 * final viewport = new LevelViewport();
 * viewport.size(320, 180);
 * viewport.level = level;
 * level.spawnVisuals(viewport.actors);
 * viewport.target = player;
 * viewport.jump();
 * add(viewport);
 *
 * // Every frame, after the physics
 * viewport.update(delta);
 * ```
 *
 * The level must be loaded (see `Level.ensureLoaded()`). Its own tilemap data
 * (`level.ceramicTilemap`) is never changed: the viewport shows a copy of the list of layers.
 *
 * The layers keep the order of the level. Each one is drawn as a mesh by default, which can
 * be changed in `onCreateLayer`. The viewport creates the layers when `level` is set, so
 * listen to `createLayer` before. The layers are created again for each level.
 *
 * Between two layers are, from back to front: `ground` (what lies flat, shadows for
 * instance), the tiles moved by `raiseTiles()`, then `actors`. They are at the place of
 * the first layer of entities of the level, or over every layer if there is none.
 * `placeActors()` moves them.
 *
 * The layers have the depths a `Tilemap` gives them: the first one at 1, the next one at 2,
 * each with a depth range of 1. Only the layer the actors are placed over is different: its
 * depth range is 0.5, and `ground`, the raised tiles and `actors` take the other half.
 * The viewport sets the depth range of the layers itself.
 */
class LevelViewport extends PixelViewport {

    /**
     * A layer of the tilemap was created. This is where its render type can be changed
     * (`layer.renderType`), by the name of its data (`layer.layerData.name`).
     */
    @event function createLayer(layer:TilemapLayer);

    /** The tilemap of the level, for collisions for instance. */
    public var tilemap(default, null):Tilemap;

    /** The camera that follows `target`, for all its settings. */
    public var camera(default, null):Camera;

    /** Where the actors go. Sorting them is left to the game (`depth = y` for instance). */
    public var actors(default, null):Visual;

    /** What lies flat on the floor, drawn right under `actors` and under the raised tiles. */
    public var ground(default, null):Visual;

    /**
     * When `true`, the viewport calls `update()` by itself at the end of every frame.
     * Leave it to `false` to choose when it is called, after the physics for instance.
     */
    public var autoUpdate:Bool = false;

    /**
     * The level shown. Setting it creates the layers and sets the limits of the view.
     * What `raiseTiles()` and `placeActors()` asked for is kept, and applied to the new level.
     */
    public var level(default, set):Level = null;
    function set_level(level:Level):Level {
        if (this.level == level) return level;
        this.level = level;
        loadLevel();
        return level;
    }

    /** The point the camera aims at, from the position of `target`. */
    public var targetOffsetX:Float = 0;

    public var targetOffsetY:Float = 0;

    /** Left of what is on screen, in the level. */
    public var visibleX(get, never):Float;
    inline function get_visibleX():Float return scrollX;

    /** Top of what is on screen, in the level. */
    public var visibleY(get, never):Float;
    inline function get_visibleY():Float return scrollY;

    public var visibleWidth(get, never):Float;
    inline function get_visibleWidth():Float return width;

    public var visibleHeight(get, never):Float;
    inline function get_visibleHeight():Float return height;

    /** End of the name of the layers created by `raiseTiles()`. */
    public static inline final RAISED:String = '.raised';

    /** The copy of the tilemap data of the level that the tilemap shows. */
    var viewData:TilemapData = null;

    /** The tilemap data of the level, that `viewData` is a copy of. It is not changed. */
    var levelData:TilemapData = null;

    /** Name of the layer the actors are right over, or null for the default place. */
    var actorsLayer:String = null;

    /** Depth of `ground`. The raised tiles and `actors` come right after. */
    var slotDepth:Float = 1;

    /** Name of the layer that leaves half of its depth range to `ground` and `actors`, if any. */
    var slotLayer:String = null;

    final raises:Array<LevelViewportRaise> = [];

    /** The layers that were split, in the order of the level. */
    final splits:Array<LevelViewportSplit> = [];

    var raisedDirty:Bool = false;

    #if plugin_arcade
    /** The value of `tilemap.collidableLayers` once the raised layers were added to it. */
    var collidableLayersSeen:ReadOnlyArray<String> = null;
    #end

    public function new() {

        super();

        tilemap = new Tilemap();
        tilemap.onCreateLayer(this, handleCreateLayer);
        content.add(tilemap);

        ground = new Visual();
        ground.depthRange = 0.05;
        tilemap.add(ground);

        actors = new Visual();
        actors.depthRange = 0.4;
        tilemap.add(actors);

        camera = new Camera();
        camera.followTarget = true;
        // The viewport stops at the bounds by itself, and smoothly
        camera.brakeNearBounds(0, 0);

        app.onPostUpdate(this, handlePostUpdate);

    }

    function handlePostUpdate(delta:Float):Void {

        if (autoUpdate) update(delta);

    }

    function handleCreateLayer(_, layer:TilemapLayer):Void {

        layer.renderType = MESH;
        updateDepthRange(layer);
        emitCreateLayer(layer);

    }

/// The camera

    /** Sets the point the camera aims at, from the position of `target`. */
    public function targetOffset(targetOffsetX:Float, targetOffsetY:Float):Void {

        this.targetOffsetX = targetOffsetX;
        this.targetOffsetY = targetOffsetY;

    }

    /** Places the view on `target` at once, without the travelling. */
    public function jump():Void {

        prepareCamera();
        if (target != null) {
            camera.pos(camera.targetX, camera.targetY);
            camera.stabilize();
        }
        applyCamera();

    }

    /**
     * Moves the camera toward `target` and scrolls the view. To call every frame,
     * once `target` is at its place for this frame.
     *
     * `target` is expected in the coordinates of the level, as a child of `actors` is.
     *
     * @param delta Time since the last frame. `0` leaves the camera where it is
     */
    public function update(delta:Float):Void {

        if (destroyed) return;
        if (raisedDirty) splitLayers();
        #if plugin_arcade
        if (tilemap.collidableLayers != collidableLayersSeen) updateCollidableLayers();
        #end
        prepareCamera();
        camera.update(delta);
        applyCamera();

    }

    function prepareCamera():Void {

        camera.viewportWidth = width;
        camera.viewportHeight = height;
        camera.contentWidth = contentWidth;
        camera.contentHeight = contentHeight;
        if (target != null) camera.target(target.x + targetOffsetX, target.y + targetOffsetY);
        else camera.target(camera.x, camera.y);

    }

    function applyCamera():Void {

        scroll(camera.x - width * 0.5, camera.y - height * 0.5);

    }

/// The level

    function loadLevel():Void {

        releaseSplits();
        final previous = viewData;
        viewData = null;

        final source = level != null ? level.ceramicTilemap : null;
        levelData = source;
        if (level != null && source == null) {
            log.warning('LevelViewport: level ${level.name} is not loaded (see Level.ensureLoaded())');
        }
        if (source != null) {
            viewData = new TilemapData();
            viewData.name = source.name;
            viewData.orientation = source.orientation;
            viewData.size(source.width, source.height);
            viewData.renderOrder = source.renderOrder;
            viewData.backgroundColor = source.backgroundColor;
            viewData.tilesets = source.tilesets;
            viewData.layers = [].concat(source.layers);
            viewData.level = level;
            contentSize(level.pxWid, level.pxHei);
        }
        else {
            contentSize(0, 0);
        }

        // The layers of another level are created again: each one is set up for its own
        // data (see `createLayer`), and two levels do not always have the same layers
        if (previous != null) {
            previous.layers = [];
            tilemap.computeContent();
        }

        tilemap.tilemapData = viewData;
        releaseData(previous);
        splitLayers();

    }

    /**
     * Places `ground`, the raised tiles and `actors` right over a layer.
     *
     * The tiles of this layer are then drawn in the first half of its depth range, and the
     * second half is taken: a visual added by hand to the tilemap at such a depth is
     * mixed with the actors.
     * @param layer Name of the layer, or null for the default place: where the first layer
     *              of entities of the level is, or over every layer if there is none
     */
    public function placeActors(?layer:String):Void {

        actorsLayer = layer;
        updateDepths();
        if (viewData != null) {
            tilemap.computeContent();
            for (layer in tilemap.layers) updateDepthRange(layer);
        }

    }

    /** Part of a depth range of 1 where the raised layers are, right before `actors`. */
    static inline final RAISED_FROM:Float = 0.06;

    static inline final RAISED_RANGE:Float = 0.04;

    function updateDepths():Void {

        // The layer the actors are placed over, if any
        var index = -1;
        final count = viewData != null ? viewData.layers.length - splits.length : 0;
        for (i in 0...count) {
            final data = viewData.layers[i];
            if (actorsLayer != null ? data.name == actorsLayer
                : (data.levelLayer != null && data.levelLayer.def != null && data.levelLayer.def.type == Entities)) {
                index = i;
                break;
            }
        }

        if (index >= 0) {
            // In the second half of the depth range of this layer
            final data = viewData.layers[index];
            slotLayer = data.name;
            slotDepth = (data.explicitDepth != null ? data.explicitDepth : index + 1) + 0.5;
        }
        else {
            // Over every layer, where nothing is
            slotLayer = null;
            final last = count > 0 ? viewData.layers[count - 1] : null;
            slotDepth = (last != null && last.explicitDepth != null ? last.explicitDepth : count) + 1;
        }

        ground.depth = slotDepth;
        actors.depth = slotDepth + 0.1;
        // The raised layers share what is between the two, however many they are
        for (i in 0...splits.length) {
            splits[i].raised.explicitDepth = slotDepth + RAISED_FROM + i * RAISED_RANGE / splits.length;
        }
        if (viewData != null) tilemap.contentDirty = true;

    }

    function updateDepthRange(layer:TilemapLayer):Void {

        final name = layer.layerData != null ? layer.layerData.name : null;
        if (name != null && StringTools.endsWith(name, RAISED)) {
            layer.depthRange = RAISED_RANGE / (splits.length > 0 ? splits.length : 1);
        }
        else {
            layer.depthRange = name != null && name == slotLayer ? 0.5 : 1;
        }

    }

/// Raised tiles

    /**
     * Moves the tiles that stand to layers drawn between `ground` and `actors`: a shadow
     * on the ground then goes under a wall, not over it.
     *
     * A tile is taken when its cell is not empty in one of the `on` layers. It leaves its
     * layer for another one, named after it with `.raised` at the end: nothing is drawn twice.
     *
     * Several calls add up: a tile is raised when one of them takes it. `lowerTiles()` puts
     * every tile back. If the level computes its tiles again (rules of an auto layer), the
     * tiles are shared again.
     *
     * Do not give the layer of the floor. Give the layers that decorate a wall too.
     *
     * ```haxe
     * viewport.raiseTiles(['Walls', 'Objects'], ['Collisions']);
     * ```
     *
     * A layer listed in `tilemap.collidableLayers` keeps its collisions: its raised layer
     * is added to the list, right after it. This is not needed for a layer drawn by rules,
     * that collides with its grid.
     *
     * @param layers The tile layers to take tiles from, by name
     * @param on     The layers that say where something stands, by name. Those that do not
     *               have the grid of the layer the tiles are taken from are ignored
     * @param keep   Optional: called for each taken tile, returns false to leave it on the ground
     * @return The layers that were created or changed, one for each layer of `layers` found in
     *         the level with tiles
     */
    public function raiseTiles(layers:Array<String>, on:Array<String>,
        ?keep:(layer:TilemapLayerData, column:Int, row:Int)->Bool):Array<TilemapLayer> {

        raises.push(new LevelViewportRaise(layers.copy(), on.copy(), keep));
        splitLayers();

        final result:Array<TilemapLayer> = [];
        for (split in splits) {
            if (layers.contains(split.source.name)) result.push(tilemap.layer(split.raised.name));
        }
        return result;

    }

    /** Puts every raised tile back in its layer. */
    public function lowerTiles():Void {

        if (raises.length == 0) return;
        raises.resize(0);
        splitLayers();

    }

    /**
     * Shares the tiles of every layer named in a call to `raiseTiles()` between a copy
     * of the layer (same name, same place) and its raised layer, at the end of the list.
     */
    function splitLayers():Void {

        raisedDirty = false;
        releaseSplits();
        if (viewData == null) return;

        final source = levelData;
        final layers:Array<TilemapLayerData> = [].concat(source.layers);
        for (i in 0...layers.length) {
            final data = layers[i];
            var named = false;
            for (raise in raises) {
                if (raise.layers.contains(data.name)) {
                    named = true;
                    break;
                }
            }
            if (!named || !data.shouldRenderTiles || (data.computedTiles == null && data.tiles == null)) continue;
            final split = new LevelViewportSplit(this, data);
            split.share(source, raises);
            layers[i] = split.lowered;
            splits.push(split);
        }
        for (split in splits) layers.push(split.raised);
        viewData.layers = layers;

        // What says where something stands can change too
        for (raise in raises) {
            for (name in raise.on) {
                final data = source.layer(name);
                if (data != null) {
                    data.onTilesChange(this, handleTilesChange);
                }
            }
        }

        updateDepths();
        dropReusedLayers();
        tilemap.computeContent();
        for (layer in tilemap.layers) {
            updateDepthRange(layer);
            layer.contentDirty = true;
        }
        #if plugin_arcade
        updateCollidableLayers();
        #end

    }

    /**
     * A layer of the tilemap is set up for the data it was created with (see `createLayer`),
     * and a `Tilemap` gives each of its layers to the data at the same place in the list.
     * Destroys the layers that would be given the data of a layer of another name: they are
     * created again, for their own data.
     */
    function dropReusedLayers():Void {

        final layers = viewData.layers;
        final shown = tilemap.layers;
        var same = 0;
        while (same < shown.length && same < layers.length && shown[same].layerData != null
            && shown[same].layerData.name == layers[same].name) {
            same++;
        }
        if (same < shown.length) {
            viewData.layers = layers.slice(0, same);
            tilemap.computeContent();
            viewData.layers = layers;
        }

    }

    function handleTilesChange(_, _):Void {

        raisedDirty = true;

    }

    function releaseSplits():Void {

        final source = levelData;
        if (source != null && source.layers != null) {
            for (data in source.layers) data.offTilesChange(handleTilesChange);
        }
        if (viewData != null && splits.length > 0 && source != null && source.layers != null) {
            // No layer of the tilemap may be left with the data that goes away
            viewData.layers = [].concat(source.layers);
            tilemap.computeContent();
        }
        for (split in splits) split.destroy();
        splits.resize(0);

    }

    #if plugin_arcade

    /**
     * Adds each raised layer after its own layer in `tilemap.collidableLayers`, and
     * removes those that are gone.
     */
    function updateCollidableLayers():Void {

        final current = tilemap.collidableLayers;
        if (current == null) {
            collidableLayersSeen = null;
            return;
        }
        final names:Array<String> = [];
        var changed = false;
        for (i in 0...current.length) {
            final name = current[i];
            if (StringTools.endsWith(name, RAISED)) {
                // Added again below, if it still exists
                changed = true;
                continue;
            }
            names.push(name);
            for (split in splits) {
                if (split.source.name == name && split.source.computedTiles == null) {
                    names.push(split.raised.name);
                    changed = true;
                }
            }
        }
        if (changed && names.join('\n') != current.original.join('\n')) {
            tilemap.collidableLayers = names;
        }
        collidableLayersSeen = tilemap.collidableLayers;

    }

    #end

/// Lifecycle

    /** Destroys the data of a view, without what it shares with the level. */
    function releaseData(data:TilemapData):Void {

        if (data == null) return;
        data.layers = [];
        data.tilesets = [];
        data.destroy();

    }

    override function destroy():Void {

        if (tilemap != null) tilemap.tilemapData = null;
        releaseSplits();
        releaseData(viewData);
        viewData = null;
        levelData = null;
        if (camera != null) {
            camera.destroy();
            camera = null;
        }
        super.destroy();

    }

}

/** One call to `raiseTiles()`. */
private class LevelViewportRaise {

    public final layers:Array<String>;

    public final on:Array<String>;

    public final keep:(layer:TilemapLayerData, column:Int, row:Int)->Bool;

    public function new(layers:Array<String>, on:Array<String>, keep:(layer:TilemapLayerData, column:Int, row:Int)->Bool) {

        this.layers = layers;
        this.on = on;
        this.keep = keep;

    }

}

/** A layer of the level shown as two: the tiles left on the ground, and the raised ones. */
private class LevelViewportSplit {

    /** The layer of the level, which is not changed. */
    public final source:TilemapLayerData;

    /** Same name and same place as `source`, without the raised tiles. */
    public final lowered:TilemapLayerData = new TilemapLayerData();

    public final raised:TilemapLayerData = new TilemapLayerData();

    final viewport:LevelViewport;

    public function new(viewport:LevelViewport, source:TilemapLayerData) {

        this.viewport = viewport;
        this.source = source;
        copySettings(lowered, source.name);
        copySettings(raised, source.name + LevelViewport.RAISED);
        lowered.explicitDepth = source.explicitDepth;
        lowered.levelLayer = source.levelLayer;
        source.onTilesChange(viewport, changed);
        source.onComputedTilesChange(viewport, changed);

    }

    function changed(_, _):Void {

        @:privateAccess viewport.raisedDirty = true;

    }

    function copySettings(data:TilemapLayerData, name:String):Void {

        data.name = name;
        data.pos(source.x, source.y);
        data.grid(source.columns, source.rows);
        data.tileSize(source.tileWidth, source.tileHeight);
        data.offset(source.offsetX, source.offsetY);
        data.opacity = source.opacity;
        data.extraOpacity = source.extraOpacity;
        data.visible = source.visible;
        data.blending = source.blending;
        data.color = source.color;
        data.shader = source.shader;

    }

    /**
     * Shares the tiles of `source`. A cell can hold several tiles, one over the other:
     * the array is then several grids long, and each tile stays in its own grid.
     */
    public function share(tilemapData:TilemapData, raises:Array<LevelViewportRaise>):Void {

        final byRules = source.computedTiles != null;
        final tiles = byRules ? source.computedTiles : source.tiles;
        final alphas = byRules ? source.computedTilesAlpha : source.tilesAlpha;
        final offsetsX = byRules ? source.computedTilesOffsetX : source.tilesOffsetX;
        final offsetsY = byRules ? source.computedTilesOffsetY : source.tilesOffsetY;
        final cells = source.columns * source.rows;

        // The cells where something stands
        final stands:Array<Bool> = [for (_ in 0...cells) false];
        for (raise in raises) {
            if (!raise.layers.contains(source.name)) continue;
            for (name in raise.on) {
                final on = tilemapData.layer(name);
                if (on == null || on.tiles == null || on.columns != source.columns || on.rows != source.rows) continue;
                for (cell in 0...cells) {
                    if (!stands[cell] && on.tiles[cell] != 0
                        && (raise.keep == null || raise.keep(source, cell % source.columns, Std.int(cell / source.columns)))) {
                        stands[cell] = true;
                    }
                }
            }
        }

        final loweredTiles:Array<TilemapTile> = [];
        final raisedTiles:Array<TilemapTile> = [];
        for (i in 0...tiles.length) {
            final taken = cells > 0 && stands[i % cells];
            loweredTiles.push(taken ? 0 : tiles[i]);
            raisedTiles.push(taken ? tiles[i] : 0);
        }

        // Alphas and offsets are per tile, at the same index: both layers can share them
        if (byRules) {
            // The grid of the rules stays whole: collisions are checked with it
            lowered.tiles = source.tiles;
            lowered.computedTiles = loweredTiles;
            lowered.computedTilesAlpha = alphas;
            lowered.computedTilesOffsetX = offsetsX;
            lowered.computedTilesOffsetY = offsetsY;
        }
        else {
            lowered.tiles = loweredTiles;
            lowered.tilesAlpha = alphas;
            lowered.tilesOffsetX = offsetsX;
            lowered.tilesOffsetY = offsetsY;
        }
        raised.tiles = raisedTiles;
        raised.tilesAlpha = alphas;
        raised.tilesOffsetX = offsetsX;
        raised.tilesOffsetY = offsetsY;

    }

    public function destroy():Void {

        source.offTilesChange(changed);
        source.offComputedTilesChange(changed);
        lowered.destroy();
        raised.destroy();

    }

}
