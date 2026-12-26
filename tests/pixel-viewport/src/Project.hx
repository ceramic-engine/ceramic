package;

import ceramic.App;
import ceramic.Color;
import ceramic.Entity;
import ceramic.Filter;
import ceramic.InitSettings;
import ceramic.PixelArt;
import ceramic.PixelGridOrigin;
import ceramic.PixelViewport;
import ceramic.Quad;
import ceramic.RenderTexture;
import ceramic.Texture;
import ceramic.Timer;
import ceramic.Transform;
import ceramic.UInt8Array;
import ceramic.Visual;

using ceramic.QuadAsMesh;

/**
 * Checks of `ceramic.PixelViewport` (see `check.sh`).
 *
 * Without an image: a visual walks in the 8 directions, at several speeds and
 * frame rates, and the view follows it. On screen it must not go one way then
 * the other, the view must not step against the walk, the two axes must change
 * of step on the same frame in a diagonal, and all is on the grid once stopped.
 *
 * With an image (web): what a fine viewport shows is compared, pixel by pixel,
 * with the same world drawn bigger in a plain texture.
 */
class Project extends Entity {

    static inline final WIDTH:Int = 320;

    static inline final HEIGHT:Int = 180;

    static inline final WORLD:Float = 2000;

    /** Length of a walk, in big pixels. */
    static inline final WALK:Float = 130;

    static inline final REST:Float = 1.4;

    var checks = 0;

    var failures = 0;

    function new(settings:InitSettings) {

        super();

        settings.targetWidth = WIDTH;
        settings.targetHeight = HEIGHT;
        settings.windowWidth = WIDTH * 2;
        settings.windowHeight = HEIGHT * 2;
        settings.background = Color.BLACK;

        App.app.onceReady(this, ready);

    }

    function ready() {

        Timer.delay(this, 40.0, () -> {
            check('timed out', false);
            finish();
        });

        try {
            densities();
            limits();
            givenBack();
            asMesh();
            for (density in [1, 4, 6]) {
                for (rate in [60, 120]) for (speed in [10.0, 53.0, 62.0, 88.0, 120.0, 150.0, 200.0]) {
                    follow(density, speed, rate, true, false);
                    follow(density, speed, rate, false, false);
                }
                follow(density, 88, 60, true, true);
                stayStill(density);
            }
            for (density in [4, 6]) {
                for (speed in [0.2, 3.0, 11.0]) alone(density, speed);
                catchUp(density);
            }
            // A view that is always on a step follows the same way
            rounded = true;
            for (density in [4, 6]) {
                for (speed in [10.0, 62.0, 150.0]) {
                    follow(density, speed, 60, true, false);
                    follow(density, speed, 60, false, false);
                }
                follow(density, 88, 60, true, true);
                stayStill(density);
                onSteps(density);
            }
            rounded = false;
            // The same with a world that does not start at zero
            originX = -3000;
            originY = 5008;
            for (density in [1, 4]) {
                for (speed in [53.0, 88.0, 150.0]) {
                    follow(density, speed, 60, true, false);
                    follow(density, speed, 60, false, false);
                }
            }
            originX = 0;
            originY = 0;
        }
        catch (e:Dynamic) {
            check('uncaught: $e', false);
        }

        #if (web && clay)
        images(finish);
        #else
        finish();
        #end

    }

    function check(name:String, ok:Bool):Void {

        checks++;
        if (!ok) {
            failures++;
            App.app.logger.error('FAILED $name');
        }

    }

    function finish():Void {

        App.app.logger.info('pixel-viewport: $checks checks, $failures failed');
        #if (headless && nodejs)
        js.Node.process.exit(failures == 0 ? 0 : 1);
        #elseif (web && clay)
        Timer.delay(this, 0.2, () -> {
            final runner:Any = backend.ElectronRunner.electronRunner;
            if (runner != null && (runner : Dynamic).quitApp != null) (runner : Dynamic).quitApp();
        });
        #end

    }

/// Without an image

    function densities():Void {

        final expected = [[1, 1], [2, 2], [3, 3], [4, 4], [5, 5], [6, 6], [7, 6], [8, 4], [10, 5], [12, 6], [16, 4], [24, 6]];
        for (pair in expected) {
            final got = PixelViewport.densityForScale(pair[0], 6);
            check('density for ${pair[0]} screen pixels: $got, expected ${pair[1]}', got == pair[1]);
        }
        check('density under one screen pixel', PixelViewport.densityForScale(0.5, 6) == 1);
        check('density on a strict grid', PixelViewport.densityForScale(8, 1) == 1);
        check('density with a ceiling of 4', PixelViewport.densityForScale(12, 4) == 4);

    }

    /** Where the world of the next viewports starts. */
    var originX:Float = 0;

    var originY:Float = 0;

    /** Whether the next viewports are always on a step (see `PixelViewport.roundScroll`). */
    var rounded:Bool = false;

    function newViewport(density:Int):PixelViewport {

        final viewport = new PixelViewport();
        viewport.size(WIDTH, HEIGHT);
        viewport.fixedDensity = density;
        viewport.roundScroll = rounded;
        viewport.contentBounds(originX, originY, WORLD, WORLD);
        return viewport;

    }

