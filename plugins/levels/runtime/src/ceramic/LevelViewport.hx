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
 *
 * ## The levels of a world
 *
 * With `world`, each level is at its place in the world (`level.worldX`, `level.worldY`),
 * and so are `actors` and `ground`: a visual keeps its position from a level to the next.
 * With `neighbours`, the levels that touch the current one are shown too, each in its own
 * tilemap. With `followLevels`, the current level is the one `target` is in.
 *
 * ```haxe
 * viewport.world = levels.worlds[0];
 * viewport.neighbours = true;
 * viewport.followLevels = true;
 * viewport.onShowLevel(this, level -> {
 *     level.spawnVisuals(viewport.actors, viewport.levelX(level), viewport.levelY(level));
 * });
 * viewport.onHideLevel(this, level -> level.destroySpawned());
 * viewport.level = level;
 * ```
 *
 * The layers of all the levels are then on one scale of depths, counted from the place of
 * the actors: the layer right under the actors is at the same depth in every level, whatever
 * the layers each level has. The levels can be anywhere in the world, on any whole pixel.
 */
class LevelViewport extends PixelViewport {

    /**
     * A layer of a tilemap was created. This is where its render type can be changed
     * (`layer.renderType`), by the name of its data (`layer.layerData.name`).
     */
    @event function createLayer(layer:TilemapLayer);

    /**
     * A level is now shown: its tilemap is there (`tilemapOf()`). This is where to set
     * the tilemap up (its collisions for instance) and to create what lives in the level.
     */
    @event function showLevel(level:Level);

    /** A level is about to be hidden: its tilemap is still there. */
    @event function hideLevel(level:Level);

    /**
     * The current level became another one because `target` went into it (see
     * `followLevels`). Not sent when `level` is set by hand.
     */
    @event function levelChange(level:Level, previous:Level);

    /**
     * The tilemap of the current level, for collisions for instance. With `world`, each
     * level shown has its own (see `tilemapOf()`), and this one changes with the level.
     */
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
     * The current level. Setting it creates the layers and sets the limits of the view.
     * What `raiseTiles()` and `placeActors()` asked for is kept, and applied to the new level.
     * The view goes to it at once: there is no travelling when the level is set by hand.
     */
    public var level(default, set):Level = null;
    function set_level(level:Level):Level {
        if (this.level == level) return level;
        this.level = level;
        refreshShown();
        resetTravel();
        return level;
    }

    /**
     * The world the levels are placed in. With it, a level is shown at its position in
     * the world, and `actors` and `ground` are in the coordinates of the world. Without it
     * (default), a level starts at zero.
     */
    public var world(default, set):LevelWorld = null;
    function set_world(world:LevelWorld):LevelWorld {
        if (this.world == world) return world;
        hideAll();
        this.world = world;
        if (world == null) camera.clampToContentBounds = true;
        refreshShown();
        resetTravel();
        return world;
    }

    /**
     * Whether the levels of `world` that touch the current one by an edge are shown too
     * (those at the same depth in the world).
     */
    public var neighbours(default, set):Bool = false;
    function set_neighbours(neighbours:Bool):Bool {
        if (this.neighbours == neighbours) return neighbours;
        this.neighbours = neighbours;
        refreshShown();
        return neighbours;
    }

    /**
     * Whether the current level becomes the one `target` is in (the point the camera aims
     * at), among the levels of `world`, shown or not. Out of every level, the current one
     * is kept. The `levelChange` event is sent each time.
     *
     * Leave it to `false` to change of level yourself, behind a curtain for instance:
     * `levelAt()` says which level a point is in.
     */
    public var followLevels:Bool = false;

    /** What the view stays inside, with `world`. */
    public var bounds:LevelViewportBounds = LEVEL;

    /**
     * How far the view may show outside of what `bounds` allows, in pixels. It is read at
     * every frame and the view follows it at once: change it little by little to move the
     * view smoothly. From half the size of the view, there is no limit left.
     */
    public var outsideMargin:Float = 0;

    /**
     * How long the view takes to travel when what it stays inside becomes something else
     * (another current level for instance), in seconds. `0`: at once. The view keeps
     * following `target` while it travels.
     */
    public var levelChangeTime:Float = 0.45;

    /** How the view travels in `levelChangeTime`. */
    public var levelChangeEasing:Easing = QUAD_EASE_IN_OUT;

