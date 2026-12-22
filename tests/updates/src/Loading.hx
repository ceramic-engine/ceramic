package;

import ceramic.App;
import ceramic.Preloadable;
import ceramic.PreloadStatus;
import ceramic.Preloader;
import ceramic.Scene;

/** A preloader that shows nothing, with a fade out that can take a few frames. */
class Loading extends Preloader {

    public var slowFadeOut:Bool = false;

    override function createGraphics():Void {

        initPreloadable();

    }

    override function fadeOut(done:()->Void):Void {

        if (slowFadeOut) App.app.onceXUpdates(this, 3, () -> done());
        else done();

    }

}

/** The scene to go to. */
class LoadedScene extends Scene {

    public var created:Int = 0;

    override function create():Void {

        created++;

    }

}

/** Something to load that is not a scene. */
class LoadedData implements Preloadable {

    var asked:Int = 0;

    public function new() {}

    public function requestPreloadUpdate(updatePreload:(progress:Int, total:Int, status:PreloadStatus)->Void):Void {

        asked++;
        updatePreload(asked < 3 ? asked : 3, 3, asked < 3 ? LOADING : SUCCESS);

    }

}
