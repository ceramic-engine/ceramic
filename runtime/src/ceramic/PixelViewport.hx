package ceramic;

import ceramic.Shortcuts.*;

using ceramic.Extensions;
using ceramic.QuadAsMesh;

/**
 * A frame on a pixel art world bigger than itself, that scrolls smoothly.
 *
 * On a strict grid, a view that follows a character moves by whole pixels of the
 * game: at slow speeds it advances a pixel, waits a few frames, advances again.
 * This visual keeps the big pixels of the art and removes the steps:
 *
 * - The world is drawn once, in a texture `density` times finer than the grid of
 *   the game.
 * - The whole part of the scroll moves the world inside that texture, so what is
 *   rounded there (`roundTranslation = 1`) stays on the big pixels of the world.
 * - The rest of the scroll moves the texture itself, which is one big pixel
 *   larger than the viewport.
 * - Visuals given to `smoothMotion()` may be between two big pixels while they
 *   move. They come back on the grid when they stop.
 *
 * ```haxe
 * final viewport = new PixelViewport();
 * viewport.size(320, 180);
 * viewport.content.add(world);
 * viewport.contentSize(world.width, world.height);
 * viewport.target = player;
 * viewport.smoothMotion(player);
 * add(viewport);
 *
 * // Every frame, once the player has moved
 * viewport.scroll(cameraX, cameraY);
 * ```
 *
 * Coordinates inside `content` are big pixels of the game.
 *
 * Nothing is rounded for you: a visual that must stay on the big pixels keeps
 * `roundTranslation = 1`, as it would in a `PixelArt` filter. This matters for
 * what moves slowly on its own (fog, light rays): give it whole positions too,
 * or it stays visibly between two big pixels for a long time.
 *
 * An image that is resized or rotated shows the finer pixels of the texture: see
 * `snapToPixelGrid()` to keep its big pixels.
 *
 * @see PixelArt
 */
class PixelViewport extends Visual {

    /**
     * The filter the world is drawn in, for its own settings. Its size, position
     * and `density` are managed by the viewport.
     */
    public var pixelArt(default, null):PixelArt;

    /** Where to add what is shown. It is moved by the viewport: don't move it. */
    public var content(default, null):Visual;

    /**
     * Highest `density`: how many steps a big pixel can be cut in. It is a ceiling,
     * not a value that is forced: the density never goes over the number of screen
     * pixels a big pixel takes, so the texture is never bigger than what the screen
     * can show. `1` keeps a strict grid: nothing moves smoothly.
     */
    public var maxDensity:Int = 6;

    /**
     * Uses this density whatever the size of the screen, when above zero: for a
     * capture or a test that must not depend on the window.
     */
    public var fixedDensity:Int = -1;

    /**
     * How fast a visual that stops goes back to the grid, in big pixels per second.
     * It has at most half a big pixel to travel.
     */
    public var settleSpeed:Float = 6;

    /**
     * How many steps a big pixel is cut in, for the current size of the screen.
     *
     * With S screen pixels for a big pixel: the first S/d (d from 1 to 4) that is
     * whole and between 4 and `maxDensity`, so that a step is a whole number of
     * screen pixels. If there is none, S itself, between 1 and `maxDensity`: the
     * steps then don't all have the same width on screen.
     */
    public var density(default, null):Int = 1;

    /** Position of the viewport in the world, as it is shown: `scrollOffset` included. */
    public var scrollX(default, null):Float = 0;

    public var scrollY(default, null):Float = 0;

    /**
     * The visual the view follows, if any. The viewport still scrolls where
     * `scroll()` says, but it takes its steps together with this visual: rounded
     * each on its own, the two would not change on the same frame, and the visual
     * would tremble on screen.
     *
     * See `roundScroll` for what the view does while this visual does not move.
     */
    public var target:Visual = null;