    /** The levels shown: the current one first. */
    public var shownLevels(default, null):ReadOnlyArray<Level> = [];

    /**
     * The tilemaps of the levels shown, to collide with all of them at once
     * (`ArcadeWorld.collideBodyVsTilemaps()`). Do not change this array.
     */
    public var tilemaps(default, null):Array<Tilemap> = [];

    /** The point the camera aims at, from the position of `target`. */
    public var targetOffsetX:Float = 0;

    public var targetOffsetY:Float = 0;

    /** Left of what is on screen, in the level (in the world, with `world`). */
    public var visibleX(get, never):Float;
    inline function get_visibleX():Float return scrollX;

    /** Top of what is on screen. */
    public var visibleY(get, never):Float;
    inline function get_visibleY():Float return scrollY;

    public var visibleWidth(get, never):Float;
    inline function get_visibleWidth():Float return width;

    public var visibleHeight(get, never):Float;
    inline function get_visibleHeight():Float return height;

    /** End of the name of the layers created by `raiseTiles()`. */
    public static inline final RAISED:String = '.raised';

    /** Depth of `ground` when the levels of a world share one scale of depths. */
    static inline final WORLD_SLOT:Float = 100.5;

    /** Holds the tilemaps, `ground` and `actors`: their depths are compared together. */
    var stage:Visual;

    /** What is shown for each level, the current one first. */
    final shown:Array<LevelViewportShown> = [];

    /** A tilemap without a level: the one a level takes first. */
    var spare:Tilemap = null;

    /** Name of the layer the actors are right over, or null for the default place. */
    var actorsLayer:String = null;

    /** Depth of `ground`. The raised tiles and `actors` come right after. */
    var slotDepth:Float = 1;

    final raises:Array<LevelViewportRaise> = [];

    /** The rectangle the view stays inside, without `outsideMargin`. */
    var allowedX:Float = 0;

    var allowedY:Float = 0;

    var allowedWidth:Float = 0;

    var allowedHeight:Float = 0;

    /** The neighbour the allowed rectangle goes over to, if any. */
    var allowedWith:Level = null;

    /** The level the allowed rectangle was computed for, or null when there is none yet. */
    var allowedFor:Level = null;

    /** What is left to travel after the allowed rectangle changed, when `travelTime` is zero. */
    var travelX:Float = 0;

    var travelY:Float = 0;

    /** From 0 to 1. */
    var travelTime:Float = 1;

    static var _point:Point = new Point();

    public function new() {

        super();

        stage = new Visual();
        content.add(stage);

        spare = createTilemap();
        tilemap = spare;

        ground = new Visual();
        ground.depthRange = 0.05;
        stage.add(ground);

        actors = new Visual();
        actors.depthRange = 0.4;
        stage.add(actors);

        camera = new Camera();
        camera.followTarget = true;
        // The viewport stops at the bounds by itself, and smoothly
        camera.brakeNearBounds(0, 0);

        app.onPostUpdate(this, handlePostUpdate);

    }

    function createTilemap():Tilemap {

        final tilemap = new Tilemap();
        // The layers of every tilemap are compared with `ground` and `actors`
        tilemap.depthRange = -1;
        tilemap.onCreateLayer(this, handleCreateLayer);
        stage.add(tilemap);
        return tilemap;

    }

    function handlePostUpdate(delta:Float):Void {

        if (autoUpdate) update(delta);

    }

    function handleCreateLayer(tilemap:Tilemap, layer:TilemapLayer):Void {

        layer.renderType = MESH;
        final of = shownOfTilemap(tilemap);
        if (of != null) updateDepthRange(of, layer);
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

        if (followLevels) followTarget(false);
        prepareCamera();
        if (target != null) {
            camera.pos(camera.targetX, camera.targetY);
            camera.stabilize();
        }
        resetTravel();
        applyCamera(0);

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
        for (i in 0...shown.length) {
            final one = shown[i];
            if (one.dirty) splitLayers(one);
            if (one.tilemap.collidableLayers != one.collidableLayersSeen) updateCollidableLayers(one);
        }
        if (followLevels) followTarget(true);
        prepareCamera();
        camera.update(delta);
        applyCamera(delta);

    }

