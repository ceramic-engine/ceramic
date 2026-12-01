package ceramic;

/**
 * A part of the timeline of an audio event, with a name: the intro, the
 * exploration loop, the fight, the ending of a music. A section goes from
 * its start to the start of the next one, or to the end of the sound.
 *
 * @see AudioEvent
 * @see AudioEventInstance
 */
class AudioEventSection {

    /**
     * The name of the section.
     */
    public var name:String;

    /**
     * Where the section starts, in seconds from the start of the sound.
     */
    public var start:Float = 0;

    /**
     * Whether the section starts over when it reaches its end. When it
     * does not, what follows it in the sound plays next.
     */
    public var loop:Bool = false;

    /**
     * The name of a section to go to when this one reaches its end,
     * instead of what follows it in the sound. `null` for none.
     */
    public var then:String = null;

    public function new(name:String, start:Float = 0, loop:Bool = false) {

        this.name = name;
        this.start = start;
        this.loop = loop;

    }

}
