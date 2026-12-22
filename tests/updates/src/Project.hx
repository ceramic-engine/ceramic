package;

import ceramic.App;
import ceramic.Entity;
import ceramic.InitSettings;

/**
 * Checks of what is updated each frame (see `check.sh`): something destroyed
 * by another one earlier in the same frame is left alone, and arcade physics
 * collides with a tilemap layer that has no tileset.
 */
class Project extends Entity {

    var checks = 0;

    var failures = 0;

    function new(settings:InitSettings) {

        super();

        settings.targetWidth = 320;
        settings.targetHeight = 240;

        App.app.onceReady(this, ready);

    }

    function ready() {

        // In the order they are updated: the first one destroys the second
        final hunter = new Hunter();
        final hunted = new Hunter();
        hunter.prey = hunted;

        final sprite = new Prey();
        final target = new Prey();
        sprite.target = target;

        App.app.onceXUpdates(this, 5, () -> {
            check('state machine: updated', hunter.updates > 1);
            check('state machine: destroyed', hunted.destroyed);
            check('state machine: no update once destroyed', hunted.late == 0);
            check('sprite: updated', sprite.updates > 1);
            check('sprite: destroyed', target.destroyed);
            check('sprite: no update once destroyed', target.late == 0);
            try {
                collisionWithoutTileset();
            }
            catch (e:Dynamic) {
                check('collision without tileset: $e', false);
            }
            App.app.logger.info('updates: $checks checks, $failures failed');
            #if (headless && nodejs)
            js.Node.process.exit(failures == 0 ? 0 : 1);
            #end
        });

    }

    /**
     * A layer used only for collisions may have values that belong to no tileset.
     */
    function collisionWithoutTileset():Void {

        final data = new ceramic.TilemapData();
        data.width = 64;
        data.height = 64;
        final layerData = new ceramic.TilemapLayerData();
        layerData.name = 'walls';
        layerData.columns = 4;
        layerData.rows = 4;
        layerData.tileWidth = 16;
        layerData.tileHeight = 16;
        layerData.tiles = [for (i in 0...16) new ceramic.TilemapTile(i >= 8 ? 1 : 0)];
        data.layers = [layerData];
        data.tilesets = [];

        final tilemap = new ceramic.Tilemap();
        tilemap.tilemapData = data;
        tilemap.initArcadePhysics();
        tilemap.collidableLayers = ['walls'];
        tilemap.computeContent();

        final quad = new ceramic.Quad();
        quad.size(8, 8);
        quad.pos(20, 26);
        quad.initArcadePhysics();
        check('collision without tileset', App.app.arcade.world.overlap(quad, tilemap.layer('walls')));
        quad.pos(20, 4);
        quad.initArcadePhysics();
        check('no collision without tileset', !App.app.arcade.world.overlap(quad, tilemap.layer('walls')));
        quad.destroy();
        tilemap.destroy();

    }

    function check(name:String, ok:Bool):Void {

        checks++;
        if (!ok) {
            failures++;
            App.app.logger.error('FAILED $name');
        }

    }

}