    /** The current level becomes the one the target is in. */
    function followTarget(emit:Bool):Void {

        if (world == null || target == null || level == null) return;
        final x = target.x + targetOffsetX;
        final y = target.y + targetOffsetY;
        if (levelContains(level, x, y)) return;
        final next = levelAt(x, y);
        if (next == null || next == level) return;
        final previous = level;
        @:bypassAccessor this.level = next;
        refreshShown();
        if (emit) emitLevelChange(next, previous);

    }

    function prepareCamera():Void {

        camera.viewportWidth = width;
        camera.viewportHeight = height;
        if (world != null) {
            // The camera is free, and the view is kept inside what is allowed afterwards
            camera.clampToContentBounds = false;
            camera.contentWidth = 1;
            camera.contentHeight = 1;
        }
        else {
            camera.contentWidth = contentWidth;
            camera.contentHeight = contentHeight;
        }
        if (target != null) camera.target(target.x + targetOffsetX, target.y + targetOffsetY);
        else camera.target(camera.x, camera.y);

    }

    function applyCamera(delta:Float):Void {

        if (world == null) {
            scroll(camera.x - width * 0.5, camera.y - height * 0.5);
            return;
        }

        final margin = outsideMargin > 0 ? outsideMargin : 0;

        // Where the view would be with the rectangle it had
        final had = allowedFor != null;
        final wasFor = allowedFor;
        final wasWith = allowedWith;
        var wasX = 0.0;
        var wasY = 0.0;
        if (had) {
            wasX = viewEdge(camera.x, allowedX, allowedWidth, width, margin);
            wasY = viewEdge(camera.y, allowedY, allowedHeight, height, margin);
        }

        computeAllowed(margin);
        final x = viewEdge(camera.x, allowedX, allowedWidth, width, margin);
        final y = viewEdge(camera.y, allowedY, allowedHeight, height, margin);

        if (had && (wasFor != allowedFor || wasWith != allowedWith)) {
            // Another rectangle: the view starts from where it is, and travels to its new place
            if (levelChangeTime > 0) {
                final left = travelLeft();
                travelX = wasX + travelX * left - x;
                travelY = wasY + travelY * left - y;
                travelTime = 0;
            }
            else {
                travelTime = 1;
            }
        }
        if (travelTime < 1) {
            travelTime = levelChangeTime > 0 ? Math.min(1, travelTime + delta / levelChangeTime) : 1;
        }
        final left = travelLeft();
        scroll(x + travelX * left, y + travelY * left);

    }

    inline function travelLeft():Float {

        return travelTime < 1 ? 1 - Tween.ease(levelChangeEasing, travelTime) : 0;

    }

    function resetTravel():Void {

        travelX = 0;
        travelY = 0;
        travelTime = 1;
        allowedFor = null;
        allowedWith = null;

    }

    /**
     * The edge of a view of this size, as close as it can be of the one centered on
     * `centre`, inside a segment enlarged by `margin`. A segment smaller than the view is
     * in its middle.
     */
    static function viewEdge(centre:Float, from:Float, length:Float, size:Float, margin:Float):Float {

        final first = from - margin;
        final last = from + length + margin - size;
        if (last <= first) return Math.round(from + (length - size) * 0.5);
        final edge = centre - size * 0.5;
        return edge < first ? first : (edge > last ? last : edge);

    }

