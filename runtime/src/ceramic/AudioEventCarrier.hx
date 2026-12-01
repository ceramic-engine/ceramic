package ceramic;

import ceramic.Shortcuts.*;

/**
 * What makes a visual carry audio events: the sound "placed" in the scene.
 *
 * A visual gets one the first time its `audioEvent` or its `audioTrigger`
 * is set, so a visual that carries no sound pays nothing for it.
 *
 * `event` plays as long as the visual is there and active, and stops with
 * the fade out of the event when the visual goes, is made inactive, or
 * carries another event. `trigger()` plays an event once. In both cases
 * what plays follows the visual: with an event that has a `position`
 * block, its pan and its volume come from where the visual is on screen.
 *
 * An event whose bank is not loaded yet starts when the bank arrives.
 *
 * @see Visual.audioEvent
 * @see Visual.audioTrigger
 */
class AudioEventCarrier extends Entity implements Component {

    /** The name a visual keeps its carrier under, among its components. */
    public static inline final NAME:String = 'audioEventCarrier';

    public var entity:Visual;

    /**
     * The event the visual carries, or `null`.
     */
    public var event(default, set):AudioEventId = null;
    function set_event(event:AudioEventId):AudioEventId {
        if (this.event == event) return event;
        this.event = event;
        stopCarried();
        startCarried();
        return event;
    }

    /**
     * The event that was last triggered, or `null`.
     */
    public var lastTriggered(default, null):AudioEventId = null;

    /**
     * What plays for `event`, if it does.
     */
    public var instance(default, null):AudioEventInstance = null;

    /** The carrier looks at its visual each frame: it carries an event */
    var watching:Bool = false;

    /**
     * The carried event was started since the visual is active. An event
     * that is not a loop is played once, not again each frame.
     */
    var started:Bool = false;

    /**
     * The carrier of a visual.
     * @param create Gives the visual one when it has none
     * @return The carrier, or `null` when the visual has none and `create` is false
     */
    public static function of(visual:Visual, create:Bool = false):Null<AudioEventCarrier> {

        var carrier:AudioEventCarrier = cast visual.component(NAME);
        if (carrier == null && create && !visual.destroyed) {
            carrier = new AudioEventCarrier();
            visual.component(NAME, carrier);
        }
        return carrier;

    }

    function bindAsComponent():Void {

        // Nothing to bind: what plays is checked while something is carried

    }

    /**
     * Plays an event once, from where the visual is.
     * @return What plays, or `null` when the event is not there
     */
    public function trigger(id:AudioEventId):Null<AudioEventInstance> {

        lastTriggered = id;
        if (id == null || entity == null || !entity.active) return null;

        final found = resolve(id);
        if (found == null) return null;

        final played = found.play();
        if (played != null && !played.destroyed) played.follow(entity);
        return played;

    }

    function resolve(id:AudioEventId):Null<AudioEvent> {

        final text:String = id;
        if (text == null || text.length == 0) return null;
        return audio.event(id.bank, id.name);

    }

    function startCarried():Void {

        started = false;
        if (event == null || entity == null) {
            setWatching(false);
            return;
        }

        // Looked at each frame from now on: the bank may arrive later, the visual may be put aside
        setWatching(true);
        tryStart();

    }

    function tryStart():Void {

        if (!entity.active) return;

        final found = resolve(event);
        if (found == null) return;

        final played = found.play();
        if (played == null || played.destroyed) return;

        started = true;
        played.follow(entity);
        instance = played;
        played.onDestroy(this, _ -> {
            if (instance == played) instance = null;
        });

    }

    function stopCarried():Void {

        final playing = instance;
        instance = null;
        if (playing != null && !playing.destroyed) playing.stop();

    }

    function setWatching(watching:Bool):Void {

        if (this.watching == watching) return;
        this.watching = watching;
        if (watching) app.onUpdate(this, check);
        else app.offUpdate(check);

    }

    function check(delta:Float):Void {

        if (entity == null || event == null) {
            setWatching(false);
            return;
        }

        if (!entity.active) {
            // An inactive visual is silent, and its event starts again when it comes back
            if (instance != null) stopCarried();
            started = false;
        }
        else if (instance == null && !started) {
            tryStart();
        }

    }

    override function destroy() {

        setWatching(false);
        stopCarried();

        super.destroy();

    }

}