    function limits():Void {

        final viewport = newViewport(4);
        @:privateAccess viewport.scrollAfter(-50, 5000, 1 / 60);
        check('kept in the world: ${viewport.scrollX}, ${viewport.scrollY}', viewport.scrollX == 0 && viewport.scrollY == WORLD - HEIGHT);
        viewport.scrollOffset(-3.26, 2);
        @:privateAccess viewport.scrollAfter(-50, 5000, 1 / 60);
        check('offset added after the limits: ${viewport.scrollX}, ${viewport.scrollY}', viewport.scrollX == -3.25 && viewport.scrollY == WORLD - HEIGHT + 2);
        viewport.scrollOffset(0, 0);

        viewport.contentSize(200, 100);
        @:privateAccess viewport.scrollAfter(40, 40, 1 / 60);
        check('a small world is in the middle: ${viewport.scrollX}, ${viewport.scrollY}', viewport.scrollX == -60 && viewport.scrollY == -40);

        viewport.contentBounds(-700, 300, WORLD, WORLD);
        @:privateAccess viewport.scrollAfter(-5000, 5000, 1 / 60);
        check('kept in a world that starts elsewhere: ${viewport.scrollX}, ${viewport.scrollY}', viewport.scrollX == -700 && viewport.scrollY == 300 + WORLD - HEIGHT);
        @:privateAccess viewport.scrollAfter(-650.5, 320.25, 1 / 60);
        check('free inside it: ${viewport.scrollX}, ${viewport.scrollY}', viewport.scrollX == -650.5 && viewport.scrollY == 320.25);
        viewport.contentBounds(-700, 300, 200, 100);
        @:privateAccess viewport.scrollAfter(40, 40, 1 / 60);
        check('a small world that starts elsewhere is in the middle: ${viewport.scrollX}, ${viewport.scrollY}', viewport.scrollX == -760 && viewport.scrollY == 260);

        viewport.contentSize(0, 0);
        @:privateAccess viewport.scrollAfter(-50.3, 5000.3, 1 / 60);
        check('no limit, and between two steps while it moves: ${viewport.scrollX}, ${viewport.scrollY}', viewport.scrollX == -50.3 && viewport.scrollY == 5000.3);
        @:privateAccess viewport.scrollAfter(-50.3, 5000.3, 1 / 60);
        check('on a step as soon as it stops: ${viewport.scrollX}, ${viewport.scrollY}', viewport.scrollX == -50.25 && viewport.scrollY == 5000.25);
        viewport.roundScroll = true;
        @:privateAccess viewport.scrollAfter(-70.3, 5020.3, 1 / 60);
        check('always on a step when asked: ${viewport.scrollX}, ${viewport.scrollY}', viewport.scrollX == -70.25 && viewport.scrollY == 5020.25);
        viewport.roundScroll = false;

        @:privateAccess viewport.scrollAfter(12.5, 7.75, 1 / 60);
        check('whole part on the content: ${viewport.content.x}, ${viewport.content.y}', viewport.content.x == -12 && viewport.content.y == -7);
        check('rest on the texture: ${viewport.pixelArt.x}, ${viewport.pixelArt.y}', viewport.pixelArt.x == -0.5 && viewport.pixelArt.y == -0.75);
        check('texture one big pixel larger', viewport.pixelArt.width == WIDTH + 1 && viewport.pixelArt.height == HEIGHT + 1);
        check('density of the texture', viewport.pixelArt.density == 4 && viewport.density == 4);
        viewport.destroy();

    }

    /**
     * What the viewport changes on a visual and on a filter is given back.
     */
    function givenBack():Void {

        final outer = new PixelArt();
        outer.size(WIDTH, HEIGHT);
        outer.density = 2;
        outer.sharpness = 8;
        final viewport = newViewport(4);
        outer.content.add(viewport);

        final own = new Transform();
        final hero = new Quad();
        final child = new Quad();
        hero.add(child);
        hero.transform = own;
        hero.roundTranslation = 1;
        viewport.content.add(hero);

        viewport.smoothMotion(hero);
        viewport.smoothMotion(hero);
        @:privateAccess viewport.scrollAfter(0, 0, 1 / 60);
        check('rounded on the steps', hero.roundTranslation == 4 && child.roundTranslation == 4);
        check('transform taken over', hero.transform != own);
        check('filter on the same density', outer.density == 4 && outer.sharpness == 1);

        viewport.fixedDensity = 1;
        @:privateAccess viewport.scrollAfter(0, 0, 1 / 60);
        check('strict grid: sharpness of the filter back', outer.density == 1 && outer.sharpness == 8);
        viewport.fixedDensity = 4;
        @:privateAccess viewport.scrollAfter(0, 0, 1 / 60);

        viewport.smoothMotion(hero, false);
        check('transform given back', hero.transform == own);
        check('rounding given back', hero.roundTranslation == 1 && child.roundTranslation == -1);

        viewport.smoothMotion(hero);
        @:privateAccess viewport.scrollAfter(0, 0, 1 / 60);
        viewport.content.remove(hero);
        viewport.destroy();
        check('given back when destroyed', hero.transform == own && hero.roundTranslation == 1 && child.roundTranslation == -1);
        check('filter given back when destroyed', outer.density == 2 && outer.sharpness == 8);
        hero.destroy();
        outer.destroy();

    }