    /**
     * Whether the view is always on a step of the texture.
     *
     * `false` (default): while `target` does not move, or without one, the view
     * moves exactly as `scroll()` says, even between two steps, where the texture
     * is blended. A view that scrolls slowly on its own shows no step. As soon as
     * it stops, it is on a step again.
     *
     * `true`: the texture is always copied as it is, and a slow view advances a
     * step, waits a few frames, advances again. For a view that follows something
     * fast enough to hide it, a character that walks for instance.
     *
     * In both cases the view takes its steps with `target` while it moves.
     */
    public var roundScroll:Bool = false;

    /** Left of the world, when it does not start at zero (see `contentBounds()`). */
    public var contentX:Float = 0;

    /** Top of the world. */
    public var contentY:Float = 0;

    /** Size of the world: the view does not go out of it. `0`: no limit on this axis. */
    public var contentWidth:Float = 0;

    public var contentHeight:Float = 0;

    /**
     * Added to the scroll after everything else: it is not kept inside the world,
     * and not tied to `target`. For effects made by the game, a shake for instance.
     */
    public var scrollOffsetX:Float = 0;

    public var scrollOffsetY:Float = 0;

    /**
     * The filter this viewport is drawn in, when it is not the closest one around it.
     *
     * A viewport that is in a filter (a `PixelArt` on the whole screen as
     * `app.scenes.filter`, most often) gives it its own `density`, so that the two
     * textures have the same steps and one is copied exactly in the other. If that
     * filter is a `PixelArt`, its `sharpness` is `1` while the density is above `1`.
     * Meanwhile the `sharpness` of `pixelArt` is not used: its texture is blended
     * as it is when the view is between two steps.
     * The filter gets back what it had when the viewport is destroyed.
     *
     * Without any filter, the `pixelArt` of the viewport enlarges to the screen.
     */
    public var outputFilter:Filter = null;

    final axisX:PixelViewportAxis = new PixelViewportAxis();

    final axisY:PixelViewportAxis = new PixelViewportAxis();

    final smoothMotions:Array<PixelViewportMotion> = [];

    /** The filter whose density and sharpness are changed, with what it had before. */
    var boundFilter:PixelViewportFilter = null;

    var ownSharpness:Float = -1;

    /** A `sharpness` so low that the texture is blended as it is, with nothing made sharper. */
    static inline final BLEND:Float = 0.001;

    /** The area of the viewport, to cut the margin of the texture. */
    var clipQuad:Quad = null;

    public function new() {

        super();

        pixelArt = new PixelArt();
        add(pixelArt);

        content = new Visual();
        pixelArt.content.add(content);

        // The texture is one big pixel larger: what is over the edge is cut
        clipQuad = new Quad();
        clipQuad.transparent = true;
        add(clipQuad);
        pixelArt.clip = clipQuad;

    }

    override function set_width(width:Float):Float {

        super.set_width(width);
        resizePixelArt();
        return width;

    }

    override function set_height(height:Float):Float {

        super.set_height(height);
        resizePixelArt();
        return height;

    }

    function resizePixelArt():Void {

        if (pixelArt != null) {
            pixelArt.size(Math.ceil(width) + 1, Math.ceil(height) + 1);
            clipQuad.size(width, height);
        }

    }

    /** Sets the size of a world that starts at zero: the view does not go out of it. */
    public function contentSize(contentWidth:Float, contentHeight:Float):Void {

        contentBounds(0, 0, contentWidth, contentHeight);

    }

    /**
     * Sets the rectangle of the world, that can start anywhere: the view does not go
     * out of it. A width or a height of `0` removes the limit on this axis.
     */
    public function contentBounds(contentX:Float, contentY:Float, contentWidth:Float, contentHeight:Float):Void {

        this.contentX = contentX;
        this.contentY = contentY;
        this.contentWidth = contentWidth;
        this.contentHeight = contentHeight;

    }

    /** Sets what is added to the scroll after everything else (see `scrollOffsetX`). */
    public function scrollOffset(scrollOffsetX:Float, scrollOffsetY:Float):Void {

        this.scrollOffsetX = scrollOffsetX;
        this.scrollOffsetY = scrollOffsetY;

    }