    /** Sets the rectangle the view stays inside, for the current level. */
    function computeAllowed(margin:Float):Void {

        final current = level;
        if (current == null) {
            allowedFor = null;
            allowedWith = null;
            return;
        }
        final x:Float = levelX(current);
        final y:Float = levelY(current);
        final w:Float = current.pxWid;
        final h:Float = current.pxHei;
        final keptWith = allowedFor == current ? allowedWith : null;

        var bestX = x;
        var bestY = y;
        var bestWidth = w;
        var bestHeight = h;
        var bestWith:Level = null;

        if (bounds == SHOWN && shown.length > 1) {
            // The level alone, or with one neighbour: what they share along the edge where
            // they touch, and both of them end to end across it. The one that leaves the
            // view the closest to where the camera is wins, then the one that leaves it the
            // most room: the rectangle changes before the view reaches its edge, and the view
            // does not stop there. What was chosen is kept when another one is not clearly better
            final aimX = camera.x;
            final aimY = camera.y;
            var bestApart = apart(aimX, aimY, x, y, w, h, margin) - (keptWith == null ? 1 : 0);
            for (i in 1...shown.length) {
                final other = shown[i].level;
                final otherX:Float = shown[i].x;
                final otherY:Float = shown[i].y;
                final otherWidth:Float = other.pxWid;
                final otherHeight:Float = other.pxHei;
                var left:Float;
                var top:Float;
                var right:Float;
                var bottom:Float;
                if (otherY + otherHeight == y || otherY == y + h) {
                    left = Math.max(x, otherX);
                    right = Math.min(x + w, otherX + otherWidth);
                    top = Math.min(y, otherY);
                    bottom = Math.max(y + h, otherY + otherHeight);
                    if (right - left + margin * 2 < width) continue;
                }
                else {
                    top = Math.max(y, otherY);
                    bottom = Math.min(y + h, otherY + otherHeight);
                    left = Math.min(x, otherX);
                    right = Math.max(x + w, otherX + otherWidth);
                    if (bottom - top + margin * 2 < height) continue;
                }
                final distance = apart(aimX, aimY, left, top, right - left, bottom - top, margin) - (keptWith == other ? 1 : 0);
                if (distance < bestApart) {
                    bestApart = distance;
                    bestX = left;
                    bestY = top;
                    bestWidth = right - left;
                    bestHeight = bottom - top;
                    bestWith = other;
                }
            }
        }

        allowedX = bestX;
        allowedY = bestY;
        allowedWidth = bestWidth;
        allowedHeight = bestHeight;
        allowedWith = bestWith;
        allowedFor = current;

    }

    /**
     * How far from a point the center of the view is when it is kept inside a rectangle.
     * When it is on the point, the room left around the view, as a negative number: the
     * smallest value is the best rectangle.
     */
    function apart(aimX:Float, aimY:Float, x:Float, y:Float, w:Float, h:Float, margin:Float):Float {

        final dx = viewEdge(aimX, x, w, width, margin) + width * 0.5 - aimX;
        final dy = viewEdge(aimY, y, h, height, margin) + height * 0.5 - aimY;
        if (dx != 0 || dy != 0) return Math.sqrt(dx * dx + dy * dy);
        final left = aimX - width * 0.5 - (x - margin);
        final right = x + w + margin - (aimX + width * 0.5);
        final top = aimY - height * 0.5 - (y - margin);
        final bottom = y + h + margin - (aimY + height * 0.5);
        final room = Math.min(Math.min(left, right), Math.min(top, bottom));
        return room > 0 ? -room : 0;

    }

/// The levels

    /** Where a level is in the content of the viewport: its place in the world, or zero. */
    public function levelX(level:Level):Int {

        return world != null && level != null ? level.worldX : 0;

    }

    public function levelY(level:Level):Int {

        return world != null && level != null ? level.worldY : 0;

    }

    /**
     * The level a point is in, or null. With `world`, any level of the world at the depth
     * of the current one, shown or not. Without it, the current level.
     */
    public function levelAt(x:Float, y:Float):Level {

        if (level != null && levelContains(level, x, y)) return level;
        if (world == null) return null;
        final levels = world.levels;
        for (i in 0...levels.length) {
            final one = levels[i];
            if (one != level && (level == null || one.worldDepth == level.worldDepth) && levelContains(one, x, y)) return one;
        }
        return null;

    }

    /** The tilemap that shows a level, or null when the level is not shown. */
    public function tilemapOf(level:Level):Tilemap {

        final of = shownOf(level);
        return of != null ? of.tilemap : null;

    }

    function levelContains(level:Level, x:Float, y:Float):Bool {

        final left = levelX(level);
        final top = levelY(level);
        return x >= left && y >= top && x < left + level.pxWid && y < top + level.pxHei;

    }

    function shownOf(level:Level):LevelViewportShown {

        for (i in 0...shown.length) if (shown[i].level == level) return shown[i];
        return null;

    }

    function shownOfTilemap(tilemap:Tilemap):LevelViewportShown {

        for (i in 0...shown.length) if (shown[i].tilemap == tilemap) return shown[i];
        return null;

    }

    /** Whether two levels of the world touch by an edge, on more than a corner. */
    static function touches(a:Level, b:Level):Bool {

        if (a.worldDepth != b.worldDepth) return false;
        final overlapX = Math.min(a.worldX + a.pxWid, b.worldX + b.pxWid) - Math.max(a.worldX, b.worldX);
        final overlapY = Math.min(a.worldY + a.pxHei, b.worldY + b.pxHei) - Math.max(a.worldY, b.worldY);
        if ((a.worldY == b.worldY + b.pxHei || b.worldY == a.worldY + a.pxHei) && overlapX > 0) return true;
        if ((a.worldX == b.worldX + b.pxWid || b.worldX == a.worldX + a.pxWid) && overlapY > 0) return true;
        return false;

    }

