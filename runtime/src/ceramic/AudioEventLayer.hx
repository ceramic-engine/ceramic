package ceramic;

/**
 * One of the layers of an audio event: sounds that play together, on the
 * same timeline, each with its own level. The drums, the bass and the lead
 * of a music are three layers, and a parameter can bring each of them in
 * with a curve.
 *
 * The sounds of the layers of an event are meant to have the same length.
 *
 * @see AudioEvent
 */
class AudioEventLayer {

    /**
     * The name of the layer.
     */
    public var name:String;

    /**
     * Volume of the layer, multiplied with the one of the event.
     */
    public var volume:Float = 1;

    /**
     * The sounds the layer can play: one is picked each time the event is
     * played, by weight.
     */
    public var sounds:Array<AudioEventSound> = [];

    /**
     * What parameters do to this layer: `volume` (multiplied) or `pan`
     * (added). A layer has no pitch of its own: layers stay together.
     */
    public var curves:Array<AudioEventCurve> = [];

    public function new(name:String) {

        this.name = name;

    }

}