    /**
     * A quad drawn through a mesh: what the mesh takes from the quad, and what the
     * quad gets back.
     */
    function asMesh():Void {

        final quad = new Quad();
        quad.size(20, 10);
        quad.color = Color.RED;
        quad.blending = ADD;
        quad.roundTranslation = 4;
        final child = new Quad();
        child.depth = -3;
        quad.add(child);

        final mesh = quad.drawAsMesh();
        check('as mesh: the quad is not drawn itself', quad.transparent);
        check('as mesh: the same mesh when asked twice', quad.drawAsMesh() == mesh && quad.drawnAsMesh() == mesh);
        check('as mesh: a child of the quad', mesh.parent == quad && mesh.quad == quad);
        check('as mesh: drawn before the other children', mesh.depth < child.depth);
        check('as mesh: color, blending and rounding of the quad', mesh.color == Color.RED && mesh.blending == ADD && mesh.roundTranslation == 4);
        check('as mesh: four corners', mesh.vertices.join(',') == '0,0,20,0,20,10,0,10' && mesh.indices.join(',') == '0,1,2,0,2,3');

        var asked = 0;
        mesh.onBeginSync(this, m -> asked++);
        quad.size(30, 12);
        quad.color = Color.BLUE;
        mesh.sync();
        check('as mesh: follows the quad', mesh.vertices.join(',') == '0,0,30,0,30,12,0,12' && mesh.color == Color.BLUE && asked == 1);

        quad.drawAsQuad();
        check('as mesh: the quad draws itself again', !quad.transparent && mesh.destroyed && quad.drawnAsMesh() == null);

        // What it had before is given back
        quad.transparent = true;
        final again = quad.drawAsMesh();
        quad.drawAsQuad();
        check('as mesh: a quad that was not drawn before stays so', quad.transparent && again != mesh);
        final last = quad.drawAsMesh();
        quad.destroy();
        check('as mesh: destroyed with the quad', last.destroyed);

    }

    static function shown(visual:Visual, horizontal:Bool):Float {

        final transform = visual.transform;
        return horizontal ? visual.x + (transform != null ? transform.tx : 0) : visual.y + (transform != null ? transform.ty : 0);

    }

    /**
     * @param speed Speed of the hero, in big pixels per second
     * @param rate Frames per second
     * @param locked Whether the view is exactly on the hero, or late behind it
     * @param uneven Whether the time between two frames varies a little
     */
    function follow(density:Int, speed:Float, rate:Int, locked:Bool, uneven:Bool):Void {

        var trembles = 0;
        var backwards = 0;
        var apart = 0;
        var offGrid = 0;
        var between = 0;
        for (directionX in -1...2) for (directionY in -1...2) {
            if (directionX == 0 && directionY == 0) continue;
            final viewport = newViewport(density);
            final hero = new Quad();
            hero.size(16, 16);
            hero.anchor(0.5, 0.5);
            hero.pos(originX + WORLD * 0.5 - directionX * WALK * 0.5 + 0.3, originY + WORLD * 0.5 - directionY * WALK * 0.5 + 0.7);
            viewport.content.add(hero);
            viewport.target = hero;
            viewport.smoothMotion(hero);

            final watchX = new Axis();
            final watchY = new Axis();
            var edgeX = hero.x - WIDTH * 0.5;
            var edgeY = hero.y - HEIGHT * 0.5;
            var velocity = 0.0;
            // Long enough for a view that is late to settle behind the hero
            final walk = Math.max(WALK / speed, 1.5);
            var settled = 0.0;
            final frames = Std.int((walk + REST) * rate);
            var lastDrawnX:Null<Float> = null;
            var lastDrawnY:Null<Float> = null;
            for (i in 0...frames) {
                final delta = uneven ? (1 + Math.sin(i * 2.1) * 0.12) / rate : 1 / rate;
                final walking = i < walk * rate;
                final atSpeed = walking && velocity == speed;
                velocity = walking ? Math.min(speed, velocity + 900 * delta) : Math.max(0, velocity - 1100 * delta);
                hero.x += directionX * velocity * delta;
                hero.y += directionY * velocity * delta;
                if (locked) {
                    edgeX = hero.x - WIDTH * 0.5;
                    edgeY = hero.y - HEIGHT * 0.5;
                }
                else {
                    final part = 1 - Math.exp(-14 * delta);
                    edgeX += (hero.x - WIDTH * 0.5 - edgeX) * part;
                    edgeY += (hero.y - HEIGHT * 0.5 - edgeY) * part;
                }
                @:privateAccess viewport.scrollAfter(edgeX, edgeY, delta);

                // A view that is late moves on screen while it catches up: not a tremble
                settled = atSpeed ? settled + delta : 0;
                final watched = locked || settled > 0.8;
                final drawnX = Math.round(shown(hero, true) * density);
                final drawnY = Math.round(shown(hero, false) * density);
                watchX.add(Math.round(-viewport.scrollX * density), drawnX, watched);
                watchY.add(Math.round(-viewport.scrollY * density), drawnY, watched);
                // A view that keeps its distance to the hero is on a step: the texture is copied as it is
                if (locked && settled > 0.2) {
                    final stepsX = viewport.scrollX * density;
                    final stepsY = viewport.scrollY * density;
                    if (Math.abs(stepsX - Math.round(stepsX)) > 0.0001 || Math.abs(stepsY - Math.round(stepsY)) > 0.0001) between++;
                }
                // In a diagonal, at full speed: the same steps on the two axes
                if (atSpeed && velocity == speed && !uneven && directionX != 0 && directionY != 0 && lastDrawnX != null) {
                    if (Math.abs(drawnX - lastDrawnX) != Math.abs(drawnY - lastDrawnY)) apart++;
                }
                lastDrawnX = drawnX;
                lastDrawnY = drawnY;
            }
            if (directionX != 0) { trembles += watchX.trembles; backwards += watchX.backwards(-directionX); }
            if (directionY != 0) { trembles += watchY.trembles; backwards += watchY.backwards(-directionY); }
            final restX = shown(hero, true);
            final restY = shown(hero, false);
            if (Math.abs(restX - Math.round(restX)) > 0.0001 || Math.abs(restY - Math.round(restY)) > 0.0001) offGrid++;

            viewport.destroy();
        }
        final name = 'density $density, ${rounded ? 'always on a step, ' : ''}$speed px/s, $rate frames/s, ${locked ? 'locked' : 'late'}${uneven ? ', uneven' : ''}${originX != 0 ? ', world from $originX, $originY' : ''}';
        check('$name: $trembles trembles', trembles == 0);
        check('$name: $backwards steps backwards', backwards == 0);
        if (density > 1) {
            check('$name: $apart frames with one axis alone in a diagonal', apart == 0);
            check('$name: $offGrid walks that end off the grid', offGrid == 0);
            if (locked) check('$name: $between frames between two steps at full speed', between == 0);
        }

    }