    /** Hides the levels that are not to be shown anymore, then shows the new ones. */
    function refreshShown():Void {

        final wanted:Array<Level> = [];
        if (level != null) {
            wanted.push(level);
            if (world != null && neighbours) {
                final levels = world.levels;
                for (i in 0...levels.length) {
                    final one = levels[i];
                    if (one != level && touches(level, one)) wanted.push(one);
                }
            }
        }

        var i = shown.length;
        while (i-- > 0) {
            if (!wanted.contains(shown[i].level)) hide(shown[i]);
        }

        final added:Array<LevelViewportShown> = [];
        for (one in wanted) {
            var of = shownOf(one);
            if (of == null) {
                of = show(one);
                added.push(of);
            }
        }

        // The current level first
        shown.sort((a, b) -> wanted.indexOf(a.level) - wanted.indexOf(b.level));
        updateShownLists();
        updateSlot();

        for (of in added) {
            if (!of.gone) emitShowLevel(of.level);
        }

    }

    function updateShownLists():Void {

        final levels:Array<Level> = [];
        tilemaps.resize(0);
        for (of in shown) {
            levels.push(of.level);
            tilemaps.push(of.tilemap);
        }
        shownLevels = levels;
        final current = shownOf(level);
        tilemap = current != null ? current.tilemap : spare;
        if (tilemap == null) {
            spare = createTilemap();
            tilemap = spare;
        }

        if (world == null && current != null && current.viewData != null) contentSize(level.pxWid, level.pxHei);
        else contentSize(0, 0);

    }

    function show(level:Level):LevelViewportShown {

        var source = level.ceramicTilemap;
        if (source == null) {
            level.ensureLoaded(() -> {});
            source = level.ceramicTilemap;
        }
        if (source == null) {
            log.warning('LevelViewport: level ${level.name} is not loaded (see Level.ensureLoaded())');
        }

        final of = new LevelViewportShown(level);
        of.x = levelX(level);
        of.y = levelY(level);
        of.levelData = source;
        if (spare != null) {
            of.tilemap = spare;
            spare = null;
        }
        else {
            of.tilemap = createTilemap();
        }
        shown.push(of);

        if (source != null) {
            final viewData = new TilemapData();
            viewData.name = source.name;
            viewData.orientation = source.orientation;
            viewData.size(source.width, source.height);
            viewData.renderOrder = source.renderOrder;
            viewData.backgroundColor = source.backgroundColor;
            viewData.tilesets = source.tilesets;
            viewData.layers = [].concat(source.layers);
            viewData.level = level;
            of.viewData = viewData;
        }
        of.tilemap.tilemapData = of.viewData;
        splitLayers(of);
        return of;

    }

    function hide(of:LevelViewportShown):Void {

        emitHideLevel(of.level);
        of.gone = true;
        shown.remove(of);
        releaseSplits(of);

        // The layers of another level are created again: each one is set up for its own
        // data (see `createLayer`), and two levels do not always have the same layers
        final tilemap = of.tilemap;
        if (of.viewData != null) {
            of.viewData.layers = [];
            tilemap.computeContent();
        }
        tilemap.tilemapData = null;
        releaseData(of.viewData);
        of.viewData = null;
        of.levelData = null;
        of.tilemap = null;
        of.destroy();

        if (spare == null) spare = tilemap;
        else tilemap.destroy();

    }

    function hideAll():Void {

        var i = shown.length;
        while (i-- > 0) hide(shown[i]);
        updateShownLists();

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
        for (of in shown) {
            updateDepths(of);
            if (of.viewData != null) {
                of.tilemap.computeContent();
                for (layer in of.tilemap.layers) updateDepthRange(of, layer);
            }
        }
        updateSlot();

    }

    /** Part of a depth range of 1 where the raised layers are, right before `actors`. */
    static inline final RAISED_FROM:Float = 0.06;

    static inline final RAISED_RANGE:Float = 0.04;

    /** Depth a layer of the level has by itself. */
    static inline function ownDepth(of:LevelViewportShown, index:Int):Float {

        final data = of.levelData.layers[index];
        return data.explicitDepth != null ? data.explicitDepth : index + 1;

    }

