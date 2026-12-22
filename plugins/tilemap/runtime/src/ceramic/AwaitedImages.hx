package ceramic;

/**
 * Counts the images of tilesets that another `Assets` instance is already
 * loading. A tilemap or a file of levels that uses them is complete only
 * once they have all arrived.
 */
class AwaitedImages {

    var pending:Int = 0;

    var success:Bool = true;

    var callback:(success:Bool)->Void = null;

    public function new() {}

    /**
     * Waits for an image that is not loaded yet.
     * @param owner The entity that waits: nothing is called after it is destroyed
     * @param asset The image. Its load is started if nothing else will do it in time
     * @param done Called when the image is there, or could not be loaded
     */
    public function add(owner:Entity, asset:ImageAsset, done:(success:Bool)->Void):Void {

        pending++;
        var over = false;
        final end = (isSuccess:Bool) -> {
            if (over) return;
            over = true;
            done(isSuccess);
            if (!isSuccess) success = false;
            pending--;
            finishIfReady();
        };
        asset.onceComplete(owner, end);
        asset.onceDestroy(owner, _ -> end(false));

        // The image may be scheduled after the asset that waits for it: when assets are loaded
        // one at a time, each would wait for the other. With a delay between assets, the
        // image is loaded without looking at its status: starting it here would load it twice
        final assets = asset.owner;
        final startsByItself = assets != null && assets.scheduleMethod == PARALLEL && assets.delayBetweenXAssets > 0;
        if (asset.status == NONE && !startsByItself) {
            asset.load();
        }

    }

    /**
     * Sets what to call when every image is there: right now if there is none to wait for.
     */
    public function whenReady(callback:(success:Bool)->Void):Void {

        this.callback = callback;
        finishIfReady();

    }

    function finishIfReady():Void {

        if (pending == 0 && callback != null) {
            final callback = this.callback;
            this.callback = null;
            callback(success);
        }

    }

}