    /**
     * The view is asked to stay where it is while the hero moves around: it does.
     */
    function stayStill(density:Int):Void {

        final viewport = newViewport(density);
        final hero = new Quad();
        hero.pos(WORLD * 0.5, WORLD * 0.5);
        viewport.content.add(hero);
        viewport.target = hero;
        viewport.smoothMotion(hero);
        final edgeX = WORLD * 0.5 - WIDTH * 0.5 + 0.3;
        final edgeY = WORLD * 0.5 - HEIGHT * 0.5 + 0.6;
        @:privateAccess viewport.scrollAfter(edgeX, edgeY, 1 / 60);
        final fromX = viewport.scrollX;
        final fromY = viewport.scrollY;
        var moves = 0;
        for (i in 0...240) {
            hero.x = WORLD * 0.5 + Math.sin(i * 0.1) * 12;
            hero.y = WORLD * 0.5 + Math.cos(i * 0.1) * 6;
            @:privateAccess viewport.scrollAfter(edgeX, edgeY, 1 / 60);
            if (Math.abs(viewport.scrollX - fromX) + Math.abs(viewport.scrollY - fromY) > 0.0001) moves++;
        }
        viewport.destroy();
        check('density $density${rounded ? ', always on a step' : ''}: a view that stays moved on $moves frames', moves == 0);

    }

    /**
     * A view that follows nothing scrolls exactly as asked, however slowly: no step is
     * waited for. As soon as it stops, it is on the closest step.
     */
    function alone(density:Int, speed:Float):Void {

        final viewport = newViewport(density);
        var x = 100.13;
        var y = 60.41;
        @:privateAccess viewport.scrollAfter(x, y, 1 / 60);
        var late = 0;
        for (i in 0...240) {
            x += speed / 60;
            y += speed * 0.5 / 60;
            @:privateAccess viewport.scrollAfter(x, y, 1 / 60);
            if (Math.abs(viewport.scrollX - x) + Math.abs(viewport.scrollY - y) > 0.000001) late++;
        }
        @:privateAccess viewport.scrollAfter(x, y, 1 / 60);
        final restX = viewport.scrollX * density;
        final restY = viewport.scrollY * density;
        final onStep = Math.abs(restX - Math.round(restX)) < 0.0001 && Math.abs(restY - Math.round(restY)) < 0.0001;
        final near = Math.abs(viewport.scrollX - x) <= 0.5 / density + 0.0001 && Math.abs(viewport.scrollY - y) <= 0.5 / density + 0.0001;
        viewport.destroy();
        final name = 'density $density, alone at $speed px/s';
        check('$name: $late frames away from where it was asked', late == 0);
        check('$name: on the closest step as soon as it stops', onStep && near);

    }

    /**
     * With `roundScroll`, a view is on a step on every frame: alone, and while it catches
     * up with a hero that stands still.
     */
    function onSteps(density:Int):Void {

        var between = 0;
        for (withHero in [false, true]) {
            final viewport = newViewport(density);
            if (withHero) {
                final hero = new Quad();
                hero.pos(WORLD * 0.5 + 0.3, WORLD * 0.5 + 0.7);
                viewport.content.add(hero);
                viewport.target = hero;
                viewport.smoothMotion(hero);
            }
            var x = WORLD * 0.5 - WIDTH * 0.5 - 20.37;
            var y = WORLD * 0.5 - HEIGHT * 0.5 - 9.21;
            for (i in 0...300) {
                x += 2.0 / 60;
                y += 0.7 / 60;
                @:privateAccess viewport.scrollAfter(x, y, 1 / 60);
                final stepsX = viewport.scrollX * density;
                final stepsY = viewport.scrollY * density;
                if (Math.abs(stepsX - Math.round(stepsX)) > 0.0001 || Math.abs(stepsY - Math.round(stepsY)) > 0.0001) between++;
                if (Math.abs(viewport.scrollX - x) > 2.0 / density || Math.abs(viewport.scrollY - y) > 2.0 / density) between++;
            }
            viewport.destroy();
        }
        check('density $density, always on a step: $between frames between two steps or far from where it was asked', between == 0);

    }