    /**
     * Lets a visual, with its children, be between two big pixels while it moves.
     *
     * It is drawn on the steps of the texture (`roundTranslation` is set to `density`
     * on it and on its children, at each `scroll()`). On an axis where it does not
     * move, it glides to the grid through its `transform`, which is taken over by the
     * viewport: a visual that walks to the right is on the grid from top to bottom.
     * Visuals placed from this one should add `transform.tx` and `transform.ty`.
     *
     * @param visual A visual inside `content`
     * @param smooth `false` to put it back on the grid, with the `transform` and the
     *     `roundTranslation` it had
     */
    public function smoothMotion(visual:Visual, smooth:Bool = true):Void {

        var i = smoothMotions.length;
        while (i-- > 0) {
            final motion = smoothMotions[i];
            if (motion.visual == visual) {
                if (!smooth) {
                    motion.restore();
                    smoothMotions.splice(i, 1);
                }
                return;
            }
        }
        if (smooth && visual != null) smoothMotions.push(new PixelViewportMotion(visual));

    }

    /**
     * Shows the world from this position, which can be between two pixels. To call
     * every frame, once everything has moved: it also updates the visuals given to
     * `smoothMotion()`.
     *
     * The position is kept inside the world (`contentBounds()`) and placed on the steps
     * of `target`. `scrollOffset` is added after that.
     *
     * @param x Left of the view in the world, in big pixels
     * @param y Top of the view in the world, in big pixels
     */
    public function scroll(x:Float, y:Float):Void {

        scrollAfter(x, y, app.delta);

    }

    /** `scroll()` for a frame of the given duration. */
    function scrollAfter(x:Float, y:Float, delta:Float):Void {

        updateDensity();
        final density = this.density;

        final step = settleSpeed * delta;
        var i = smoothMotions.length;
        while (i-- > 0) {
            final motion = smoothMotions[i];
            if (motion.visual.destroyed) smoothMotions.splice(i, 1);
            else motion.update(density, step);
        }

        final follows = target != null && !target.destroyed;
        final targetX = follows ? shownPosition(target, true) : 0;
        final targetY = follows ? shownPosition(target, false) : 0;
        final free = !roundScroll;
        scrollX = axisX.follow(x * density, targetX * density, contentX, contentWidth, width, density, follows, free) / density + roundToStep(scrollOffsetX);
        scrollY = axisY.follow(y * density, targetY * density, contentY, contentHeight, height, density, follows, free) / density + roundToStep(scrollOffsetY);

        final wholeX = Math.floor(scrollX + 0.0001);
        final wholeY = Math.floor(scrollY + 0.0001);
        content.pos(-wholeX, -wholeY);
        pixelArt.pos(wholeX - scrollX, wholeY - scrollY);

    }

    static function shownPosition(visual:Visual, horizontal:Bool):Float {

        var shown = horizontal ? visual.x : visual.y;
        if (visual.transform != null) shown += horizontal ? visual.transform.tx : visual.transform.ty;
        return shown;

    }

    inline function roundToStep(value:Float):Float return Math.round(value * density) / density;

/// Density

    /** The filter the viewport is drawn in: the one that was given, or the closest one around. */
    function resolveOutputFilter():Filter {

        if (outputFilter != null) return outputFilter.destroyed ? null : outputFilter;

        // The content of a filter is one of its children
        var visual:Visual = this;
        while (visual.parent != null) {
            final filter = Std.downcast(visual.parent, Filter);
            if (filter != null && filter.content == visual) return filter;
            visual = visual.parent;
        }
        return null;

    }

