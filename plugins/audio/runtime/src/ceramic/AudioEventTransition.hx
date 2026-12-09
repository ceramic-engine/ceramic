package ceramic;

/**
 * Says when an audio event goes from a section to another one, once the
 * code asked for it with `instance.goTo()`.
 *
 * @see AudioEvent
 */
class AudioEventTransition {

    /**
     * The name of the section the event is in, or `*` for any.
     */
    public var from:String = '*';

    /**
     * The name of the section the event goes to, or `*` for any.
     */
    public var to:String = '*';

    /**
     * When the change happens: `now`, at the next `beat`, at the next
     * `bar`, or at the `end` of the section the event is in.
     */
    public var when:String = 'now';

    /**
     * With `now`: how long the two sections are heard together, one
     * fading out and the other one fading in, in seconds.
     */
    public var fade:Float = 0;

    public function new() {}

}