    /**
     * A view that slowly catches up with a hero that stands still moves exactly as asked,
     * and the hero stays on the big pixels of the world.
     */
    function catchUp(density:Int):Void {

        final viewport = newViewport(density);
        final hero = new Quad();
        hero.pos(WORLD * 0.5 + 0.3, WORLD * 0.5 + 0.7);
        viewport.content.add(hero);
        viewport.target = hero;
        viewport.smoothMotion(hero);
        var x = WORLD * 0.5 - WIDTH * 0.5 - 20.37;
        var y = WORLD * 0.5 - HEIGHT * 0.5 - 9.21;
        // The hero first glides to the grid
        for (i in 0...30) @:privateAccess viewport.scrollAfter(x, y, 1 / 60);
        var uneven = 0;
        var offGrid = 0;
        var lastX = viewport.scrollX;
        var lastY = viewport.scrollY;
        for (i in 0...300) {
            x += 2.0 / 60;
            y += 0.7 / 60;
            @:privateAccess viewport.scrollAfter(x, y, 1 / 60);
            // The first frames leave the step it rested on, without a move backwards
            if (i >= 10 && (Math.abs(viewport.scrollX - lastX - 2.0 / 60) > 0.000001 || Math.abs(viewport.scrollY - lastY - 0.7 / 60) > 0.000001)) uneven++;
            lastX = viewport.scrollX;
            lastY = viewport.scrollY;
            final heroX = shown(hero, true);
            final heroY = shown(hero, false);
            if (Math.abs(heroX - Math.round(heroX)) > 0.0001 || Math.abs(heroY - Math.round(heroY)) > 0.0001) offGrid++;
        }
        viewport.destroy();
        check('density $density, catching up: $uneven frames that did not move as asked', uneven == 0);
        check('density $density, catching up: $offGrid frames with the hero off the grid', offGrid == 0);

    }

/// With an image

    #if (web && clay)

    static inline final FINE:Int = 4;

    var tiles:Texture;

    var face:Texture;

    /** Pseudo random, the same on every run. */
    var seed:Int = 12345;

    function random():Int {

        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        return (seed >> 8) & 0xff;

    }

    function makeTexture(width:Int, height:Int, cell:Int):Texture {

        final pixels = new UInt8Array(width * height * 4);
        for (y in 0...height) for (x in 0...width) {
            if (x % cell == 0 && y % cell == 0) seed = (x * 7919 + y * 104729 + width) & 0x7fffffff;
            final i = (y * width + x) * 4;
            // Every pixel differs from its neighbours, in blocks of different tints
            final tint = ((Std.int(x / cell) * 31 + Std.int(y / cell) * 17) % 5) * 30;
            pixels[i] = (tint + (x * 53 + y * 11) % 90) & 0xff;
            pixels[i + 1] = (60 + (x * 17 + y * 71) % 150) & 0xff;
            pixels[i + 2] = (200 - tint + (x * 5 + y * 3) % 40) & 0xff;
            pixels[i + 3] = 255;
        }
        final texture = Texture.fromPixels(width, height, pixels);
        texture.filter = NEAREST;
        return texture;

    }

    /**
     * The same world for the viewport and for the reference.
     * @return The hero
     */
    function buildWorld(parent:Visual):Quad {

        final ground = new Quad();
        ground.texture = tiles;
        ground.size(tiles.width * 4, tiles.height * 4);
        ground.frame(0, 0, tiles.width, tiles.height);
        ground.scale(1, 1);
        ground.depth = 1;
        ground.roundTranslation = 1;
        parent.add(ground);
        for (i in 0...4) {
            final more = new Quad();
            more.texture = tiles;
            more.pos((i % 2) * tiles.width, Std.int(i / 2) * tiles.height);
            more.depth = 1;
            parent.add(more);
        }

        final multiplied = new Quad();
        multiplied.color = 0x8090FF;
        multiplied.blending = MULTIPLY;
        multiplied.size(60, 40);
        multiplied.pos(150, 100);
        multiplied.depth = 2;
        parent.add(multiplied);

        final hero = new Quad();
        hero.texture = face;
        hero.anchor(0.5, 0.5);
        hero.depth = 3;
        parent.add(hero);

        final hat = new Quad();
        hat.color = Color.YELLOW;
        hat.size(6, 3);
        hat.pos(5, -2);
        hero.add(hat);

        final added = new Quad();
        added.color = 0x402010;
        added.blending = ADD;
        added.size(50, 60);
        added.pos(175, 80);
        added.depth = 4;
        parent.add(added);

        final front = new Quad();
        front.color = 0x203040;
        front.size(8, 30);
        front.pos(188, 95);
        front.depth = 5;
        parent.add(front);

        return hero;

    }