    function updateDensity():Void {

        final filter = resolveOutputFilter();
        if (boundFilter == null ? filter != null : filter != boundFilter.filter) {
            releaseFilter();
            if (filter != null) boundFilter = PixelViewportFilter.take(filter);
        }

        // Screen pixels for one big pixel of the viewport
        if (matrixDirty) computeMatrix();
        var scale = Math.sqrt(matA * matA + matB * matB);
        var crt = pixelArt.mode == CRT;
        if (filter != null) {
            if (filter.matrixDirty) filter.computeMatrix();
            scale *= Math.sqrt(filter.matA * filter.matA + filter.matB * filter.matB);
            final filterPixelArt = Std.downcast(filter, PixelArt);
            if (filterPixelArt != null && filterPixelArt.mode == CRT) crt = true;
        }
        scale *= screen.density;

        var wanted:Int;
        if (crt) {
            // This mode counts its lines from the texture it is given
            wanted = 1;
        }
        else if (fixedDensity > 0) {
            wanted = fixedDensity;
        }
        else {
            wanted = densityForScale(scale, maxDensity);
        }

        density = wanted;
        pixelArt.density = wanted;

        if (filter != null) {
            if (filter.density != wanted) filter.density = wanted;
            // The steps of a fine texture are about the size of a pixel of the screen: enlarged
            // as sharp as the big pixels, they would not all get the same width
            final filterPixelArt = Std.downcast(filter, PixelArt);
            if (filterPixelArt != null) filterPixelArt.sharpness = wanted > 1 ? 1.0 : boundFilter.sharpness;
            // The two textures have the same steps: on a step, one is copied as it is in the
            // other whatever the sharpness. Between two steps, the copy must be a plain blend
            if (wanted > 1) {
                if (ownSharpness < 0) ownSharpness = pixelArt.sharpness;
                pixelArt.sharpness = BLEND;
            }
            else if (ownSharpness >= 0) {
                pixelArt.sharpness = ownSharpness;
                ownSharpness = -1;
            }
        }
        else {
            if (ownSharpness < 0) ownSharpness = pixelArt.sharpness;
            pixelArt.sharpness = wanted > 1 ? 1.0 : ownSharpness;
        }

    }

    /**
     * How many steps to cut a big pixel in, when it takes `scale` pixels of the screen.
     */
    public static function densityForScale(scale:Float, maxDensity:Int):Int {

        if (maxDensity <= 1) return 1;
        final whole = Math.floor(scale + 0.001);
        // A whole number of pixels of the screen for each step, when it is fine enough
        for (divisor in 1...5) {
            final wanted = whole / divisor;
            if (wanted <= maxDensity && wanted >= 4 && wanted == Math.floor(wanted)) return Std.int(wanted);
        }
        return Std.int(Math.max(1, Math.min(maxDensity, whole)));

    }

    function releaseFilter():Void {

        if (boundFilter != null) {
            boundFilter.giveBack();
            boundFilter = null;
        }

    }

/// Big pixels

    /** The quads that keep their big pixels, with the mesh that draws each of them. */
    final snapped:Array<PixelViewportSnap> = [];

    /**
     * Keeps the big pixels of a quad that is resized, skewed or rotated: without
     * it, such an image shows the finer steps of the texture of the viewport.
     *
     * The quad is drawn through a mesh from then on (see `QuadAsMesh`), with the
     * shader `shaders.PixelGrid`: all the quads given to any viewport share it,
     * and stay in the same batch. Keep using the quad as before.
     *
     * The shader is loaded in `app.assets` on first use. Until it is there, a few
     * frames later at most, the quad is drawn as usual.
     *
     * @param quad A quad inside `content`
     * @param origin Where the big pixels start: from the corner of the image
     *     (`VISUAL`, default) or from the world (`WORLD`)
     * @param snap `false` to draw the quad as it was before
     */
    public function snapToPixelGrid(quad:Quad, origin:PixelGridOrigin = VISUAL, snap:Bool = true):Void {

        var found:PixelViewportSnap = null;
        var i = snapped.length;
        while (i-- > 0) {
            final one = snapped[i];
            if (one.quad.destroyed) snapped.splice(i, 1);
            else if (one.quad == quad) found = one;
        }

        if (!snap) {
            if (found != null) {
                snapped.remove(found);
                found.release();
            }
            return;
        }
        if (quad == null || quad.destroyed) return;

        if (found == null) {
            found = new PixelViewportSnap(quad);
            snapped.push(found);
        }
        found.origin = origin;

        final assets = app.assets;
        final loaded = assets.shader(shaders.PixelGrid);
        if (loaded != null) {
            found.drawWith(loaded);
            return;
        }
        if (assets.shaderAsset(shaders.PixelGrid) == null) assets.add(shaders.PixelGrid);
        assets.ensureShader(shaders.PixelGrid, null, asset -> {
            if (asset == null || destroyed) return;
            final shader = assets.shader(shaders.PixelGrid);
            if (shader == null) return;
            for (one in snapped) if (!one.quad.destroyed) one.drawWith(shader);
        });

    }