    function updateDepths(of:LevelViewportShown):Void {

        final viewData = of.viewData;

        // The layer the actors are placed over, if any
        var index = -1;
        final count = viewData != null ? viewData.layers.length - of.raised.length : 0;
        for (i in 0...count) {
            final data = viewData.layers[i];
            if (actorsLayer != null ? data.name == actorsLayer
                : (data.levelLayer != null && data.levelLayer.def != null && data.levelLayer.def.type == Entities)) {
                index = i;
                break;
            }
        }

        var slot:Float;
        if (index >= 0) {
            // In the second half of the depth range of this layer
            of.slotLayer = viewData.layers[index].name;
            slot = ownDepth(of, index) + 0.5;
        }
        else {
            // Over every layer, where nothing is
            of.slotLayer = null;
            slot = (count > 0 ? ownDepth(of, count - 1) : 0) + 1;
        }

        if (world != null) {
            // One scale for every level: the layers are counted from the place of the actors
            final shift = WORLD_SLOT - slot;
            for (i in 0...count) viewData.layers[i].explicitDepth = ownDepth(of, i) + shift;
            slot = WORLD_SLOT;
        }
        of.slotDepth = slot;

        // The raised layers share what is between the two, however many they are
        for (i in 0...of.raised.length) {
            of.raised[i].raised.explicitDepth = slot + RAISED_FROM + i * RAISED_RANGE / of.raised.length;
        }
        if (viewData != null) of.tilemap.contentDirty = true;

    }

    /** `ground` and `actors` at their depth. */
    function updateSlot():Void {

        if (world != null) {
            slotDepth = WORLD_SLOT;
        }
        else {
            final current = shownOf(level);
            if (current != null) slotDepth = current.slotDepth;
        }
        ground.depth = slotDepth;
        actors.depth = slotDepth + 0.1;

    }