    function images(done:()->Void):Void {

        tiles = makeTexture(128, 128, 16);
        face = makeTexture(16, 16, 4);

        // Scroll and place of the hero: at rest on the grid, then between two big pixels
        final cases:Array<Array<Float>> = [
            [20, 30, 180, 110],
            [20.5, 30.75, 180.25, 110.5],
            [0, 0, 6.75, 5.25],
            [63.25, 12, 190, 99.75]
        ];
        var next:()->Void = null;
        var index = 0;
        next = () -> {
            if (index == cases.length) {
                betweenSteps(() -> quadsAsMeshes(() -> bigPixels(() -> onScreen(done))));
                return;
            }
            final one = cases[index++];
            inFilter(one[0], one[1], one[2], one[3], next);
        };
        next();

    }

    /**
     * A fine viewport in a filter, and the same world drawn `FINE` times bigger in a
     * plain texture: the two textures must hold the same pixels.
     */
    function inFilter(scrollX:Float, scrollY:Float, heroX:Float, heroY:Float, done:()->Void):Void {

        final outer = new Filter();
        outer.size(WIDTH, HEIGHT);
        outer.textureFilter = NEAREST;
        App.app.screen.add(outer);
        final viewport = new PixelViewport();
        viewport.size(WIDTH, HEIGHT);
        viewport.fixedDensity = FINE;
        // Found by itself, or given
        if (heroX == 190) viewport.outputFilter = outer;
        outer.content.add(viewport);
        final hero = buildWorld(viewport.content);
        hero.pos(heroX, heroY);
        viewport.smoothMotion(hero);

        final reference = new Filter();
        reference.size(WIDTH * FINE, HEIGHT * FINE);
        reference.density = 1;
        reference.textureFilter = NEAREST;
        reference.scale(1.0 / FINE);
        reference.pos(0, HEIGHT);
        App.app.screen.add(reference);
        final world = new Visual();
        world.scale(FINE);
        world.pos(-scrollX * FINE, -scrollY * FINE);
        reference.content.add(world);
        buildWorld(world).pos(heroX, heroY);

        // The hero has just moved: it stays where it is, between two big pixels
        var frames = 0;
        final moveX = heroX != Math.round(heroX) ? 0.001 : 0;
        final moveY = heroY != Math.round(heroY) ? 0.001 : 0;
        hero.pos(heroX - moveX * 4, heroY - moveY * 4);
        App.app.onUpdate(outer, delta -> {
            frames++;
            if (frames <= 4) {
                hero.pos(heroX - moveX * (4 - frames), heroY - moveY * (4 - frames));
                viewport.scroll(scrollX, scrollY);
            }
            else if (frames == 6) {
                final name = 'scroll $scrollX, $scrollY, hero $heroX, $heroY';
                compare(name, outer.renderTexture.fetchPixels(), reference.renderTexture.fetchPixels(), WIDTH * FINE, HEIGHT * FINE);
                outer.destroy();
                reference.destroy();
                App.app.onceImmediate(done);
            }
        });

    }

    /**
     * A view that moves on its own can be between two steps: what is drawn then is half
     * of the image of each step, so that a slow scroll shows no step at all.
     */
    function betweenSteps(done:()->Void):Void {

        final step = 1.0 / FINE;
        drawnAt(20, 20, before -> drawnAt(20 + step, 20 + step, after -> drawnAt(20, 20 + step * 0.5, half -> {
            var wrong = 0;
            var changing = 0;
            for (i in 0...WIDTH * FINE * HEIGHT * FINE) {
                final at = i * 4;
                for (channel in 0...3) {
                    final low = before[at + channel];
                    final high = after[at + channel];
                    if (low != high) changing++;
                    if (Math.abs(half[at + channel] - (low + high) * 0.5) > 2) wrong++;
                }
            }
            check('between two steps: the two steps differ ($changing values)', changing > 1000);
            check('between two steps: $wrong values are not half of each step', wrong == 0);
            done();
        })));

    }

    /**
     * What a fine viewport in a filter draws once it scrolled from a position to another
     * in four frames, with nothing to follow.
     */
    function drawnAt(from:Float, to:Float, done:UInt8Array->Void):Void {

        final outer = new Filter();
        outer.size(WIDTH, HEIGHT);
        outer.textureFilter = NEAREST;
        App.app.screen.add(outer);
        final viewport = new PixelViewport();
        viewport.size(WIDTH, HEIGHT);
        viewport.fixedDensity = FINE;
        outer.content.add(viewport);
        buildWorld(viewport.content).pos(180, 110);

        var frames = 0;
        App.app.onUpdate(outer, delta -> {
            frames++;
            if (frames <= 4) {
                viewport.scroll(from + (to - from) * frames / 4, 30);
            }
            else if (frames == 6) {
                final pixels = outer.renderTexture.fetchPixels();
                outer.destroy();
                App.app.onceImmediate(() -> done(pixels));
            }
        });

    }

    function compare(name:String, pixels:UInt8Array, expected:UInt8Array, width:Int, height:Int):Void {

        if (pixels.length != expected.length || pixels.length != width * height * 4) {
            check('$name: ${pixels.length} values, ${expected.length} expected for $width x $height', false);
            return;
        }
        var different = 0;
        var first = '';
        var plain = true;
        for (i in 0...width * height) {
            final at = i * 4;
            if (pixels[at] != expected[at] || pixels[at + 1] != expected[at + 1] || pixels[at + 2] != expected[at + 2]) {
                if (different == 0) first = ' (first at ${i % width}, ${Std.int(i / width)}: ${pixels[at]} ${pixels[at + 1]} ${pixels[at + 2]}, expected ${expected[at]} ${expected[at + 1]} ${expected[at + 2]})';
                different++;
            }
            if (expected[at] != expected[0] || expected[at + 1] != expected[1]) plain = false;
        }
        check('$name: the reference shows something', !plain);
        check('$name: $different pixels differ$first', different == 0);

    }