    override function destroy():Void {

        for (motion in smoothMotions) motion.restore();
        smoothMotions.setArrayLength(0);
        for (one in snapped) one.release();
        snapped.setArrayLength(0);
        releaseFilter();

        super.destroy();

    }

}

/**
 * A quad that keeps its big pixels in a `PixelViewport`.
 */
private class PixelViewportSnap {

    public final quad:Quad;

    public var origin:PixelGridOrigin = VISUAL;

    var mesh:QuadMesh = null;

    /** Left, top, right and bottom of the image in its texture, then the grid. */
    final attributes:Array<Float> = [0, 0, 0, 0, 0];

    public function new(quad:Quad) {

        this.quad = quad;

    }

    public function drawWith(shader:Shader):Void {

        if (mesh == null || mesh.destroyed) {
            mesh = quad.drawAsMesh(shader);
            mesh.floatAttributes = attributes;
            mesh.onBeginSync(null, updateAttributes);
            mesh.sync();
        }

    }

    /** The image of the quad can change at any time (an animation): read when it is copied. */
    function updateAttributes(mesh:QuadMesh):Void {

        final texture = quad.texture;
        if (texture != null) {
            final frameX = quad.frameX;
            final frameY = quad.frameY;
            attributes[0] = frameX / texture.width;
            attributes[1] = frameY / texture.height;
            if (quad.rotateFrame) {
                attributes[2] = (frameX + quad.frameHeight) / texture.width;
                attributes[3] = (frameY + quad.frameWidth) / texture.height;
            }
            else {
                attributes[2] = (frameX + quad.frameWidth) / texture.width;
                attributes[3] = (frameY + quad.frameHeight) / texture.height;
            }
        }
        else {
            attributes[0] = 0;
            attributes[1] = 0;
            attributes[2] = 0;
            attributes[3] = 0;
        }
        attributes[4] = origin == WORLD ? 1.0 : 0.0;

    }

    /** The quad is drawn as it was before. */
    public function release():Void {

        if (mesh != null && !mesh.destroyed) mesh.destroy();
        mesh = null;

    }

}

/**
 * A filter that viewports are drawn in, with the density and the sharpness it had
 * before: they are given back when the last viewport leaves it.
 */
private class PixelViewportFilter {

    static final all:Array<PixelViewportFilter> = [];

    public final filter:Filter;

    public final density:Float;

    /** `-1` when the filter is not a `PixelArt`. */
    public final sharpness:Float;

    var viewports:Int = 0;

    function new(filter:Filter) {

        this.filter = filter;
        density = filter.density;
        final pixelArt = Std.downcast(filter, PixelArt);
        sharpness = pixelArt != null ? pixelArt.sharpness : -1;

    }

    public static function take(filter:Filter):PixelViewportFilter {

        var found:PixelViewportFilter = null;
        var i = all.length;
        while (i-- > 0) {
            final one = all[i];
            if (one.filter.destroyed) all.splice(i, 1);
            else if (one.filter == filter) found = one;
        }
        if (found == null) {
            found = new PixelViewportFilter(filter);
            all.push(found);
        }
        found.viewports++;
        return found;

    }