    function updateDepthRange(of:LevelViewportShown, layer:TilemapLayer):Void {

        final name = layer.layerData != null ? layer.layerData.name : null;
        if (name != null && StringTools.endsWith(name, RAISED)) {
            layer.depthRange = RAISED_RANGE / (of.raised.length > 0 ? of.raised.length : 1);
        }
        else {
            layer.depthRange = name != null && name == of.slotLayer ? 0.5 : 1;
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
     * tiles are shared again. This applies to every level shown, now and later.
     *
     * Do not give the layer of the floor. Give the layers that decorate a wall too.
     *
     * ```haxe
     * viewport.raiseTiles(['Walls', 'Objects'], ['Collisions']);
     * ```
     *
     * A layer listed in `tilemap.collidableLayers` keeps its collisions: its raised layer
     * is added to the list, right after it, and leaves the list with it. This is not
     * needed for a layer drawn by rules that collides by whole cells, with its grid. With
     * the shapes of its tiles (`"collides": true` in the file), a raised tile collides
     * where it is drawn, and counts as being in its own layer for a tile of shape `FREE`
     * above it.
     *
     * @param layers The tile layers to take tiles from, by name
     * @param on     The layers that say where something stands, by name. Those that do not
     *               have the grid of the layer the tiles are taken from are ignored.
     *               Null: no layer says it, `keep` alone decides, for each cell that has a tile
     *               (it can read a tag of the tile: see `LevelTileset.tagsOfGid()`)
     * @param keep   Optional: called for each taken tile, returns false to leave it on the ground.
     *               Without `on`, it is called for each cell of the layer that has a tile
     * @return The layers that were created or changed in the current level, one for each
     *         layer of `layers` found in it with tiles
     */
    public function raiseTiles(layers:Array<String>, on:Array<String>,
        ?keep:(layer:TilemapLayerData, column:Int, row:Int)->Bool):Array<TilemapLayer> {

        raises.push(new LevelViewportRaise(layers.copy(), on != null ? on.copy() : null, keep));
        for (of in shown) splitLayers(of);
        updateSlot();

        final result:Array<TilemapLayer> = [];
        final current = shownOf(level);
        if (current != null) {
            for (split in current.raised) {
                if (layers.contains(split.source.name)) result.push(current.tilemap.layer(split.raised.name));
            }
        }
        return result;

    }

    /** Puts every raised tile back in its layer. */
    public function lowerTiles():Void {

        if (raises.length == 0) return;
        raises.resize(0);
        for (of in shown) splitLayers(of);
        updateSlot();

    }

    /**
     * Shares the tiles of every layer named in a call to `raiseTiles()` between a copy
     * of the layer (same name, same place) and its raised layer, at the end of the list.
     * With `world`, every layer is a copy, placed where the level is in the world.
     */
    function splitLayers(of:LevelViewportShown):Void {

        of.dirty = false;
        releaseSplits(of);
        final viewData = of.viewData;
        if (viewData == null) return;

        final source = of.levelData;
        final placed = world != null;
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
            if (named && (!data.shouldRenderTiles || (data.computedTiles == null && data.tiles == null))) named = false;
            if (!named && !placed) continue;
            final split = new LevelViewportSplit(of, data, of.x, of.y, i);
            if (named) {
                split.share(source, raises);
                of.raised.push(split);
            }
            else {
                split.mirror();
            }
            layers[i] = split.lowered;
            of.splits.push(split);
        }
        for (split in of.raised) layers.push(split.raised);
        viewData.layers = layers;

        // What says where something stands can change too
        for (raise in raises) {
            if (raise.on == null) continue;
            for (name in raise.on) {
                final data = source.layer(name);
                if (data != null) {
                    data.onTilesChange(of, of.handleTilesChange);
                }
            }
        }

        updateDepths(of);
        dropReusedLayers(of);
        of.tilemap.computeContent();
        for (layer in of.tilemap.layers) {
            updateDepthRange(of, layer);
            layer.contentDirty = true;
        }
        updateCollidableLayers(of);

    }

    /**
     * A layer of the tilemap is set up for the data it was created with (see `createLayer`),
     * and a `Tilemap` gives each of its layers to the data at the same place in the list.
     * Destroys the layers that would be given the data of a layer of another name: they are
     * created again, for their own data.
     */
    function dropReusedLayers(of:LevelViewportShown):Void {

        final viewData = of.viewData;
        final tilemap = of.tilemap;
        final layers = viewData.layers;
        final visible = tilemap.layers;
        var same = 0;
        while (same < visible.length && same < layers.length && visible[same].layerData != null
            && visible[same].layerData.name == layers[same].name) {
            same++;
        }
        if (same < visible.length) {
            viewData.layers = layers.slice(0, same);
            tilemap.computeContent();
            viewData.layers = layers;
        }

    }

    function releaseSplits(of:LevelViewportShown):Void {

        final source = of.levelData;
        if (source != null && source.layers != null) {
            for (data in source.layers) data.offTilesChange(of.handleTilesChange);
        }
        if (of.viewData != null && of.splits.length > 0 && source != null && source.layers != null) {
            // No layer of the tilemap may be left with the data that goes away
            of.viewData.layers = [].concat(source.layers);
            of.tilemap.computeContent();
        }
        for (split in of.splits) split.destroy();
        of.splits.resize(0);
        of.raised.resize(0);

    }

    /**
     * Adds each raised layer after its own layer in `tilemap.collidableLayers`, and
     * removes those that are gone, or whose own layer is not listed anymore.
     */
    function updateCollidableLayers(of:LevelViewportShown):Void {

        final tilemap = of.tilemap;
        final current = tilemap.collidableLayers;
        if (current == null) {
            of.collidableLayersSeen = null;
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
            for (split in of.raised) {
                // A layer drawn by rules collides by whole cells with its grid, which stays in it
                if (split.source.name == name && (split.source.computedTiles == null || split.source.collisionSource != NONE)) {
                    names.push(split.raised.name);
                    changed = true;
                }
            }
        }
        if (changed && names.join('\n') != current.original.join('\n')) {
            tilemap.collidableLayers = names;
        }
        of.collidableLayersSeen = tilemap.collidableLayers;

    }

/// Lifecycle

    /** Destroys the data of a view, without what it shares with the level. */
    function releaseData(data:TilemapData):Void {

        if (data == null) return;
        data.layers = [];
        data.tilesets = [];
        data.destroy();

    }

    override function destroy():Void {

        // Nobody is told: everything goes away
        offHideLevel();
        var i = shown.length;
        while (i-- > 0) hide(shown[i]);
        tilemaps.resize(0);
        if (camera != null) {
            camera.destroy();
            camera = null;
        }
        super.destroy();

    }

}

/** What a `LevelViewport` shows for one level. */
@:allow(ceramic.LevelViewport)
@:allow(ceramic.LevelViewportSplit)
private class LevelViewportShown extends Entity {