    /**
     * Quads of all sorts, to compare with the same ones drawn through meshes.
     */
    function buildQuads(parent:Visual, asMesh:Bool):Void {

        final all:Array<Quad> = [];

        final ground = new Quad();
        ground.texture = tiles;
        ground.depth = 1;
        parent.add(ground);

        // An image in a sheet, resized
        final framed = new Quad();
        framed.texture = tiles;
        framed.frame(16, 32, 32, 16);
        framed.scale(2, 3);
        framed.pos(140, 10);
        framed.depth = 2;
        all.push(framed);

        // Turned and skewed around its middle, tinted, half transparent
        final turned = new Quad();
        turned.texture = face;
        turned.anchor(0.5, 0.5);
        turned.scale(4);
        turned.rotation = 30;
        turned.skewX = 10;
        turned.color = 0xFFC080;
        turned.alpha = 0.6;
        turned.pos(70, 80);
        turned.depth = 3;
        all.push(turned);

        // Added to what is behind, with a child
        final added = new Quad();
        added.texture = face;
        added.blending = ADD;
        added.scale(3);
        added.pos(200, 90);
        added.depth = 4;
        all.push(added);
        final child = new Quad();
        child.color = Color.YELLOW;
        child.size(6, 3);
        child.pos(5, -2);
        added.add(child);
        all.push(child);

        // Without a texture
        final plain = new Quad();
        plain.color = 0x8090FF;
        plain.blending = MULTIPLY;
        plain.size(60, 40);
        plain.pos(20, 120);
        plain.depth = 5;
        all.push(plain);

        // An image stored turned in its sheet
        final stored = new Quad();
        stored.texture = tiles;
        stored.frame(48, 16, 24, 12);
        stored.rotateFrame = true;
        stored.pos(250, 20.5);
        stored.depth = 6;
        all.push(stored);

        for (quad in all) {
            if (quad.parent == null) parent.add(quad);
            if (asMesh) quad.drawAsMesh();
        }

    }

    /**
     * A quad drawn through a mesh gives the same pixels as the quad.
     */
    function quadsAsMeshes(done:()->Void):Void {

        final direct = new Filter();
        direct.size(WIDTH, HEIGHT);
        direct.density = 2;
        direct.textureFilter = NEAREST;
        App.app.screen.add(direct);
        buildQuads(direct.content, false);

        final through = new Filter();
        through.size(WIDTH, HEIGHT);
        through.density = 2;
        through.textureFilter = NEAREST;
        App.app.screen.add(through);
        buildQuads(through.content, true);

        var frames = 0;
        App.app.onUpdate(direct, delta -> {
            frames++;
            if (frames == 4) {
                compare('quads drawn as meshes', through.renderTexture.fetchPixels(), direct.renderTexture.fetchPixels(), WIDTH * 2, HEIGHT * 2);
                direct.destroy();
                through.destroy();
                App.app.onceImmediate(done);
            }
        });

    }

    /** Big pixels that hold more than one color, in a texture `FINE` times finer. */
    function mixedBigPixels(pixels:UInt8Array, width:Int, height:Int):Int {

        var mixed = 0;
        for (row in 0...Std.int(height / FINE)) for (column in 0...Std.int(width / FINE)) {
            final from = (row * FINE * width + column * FINE) * 4;
            var same = true;
            for (y in 0...FINE) for (x in 0...FINE) {
                final at = ((row * FINE + y) * width + column * FINE + x) * 4;
                if (pixels[at] != pixels[from] || pixels[at + 1] != pixels[from + 1] || pixels[at + 2] != pixels[from + 2]) same = false;
            }
            if (!same) mixed++;
        }
        return mixed;

    }

