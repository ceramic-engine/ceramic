package ceramic;

/**
 * One of the sounds an audio event can play.
 *
 * @see AudioEvent
 */
class AudioEventSound {

    /**
     * The name of the sound asset, as in `assets.sound(name)`.
     */
    public var sound:String;

    /**
     * How often this sound is picked compared to the others of the event:
     * a sound of weight 2 comes twice as often as a sound of weight 1.
     */
    public var weight:Float = 1;

    public function new(sound:String, weight:Float = 1) {

        this.sound = sound;
        this.weight = weight;

    }

}