    public function giveBack():Void {

        if (--viewports > 0) return;
        all.remove(this);
        if (filter.destroyed) return;
        filter.density = density;
        final pixelArt = Std.downcast(filter, PixelArt);
        if (pixelArt != null) pixelArt.sharpness = sharpness;

    }

}

/**
 * A visual that moves smoothly in a `PixelViewport`.
 */
private class PixelViewportMotion {

    public final visual:Visual;

    /** Where it was on the previous frame. */
    var lastX:Float;

    var lastY:Float;

    /** From its position to where it is shown: brings it on the grid when it stops. */
    final shift:Transform = new Transform();

    /** What the visual had before. */
    final previousTransform:Transform;

    final previousRounding:Map<Visual, Int> = new Map();

    /** Vertical shift that puts the two axes on the same steps, on a diagonal. */
    var diagonal:Float = 0;

    var onDiagonal:Bool = false;

    /** Part of a step: far under what can be seen, far over what is lost in the additions. */
    static inline final HALFWAY:Float = 0.0001;

    public function new(visual:Visual) {

        this.visual = visual;
        lastX = visual.x;
        lastY = visual.y;
        previousTransform = visual.transform;
        visual.transform = shift;

    }

    public function update(density:Int, step:Float):Void {

        final x = visual.x;
        final y = visual.y;
        // Each axis on its own: a visual that walks to the right is on the grid from top to bottom
        final movedX = x - lastX;
        final movedY = y - lastY;
        final stillX = Math.abs(movedX) < 0.001;
        final stillY = Math.abs(movedY) < 0.001;
        lastX = x;
        lastY = y;

        var tx = 0.0;
        var ty = 0.0;
        if (density > 1) {
            var movingX = 0.0;
            var movingY = 0.0;
            if (!stillX && !stillY && Math.abs(Math.abs(movedX) - Math.abs(movedY)) < 0.001) {
                // Same speed on the two axes: they must change of step on the same frame, or
                // the world trembles across the diagonal. A part of a step on one axis does it
                final side = (movedX > 0) == (movedY > 0) ? 1 : -1;
                final apart = (y - side * x) * density;
                final kept = apart + diagonal * density;
                if (!onDiagonal || Math.abs(kept - Math.round(kept)) > 0.05) diagonal = (Math.round(apart) - apart) / density;
                onDiagonal = true;
                // Exactly halfway between two steps, what is lost in the additions decides
                // for each axis on its own which way it is rounded: not halfway, then
                final steps = x * density;
                final part = steps - Math.floor(steps);
                if (Math.abs(part - 0.5) < HALFWAY) movingX = (0.5 + HALFWAY - part) / density;
                movingY = diagonal + side * movingX;
            }
            else {
                onDiagonal = false;
            }
            tx = toward(shift.tx, stillX ? Math.round(x) - x : movingX, step);
            ty = toward(shift.ty, stillY ? Math.round(y) - y : movingY, step);
        }
        if (tx != shift.tx || ty != shift.ty) {
            shift.tx = tx;
            shift.ty = ty;
            shift.changedDirty = true;
        }

        roundAll(visual, density);

    }

    /** Gives back the transform and the rounding the visual and its children had. */
    public function restore():Void {

        if (!visual.destroyed && visual.transform == shift) visual.transform = previousTransform;
        for (one => rounding in previousRounding) {
            if (!one.destroyed) one.roundTranslation = rounding;
        }
        previousRounding.clear();

    }

    static function toward(value:Float, target:Float, step:Float):Float {

        return value < target ? Math.min(value + step, target) : Math.max(value - step, target);

    }

    /** The visual and all that is drawn with it must move on the same frame. */
    function roundAll(visual:Visual, density:Int):Void {

        if (visual.roundTranslation != density) {
            if (!previousRounding.exists(visual)) previousRounding.set(visual, visual.roundTranslation);
            visual.roundTranslation = density;
        }
        final children = visual.children;
        if (children != null) for (child in children) roundAll(child, density);

    }

}

