package ceramic;

/**
 * A keyframe of a track of audio events: the event that is triggered when
 * the timeline goes over its frame.
 *
 * @see TimelineAudioEventTrack
 */
@:structInit
class TimelineAudioEventKeyframe extends TimelineKeyframe {

    /**
     * The id of the event (`bank#name`).
     */
    public var value:String;

    public function new(value:String, index:Int, easing:Easing) {

        super(index, easing);

        this.value = value;

    }

}
