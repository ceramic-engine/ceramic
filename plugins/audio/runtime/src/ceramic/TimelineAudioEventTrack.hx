package ceramic;

/**
 * A track of a timeline that triggers audio events.
 *
 * Each keyframe names an event. It is triggered when the timeline, while
 * it plays, goes over the frame of the keyframe: once each time, turns of
 * a loop included. A jump of the timeline (`seek()`, a label) triggers
 * nothing by itself; playing on from a frame that has a keyframe triggers
 * that one.
 *
 * In a fragment, such a track is made for a field whose type is
 * `ceramic.AudioEventId`: `audioTrigger` of a visual plays the event once
 * from where the visual is, `audioEvent` makes the visual carry it.
 *
 * ```haxe
 * var track = new TimelineAudioEventTrack();
 * track.add(new TimelineAudioEventKeyframe('player#footstep', 12, NONE));
 * track.onTrigger(this, (track, keyframe) -> {
 *     audio.play(cast keyframe.value);
 * });
 * timeline.add(cast track);
 * ```
 *
 * @see TimelineAudioEventKeyframe
 * @see Timelines
 */
class TimelineAudioEventTrack extends TimelineTrack<TimelineAudioEventKeyframe> {

    /**
     * Triggered for each keyframe the timeline goes over while it plays.
     */
    @event function trigger(track:TimelineAudioEventTrack, keyframe:TimelineAudioEventKeyframe);

    /** Where the track was the last time it was applied, or -1 */
    var lastPosition:Float = -1;

    override function apply(forceChange:Bool = false):Void {

        final from = lastPosition;
        final to = position;
        lastPosition = to;

        // Only a timeline that plays triggers: a jump does not
        if (timeline == null || !timeline.advancing || from < 0 || from == to) return;

        // The position of a track stops at its last keyframe while its timeline goes on: the keyframe
        // of that last frame is triggered when the track gets there, and is not again at the next turn
        final list = keyframes;
        final end:Float = size;
        if (to > from) {
            for (i in 0...list.length) {
                final keyframe = list[i];
                final index = keyframe.index;
                if ((index >= from && index < to) || (index == to && to == end)) emitTrigger(this, keyframe);
            }
        }
        else {
            // A turn of a loop: what is left of the end of the track, then its start
            if (from < end) {
                for (i in 0...list.length) {
                    final keyframe = list[i];
                    if (keyframe.index >= from) emitTrigger(this, keyframe);
                }
            }
            for (i in 0...list.length) {
                final keyframe = list[i];
                if (keyframe.index < to) emitTrigger(this, keyframe);
            }
        }

    }

}