/**
 * The position of a `PixelViewport` on one axis, counted in steps of the texture.
 *
 * The visual that the view follows is drawn on whole steps. A view placed
 * without looking at it would not take its steps on the same frame, and the
 * visual would tremble on screen. So the view takes the steps of the visual:
 *
 * - while the visual moves, the view is placed from the step of the visual, at a
 *   whole distance that only changes when the real one is clearly different;
 * - while it does not, or when there is none, a view with a fine texture can be
 *   between two steps (see `glide()`), unless `PixelViewport.roundScroll` is set.
 *   On a strict grid (`density` of 1) it is always on a step.
 */
private class PixelViewportAxis {

    var position:Float = 0;

    /** Exact position, on the previous frame. */
    var exact:Null<Float> = null;

    /** Whole steps from the edge of the view to the visual. */
    var gap:Float = 0;

    var density:Int = 0;

    /** Exact position of the visual, on the previous frame. */
    var followed:Null<Float> = null;

    /** Under this distance in a frame, in steps, nothing moved. */
    static inline final MOVED:Float = 0.0001;

    /** More than half a step: what is halfway must not hesitate. */
    static inline final DRIFT:Float = 0.8;

    /** Same, when the steps are too small for this distance to be seen. */
    static inline final FINE_DRIFT:Float = 1.4;

    public function new() {}

    /**
     * @param edge Exact position of the edge of the view, in steps
     * @param target Exact position of the visual to follow, in steps
     * @param start Where the world starts
     * @param content Size of the world, or 0
     * @param size Size of the view
     * @param follows Whether there is a visual to follow
     * @param free Whether the view can be between two steps (see `PixelViewport.roundScroll`)
     */
    public function follow(edge:Float, target:Float, start:Float, content:Float, size:Float, density:Int, follows:Bool, free:Bool):Float {

        final first = Math.round(start) * density;
        final last = first + (content - size) * density;
        if (density != this.density) exact = null;
        this.density = density;
        final targetMoved = follows && followed != null && Math.abs(target - followed) > MOVED;
        followed = follows ? target : null;

        if (content > 0 && last <= first) {
            // A world smaller than the view stays in the middle
            position = first + Math.round((last - first) * 0.5 / density) * density;
        }
        else if (content > 0 && edge <= first) {
            position = first;
        }
        else if (content > 0 && edge >= last) {
            position = last;
        }
        else if (free && density > 1 && exact != null && (!targetMoved || Math.abs(edge - exact) <= MOVED)) {
            // Nothing to take steps with: the view can be between two of them
            position = glide(edge, follows);
            if (content > 0) position = Math.max(first, Math.min(last, position));
        }
        else if (exact == null || !follows) {
            position = Math.round(edge);
        }
        else if (edge != exact) {
            // After a time between two steps, the distance is whole again
            gap = Math.round(gap);
            final drift = density > 1 ? FINE_DRIFT : DRIFT;
            final change = target - edge - gap;
            if (change > drift) gap += Math.ceil(change - drift);
            else if (change < -drift) gap -= Math.ceil(-change - drift);
            var next = Math.round(target) - gap;
            if (content > 0) next = Math.max(first, Math.min(last, next));
            // Never a step against the movement of the view
            position = edge > exact ? Math.max(position, next) : Math.min(position, next);
        }

        // At rest, the visual moves on screen and the view does not
        gap = Math.round(target) - position;
        exact = edge;
        return position;

    }

    /**
     * The view with a fine texture, while the visual it follows does not move, or when
     * it follows nothing: it does not have to be on a step, the texture is blended when
     * it is copied between two of them. So it moves exactly as much as it is asked to,
     * however slowly. With a visual to follow, it does so from where it was, a step or
     * so away from its exact position: its distance to the visual does not jump.
     *
     * As soon as it stops, it is on the closest step: the texture is copied as it is.
     */
    function glide(edge:Float, follows:Bool):Float {

        if (Math.abs(edge - exact) > MOVED) return follows ? position + edge - exact : edge;
        return Math.round(position);

    }

}