    /**
     * An image that is resized shows the steps of the texture, and keeps its big
     * pixels with `snapToPixelGrid()`.
     */
    function bigPixels(done:()->Void):Void {

        final outer = new Filter();
        outer.size(WIDTH, HEIGHT);
        outer.textureFilter = NEAREST;
        App.app.screen.add(outer);
        final viewport = new PixelViewport();
        viewport.size(WIDTH, HEIGHT);
        viewport.fixedDensity = FINE;
        outer.content.add(viewport);

        // One and a half times bigger, on whole big pixels
        final resized = new Quad();
        resized.texture = tiles;
        resized.frame(16, 32, 32, 32);
        resized.scale(1.5);
        resized.pos(40, 40);
        viewport.content.add(resized);

        final turned = new Quad();
        turned.texture = face;
        turned.anchor(0.5, 0.5);
        turned.scale(3);
        turned.rotation = 30;
        turned.pos(220, 90);
        viewport.content.add(turned);

        var frames = 0;
        var before = 0;
        var beforeTurned = 0;
        App.app.onUpdate(outer, delta -> {
            frames++;
            viewport.scroll(0, 0);
            if (frames == 4) {
                final pixels = outer.renderTexture.fetchPixels();
                before = mixedBigPixels(pixels, WIDTH * FINE, HEIGHT * FINE);
                turned.visible = false;
                viewport.snapToPixelGrid(resized, PixelGridOrigin.WORLD);
                viewport.snapToPixelGrid(turned);
            }
            else if (frames == 30) {
                final resizedMesh = resized.drawnAsMesh();
                final turnedMesh = turned.drawnAsMesh();
                check('big pixels: drawn through meshes', resizedMesh != null && turnedMesh != null);
                check('big pixels: one shader for all', resizedMesh != null && turnedMesh != null && resizedMesh.shader == turnedMesh.shader && resizedMesh.shader != null);
                final pixels = outer.renderTexture.fetchPixels();
                final after = mixedBigPixels(pixels, WIDTH * FINE, HEIGHT * FINE);
                beforeTurned = before;
                check('big pixels: an image resized had $before mixed big pixels', before > 100);
                check('big pixels: $after mixed big pixels left on the grid of the world', after == 0);
                turned.visible = true;
                resized.visible = false;
            }
            else if (frames == 34) {
                // Turned, on its own grid: big pixels of the image, three times bigger, with clean edges
                final pixels = outer.renderTexture.fetchPixels();
                var colors = new Map<Int, Bool>();
                var count = 0;
                for (i in 0...WIDTH * FINE * HEIGHT * FINE) {
                    final at = i * 4;
                    final color = (pixels[at] << 16) | (pixels[at + 1] << 8) | pixels[at + 2];
                    if (!colors.exists(color)) {
                        colors.set(color, true);
                        count++;
                    }
                }
                // The 256 pixels of the image and the background, nothing blended
                check('big pixels: $count colors in an image that is turned', count > 200 && count <= 257);
                viewport.snapToPixelGrid(turned, VISUAL, false);
                check('big pixels: a quad given back draws itself', turned.drawnAsMesh() == null && !turned.transparent);
                viewport.destroy();
                check('big pixels: given back when the viewport is destroyed', resized.drawnAsMesh() == null && !resized.transparent);
                outer.destroy();
                App.app.onceImmediate(done);
            }
        });

    }

    /**
     * Without a filter around: the viewport enlarges itself to the pixels of the
     * screen. Drawn in a texture that has these pixels, to read them.
     */
    function onScreen(done:()->Void):Void {

        final screen = App.app.screen;
        final scale = screen.density;
        final expected = PixelViewport.densityForScale(scale, 6);
        final scrollX = 20 + 1 / expected;
        final scrollY = 30;

        final shown = new RenderTexture(WIDTH, HEIGHT, scale);
        shown.filter = NEAREST;
        final viewport = new PixelViewport();
        viewport.size(WIDTH, HEIGHT);
        shown.add(viewport);
        buildWorld(viewport.content).pos(180, 110);

        // The same world, as many times bigger as a big pixel has pixels of the screen
        final pixels = Math.floor(scale);
        final reference = new Filter();
        reference.size(WIDTH * pixels, HEIGHT * pixels);
        reference.density = 1;
        reference.textureFilter = NEAREST;
        reference.scale(1.0 / pixels);
        screen.add(reference);
        final world = new Visual();
        world.scale(pixels);
        world.pos(-scrollX * pixels, -scrollY * pixels);
        reference.content.add(world);
        buildWorld(world).pos(180, 110);

        var frames = 0;
        App.app.onUpdate(viewport, delta -> {
            frames++;
            viewport.scroll(scrollX, scrollY);
            if (frames == 6) {
                check('on screen: density ${viewport.density} for $scale screen pixels', viewport.density == expected);
                check('on screen: no filter around', @:privateAccess viewport.boundFilter == null);
                if (scale == Math.floor(scale)) {
                    compare('on screen', shown.fetchPixels(), reference.renderTexture.fetchPixels(), Std.int(shown.nativeWidth), Std.int(shown.nativeHeight));
                }
                else {
                    App.app.logger.info('pixel-viewport: screen not compared, $scale screen pixels for a big pixel');
                }
                viewport.destroy();
                shown.destroy();
                reference.destroy();
                App.app.onceImmediate(done);
            }
        });

    }

    #end

}

/**
 * What happens on one axis.
 */
private class Axis {

    /** How many times the hero went a step one way, then back, on screen. */
    public var trembles:Int = 0;

    final steps:Array<Int> = [];

    var view:Null<Float> = null;

    var place:Float = 0;

    var way:Int = 0;

    var wayAge:Int = 0;

    public function new() {}

    public function add(viewPosition:Float, heroPosition:Float, watched:Bool):Void {

        final newPlace = viewPosition + heroPosition;
        if (view != null) {
            steps.push(Std.int(viewPosition - view));
            wayAge++;
            if (newPlace != place) {
                final newWay = newPlace > place ? 1 : -1;
                // Changing way after a while is the start or the end of the walk
                if (watched && way != 0 && newWay != way && wayAge < 15) trembles++;
                way = newWay;
                wayAge = 0;
            }
        }
        view = viewPosition;
        place = newPlace;

    }

    /** Steps against the walk. */
    public function backwards(way:Int):Int {

        var count = 0;
        for (step in steps) if (step * way < 0) count++;
        return count;

    }

}