    public final level:Level;

    /** Where the level is in the content of the viewport. */
    public var x:Int = 0;

    public var y:Int = 0;

    public var tilemap:Tilemap = null;

    /** The copy of the tilemap data of the level that the tilemap shows. */
    var viewData:TilemapData = null;

    /** The tilemap data of the level, that `viewData` is a copy of. It is not changed. */
    var levelData:TilemapData = null;

    /** Name of the layer that leaves half of its depth range to `ground` and `actors`, if any. */
    var slotLayer:String = null;

    var slotDepth:Float = 1;

    /** The layers shown through a copy, in the order of the level. */
    final splits:Array<LevelViewportSplit> = [];

    /** Those that have raised tiles, in the order of the level. */
    final raised:Array<LevelViewportSplit> = [];

    /** The tiles are to be shared again. */
    var dirty:Bool = false;

    /** Not shown anymore. */
    var gone:Bool = false;

    /** The value of `tilemap.collidableLayers` once the raised layers were added to it. */
    var collidableLayersSeen:ReadOnlyArray<String> = null;

    public function new(level:Level) {

        super();
        this.level = level;

    }

    function handleTilesChange(_, _):Void {

        dirty = true;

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

/**
 * A layer of the level shown through a copy: at another place, or as two layers, the tiles
 * left on the ground and the raised ones.
 */
private class LevelViewportSplit {

    /** The layer of the level, which is not changed. */
    public final source:TilemapLayerData;

    /** Same name and same place in the list as `source`, without the raised tiles. */
    public final lowered:TilemapLayerData = new TilemapLayerData();

    public final raised:TilemapLayerData = new TilemapLayerData();

    final of:LevelViewportShown;

    /** Where the level is. */
    final x:Int;

    final y:Int;

    /**
     * @param index The place of `source` in the layers of its level: the raised layer goes
     *              at the end of the list, and its collision shapes still count as being there
     */
    public function new(of:LevelViewportShown, source:TilemapLayerData, x:Int, y:Int, index:Int) {

        this.of = of;
        this.source = source;
        this.x = x;
        this.y = y;
        copySettings(lowered, source.name);
        copySettings(raised, source.name + LevelViewport.RAISED);
        final order = source.collisionOrder >= 0 ? source.collisionOrder : index;
        lowered.collisionOrder = order;
        raised.collisionOrder = order;
        lowered.explicitDepth = source.explicitDepth;
        lowered.levelLayer = source.levelLayer;
        source.onTilesChange(of, changed);
        source.onComputedTilesChange(of, changed);

    }

    function changed(_, _):Void {

        @:privateAccess of.dirty = true;

    }

    function copySettings(data:TilemapLayerData, name:String):Void {

        data.name = name;
        data.pos(source.x, source.y);
        data.grid(source.columns, source.rows);
        data.tileSize(source.tileWidth, source.tileHeight);
        data.offset(source.offsetX + x, source.offsetY + y);
        data.opacity = source.opacity;
        data.extraOpacity = source.extraOpacity;
        data.visible = source.visible;
        data.blending = source.blending;
        data.color = source.color;
        data.shader = source.shader;
        data.collisionSource = source.collisionSource;

    }

    /** The copy shows what the layer of the level shows, with the same arrays. */
    public function mirror():Void {

        lowered.shouldRenderTiles = source.shouldRenderTiles;
        lowered.tiles = source.tiles;
        lowered.tilesAlpha = source.tilesAlpha;
        lowered.tilesOffsetX = source.tilesOffsetX;
        lowered.tilesOffsetY = source.tilesOffsetY;
        lowered.computedTiles = source.computedTiles;
        lowered.computedTilesAlpha = source.computedTilesAlpha;
        lowered.computedTilesOffsetX = source.computedTilesOffsetX;
        lowered.computedTilesOffsetY = source.computedTilesOffsetY;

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
            if (raise.on == null) {
                // No layer says where something stands: `keep` alone does, for each cell that has a tile
                if (raise.keep == null) continue;
                for (i in 0...tiles.length) {
                    final cell = i % cells;
                    if (!stands[cell] && tiles[i] != 0 && raise.keep(source, cell % source.columns, Std.int(cell / source.columns))) {
                        stands[cell] = true;
                    }
                }
                continue;
            }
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
