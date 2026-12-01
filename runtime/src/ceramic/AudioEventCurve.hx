package ceramic;

/**
 * A curve from a parameter to the volume, the pan or the pitch of an audio
 * event: how much of an engine sound is heard depending on its speed, for
 * instance.
 *
 * @see AudioEvent
 */
class AudioEventCurve {

    /**
     * The name of the parameter the curve reads: one of the event, or one
     * of the mixer.
     */
    public var param:String;

    /**
     * What the curve drives: `volume` (multiplied), `pitch` (multiplied)
     * or `pan` (added).
     */
    public var target:String;

    public var curve:AudioCurve;

    public function new(param:String, target:String, curve:AudioCurve) {

        this.param = param;
        this.target = target;
        this.curve = curve;

    }

}
