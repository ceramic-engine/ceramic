package ceramic;

import ceramic.Shortcuts.*;

/**
 * One playing instance of an audio event: what `audio.play()` returns.
 *
 * ```haxe
 * var music = audio.play(Banks.MUSIC.LEVEL1);
 * music.volume = 0.5;
 * music.onceComplete(this, () -> trace('over'));
 *
 * // A music with sections: the event says when the change happens
 * music.goTo('battle');
 *
 * // Leaves its loop and plays its ending, then completes
 * music.finish();
 *
 * // Or stops with the fade out set on the event
 * music.stop();
 * ```
 *
 * The volume, pitch and pan of an instance are its own: they apply on top
 * of those of its event, then of its bus and of the master bus.
 *
 * The instance is destroyed when its sound reaches its end or when it is
 * stopped. `complete` is emitted in the first case only.
 *
 * @see AudioEvent
 */
class AudioEventInstance extends Entity {

    /**
     * How long before it is heard a sound is scheduled, when it has to
     * start at a known time of the audio clock: the audio engine must get
     * it in time.
     */
    static inline final SCHEDULE_LEAD:Float = 0.06;

    /**
     * Emitted when the sound reached its end by itself. Not emitted when the
     * instance is stopped. The instance is destroyed right after.
     */
    @event function complete();

    /**
     * Emitted when the instance enters a section of its event. Told at the
     * frame that follows: to do something on the very sample, schedule it.
     * @param name The name of the section
     */
    @event function section(name:String);

    /**
     * Emitted at each beat of an event that has a tempo, with the number
     * of the beat counted from the start of the sound. Told at the frame
     * that follows the beat.
     */
    @event function beat(index:Int);

    /**
     * The event this instance plays.
     */
    public var event(default, null):AudioEvent;

    /**
     * The sound that was picked for this instance: the one of its first
     * layer when the event has layers.
     */
    public var sound(default, null):Sound;

    /**
     * The sounds that were picked for this instance, one for each layer.
     */
    public var sounds(default, null):ReadOnlyArray<Sound>;

    /**
     * Volume of this instance, multiplied with the one of its event.
     */
    public var volume(default, set):Float = 1;
    function set_volume(volume:Float):Float {
        if (this.volume == volume) return volume;
        this.volume = volume;
        applyVolume();
        return volume;
    }

    /**
     * Pitch of this instance, multiplied with the one of its event.
     */
    public var pitch(default, set):Float = 1;
    function set_pitch(pitch:Float):Float {
        if (this.pitch == pitch) return pitch;
        this.pitch = pitch;
        applyPitch();
        return pitch;
    }

    /**
     * Pan of this instance, added to the one of its event.
     */
    public var pan(default, set):Float = 0;
    function set_pan(pan:Float):Float {
        if (this.pan == pan) return pan;
        this.pan = pan;
        applyPan();
        return pan;
    }

    /**
     * Whether this instance was paused with `pause()`.
     */
    public var paused(default, null):Bool = false;

    /**
     * `true` once `stop()` was called with a fade that is still running.
     */
    public var stopping(default, null):Bool = false;

    /**
     * `true` once `finish()` was called: the instance does not loop anymore
     * and plays on to its end.
     */
    public var finishing(default, null):Bool = false;

    /**
     * `PLAYING` (also while it waits for the delay of its event), `PAUSED`
     * (by itself or because its bus is paused) or `STOPPED`.
     */
    public var state(get, never):SoundPlayerState;
    function get_state():SoundPlayerState {
        if (destroyed) return STOPPED;
        if (player != null) return player.state;
        return paused ? PAUSED : PLAYING;
    }

    /**
     * Playback position, in seconds from the start of the sound.
     */
    public var position(get, never):Float;
    function get_position():Float {
        if (player == null) return 0;
        // Computed from when the players started: the position the engine
        // gives only moves block by block
        if (clocked) return paused ? pausedPosition : positionAt(audio.time);
        return player.position;
    }

    /**
     * The name of the section the instance is in. `null` when its event
     * has no section, or before its sound starts.
     */
    public var currentSection(get, never):String;
    function get_currentSection():String {
        return sectionIndex >= 0 && sectionIndex < event.sections.length ? event.sections[sectionIndex].name : null;
    }

    /**
     * The name of the section the instance was asked to go to and is not
     * in yet: it waits for the beat, the bar or the end the event says.
     * `null` when it waits for none.
     */
    public var nextSection(get, never):String;
    function get_nextSection():String {
        return pendingIndex >= 0 && pendingIndex < event.sections.length ? event.sections[pendingIndex].name : null;
    }

    /**
     * The player of the sound: the one of its first layer when the event
     * has layers. `null` while the instance waits for the delay of its event.
     */
    public var player(default, null):SoundPlayer = null;

    /**
     * The players of the sounds, one for each layer.
     */
    public var players(get, never):ReadOnlyArray<SoundPlayer>;
    inline function get_players():ReadOnlyArray<SoundPlayer> {
        return _players;
    }

    var _players:Array<SoundPlayer> = [];

    /** What the random variation of the event gave to this instance */
    var volumeFactor:Float;

    var pitchFactor:Float;

    var startOffset:Float;

    /** Gain of the fade in and of the fade out, from 0 to 1 */
    var fadeGain:Float = 1;

    var fadeTween:Tween = null;

    /** Gain of the players that came in with a faded change of section, from 0 to 1 */
    var crossGain:Float = 1;

    var crossTween:Tween = null;

    /** Time left before the sound starts, when the event has a delay */
    var delayLeft:Float = 0;

    /**
     * The visual this instance follows, if any (see `follow()`).
     */
    public var followed(default, null):Visual = null;

    /** The values of this instance for the parameters of its event */
    var localParams:Array<AudioParam> = null;

    /** What the curves of the event give now */
    var curveVolume:Float = 1;

    var curvePan:Float = 0;

    var curvePitch:Float = 1;

    /** What the curves of each layer give now */
    var layerVolumes:Array<Float> = null;

    var layerPans:Array<Float> = null;

    /** What the position of the followed visual gives now */
    var positionVolume:Float = 1;

    var positionPan:Float = 0;

/// Timeline

    /**
     * Whether the players were started at a known time of the audio clock:
     * where they are is then computed from that time, to the sample,
     * instead of being read from the engine block by block.
     */
    var clocked:Bool = false;

    /** The time of the audio clock the players were at `anchorPosition` */
    var anchorTime:Float = 0;

    var anchorPosition:Float = 0;

    /** The pitch positions are computed with */
    var anchorPitch:Float = 1;

    /** Whether the players loop, and on which part */
    var looping:Bool = false;

    var loopFrom:Float = 0;

    var loopTo:Float = 0;

    /** The section the players are in, or -1 */
    var sectionIndex:Int = -1;

    /** The section a scheduled change goes to, or -1 */
    var pendingIndex:Int = -1;

    /** The time of the audio clock the scheduled change happens at */
    var pendingTime:Float = 0;

    /** The players that take over at the scheduled change: they are waiting, silent, for its time */
    var pendingPlayers:Array<SoundPlayer> = null;

    /** Players that are on their way out: they fade, or end at the change */
    var outgoing:Array<SoundPlayer> = [];

    /** The position the players were paused at */
    var pausedPosition:Float = 0;

    var lastBeat:Int = -1;

    static var _point:Point = new Point();

    @:allow(ceramic.AudioEvent)
    @:allow(ceramic.Audio)
    private function new(event:AudioEvent, sounds:Array<Sound>, volumeFactor:Float, pitchFactor:Float, startOffset:Float) {

        super();

        this.event = event;
        this.sounds = sounds != null ? sounds : [];
        this.sound = sounds != null && sounds.length > 0 ? sounds[0] : null;
        this.volumeFactor = volumeFactor;
        this.pitchFactor = pitchFactor;
        this.startOffset = startOffset;

        if (sound == null) {
            // Nothing to play: the instance is over already
            destroy();
            return;
        }

        event._instances.push(this);
        @:privateAccess audio._instances.push(this);

        if (event.delay > 0) {
            delayLeft = event.delay;
            app.onUpdate(this, updateDelay);
        }
        else {
            start();
        }

    }

    function updateDelay(delta:Float):Void {

        if (paused) return;

        delayLeft -= delta;
        if (delayLeft <= 0) {
            app.offUpdate(updateDelay);
            start();
        }

    }

    function resolveBus():AudioBus {

        var bus = audio.master;
        if (event.bus != null) {
            bus = audio.bus(event.bus);
            if (bus == null) bus = audio.createBus(event.bus);
        }
        return bus;

    }

    function start():Void {

        if (event.fadeIn > 0) fadeGain = 0;

        var offset = startOffset;
        if (offset < 0) offset = 0;

        // Where the sound starts in the timeline of its event
        sectionIndex = sectionAt(offset);
        setLoopForSection(offset);

        // So that the sound starts where its parameters and its position put it
        computeDynamics();

        final started = startPlayers(offset, event.hasTimeline, false);

        if (started == null) {
            // The backend plays nothing (audio is disabled or suspended)
            destroy();
            return;
        }

        takePlayers(started);

        if (paused) {
            pausedPosition = offset;
            for (i in 0..._players.length) _players[i].pause();
        }

        if (event.fadeIn > 0) fadeTo(1, event.fadeIn, false);

        // The section the sound starts in is told at the next update, so
        // that who just got the instance can listen to it
        announceSection = sectionIndex >= 0;

    }

    var announceSection:Bool = false;

    /** What a section asks when the sound gets into it by itself: to go somewhere else at its end */
    function followSection(index:Int):Void {

        final section = event.sections[index];
        if (section.then != null && !finishing && clocked && pendingIndex == -1) {
            final target = event.sectionIndex(section.then);
            if (target != -1 && target != index) scheduleSection(target, 'end');
        }

    }

    /**
     * Starts one player for each layer, together.
     * @param clock Whether they start at a known time of the audio clock
     * @param silent Whether they start at volume 0 (they fade in)
     * @param time The time of the audio clock they start at, when it is set already
     * @return The players, or `null` if nothing can play. `anchorTime` and
     *         `anchorPosition` are NOT changed: see `takePlayers()`
     */
    function startPlayers(offset:Float, clock:Bool, silent:Bool, time:Float = -1):Null<Array<SoundPlayer>> {

        final bus = resolveBus();
        final result:Array<SoundPlayer> = [];
        final pitch = effectivePitch();
        final pan = effectivePan();

        clock = clock && audio.preciseTiming;
        if (clock && time < 0) time = audio.time + SCHEDULE_LEAD;
        startedTime = clock ? time : -1;
        startedPosition = offset;

        audio.beginBatch();

        for (i in 0...sounds.length) {
            final volume = silent ? 0.0 : layerVolume(i);
            final layerPan = clampPan(pan + (layerPans != null && i < layerPans.length ? layerPans[i] : 0));
            final layerPlayer = clock
                ? sounds[i].playAt(time, offset, looping, volume, layerPan, pitch, bus)
                : sounds[i].play(offset, looping, volume, layerPan, pitch, bus);
            if (layerPlayer.destroyed) {
                for (j in 0...result.length) result[j].stop();
                audio.endBatch();
                return null;
            }
            if (looping && (loopFrom > 0 || loopTo > 0)) {
                layerPlayer.setLoopRegion(loopFrom, loopTo);
            }
            result.push(layerPlayer);
        }

        audio.endBatch();

        return result;

    }

    /** What the last `startPlayers()` started its players at */
    var startedTime:Float = -1;

    var startedPosition:Float = 0;

    /**
     * Makes players the ones of this instance: the instance ends with the
     * first of them, and positions are computed from when they started.
     */
    function takePlayers(list:Array<SoundPlayer>):Void {

        if (player != null) {
            player.offComplete(playerComplete);
            player.offDestroy(playerDestroyed);
        }

        _players = list;
        player = list[0];
        player.onceComplete(this, playerComplete);
        player.onDestroy(this, playerDestroyed);

        clocked = startedTime >= 0;
        anchorTime = startedTime;
        anchorPosition = startedPosition;
        anchorPitch = effectivePitch();
        lastBeat = -1;

    }

/// Timeline: sections and loops

    /** The length of the sound, in seconds */
    inline function soundDuration():Float {

        return sound != null ? sound.duration : 0;

    }

    /** The index of the section a position is in, or -1 */
    function sectionAt(position:Float):Int {

        final sections = event.sections;
        var result = -1;
        for (i in 0...sections.length) {
            if (sections[i].start <= position + 0.000001) result = i;
        }
        return result;

    }

    /** Where a section ends: the start of the next one, or the end of the sound */
    function sectionEnd(index:Int):Float {

        final sections = event.sections;
        if (index >= 0 && index + 1 < sections.length) return sections[index + 1].start;
        return soundDuration();

    }

    /**
     * Sets whether the sound loops and on which part, from the section it
     * is in, or from the loop of an event without sections.
     */
    function setLoopForSection(position:Float):Void {

        if (event.sections.length > 0) {
            final section = sectionIndex >= 0 ? event.sections[sectionIndex] : null;
            if (section != null && section.loop && !finishing) {
                looping = true;
                loopFrom = section.start;
                loopTo = sectionEnd(sectionIndex);
            }
            else {
                looping = false;
                loopFrom = 0;
                loopTo = 0;
            }
        }
        else {
            looping = event.loop && !finishing;
            loopFrom = event.loopStart;
            loopTo = event.loopEnd;
        }

    }

    /** The end of the part the sound loops on */
    inline function loopLimit():Float {

        final duration = soundDuration();
        return loopTo > 0 && loopTo < duration ? loopTo : duration;

    }

    /**
     * Where the players are at a time of the audio clock, computed from
     * when they started: to the sample, whatever the size of the blocks
     * the audio engine works with.
     */
    function positionAt(time:Float):Float {

        var linear = anchorPosition + (time - anchorTime) * anchorPitch;
        if (linear < anchorPosition) linear = anchorPosition;

        if (looping) {
            final limit = loopLimit();
            final length = limit - loopFrom;
            if (length > 0 && anchorPosition < limit && linear >= limit) {
                return loopFrom + (linear - limit) % length;
            }
        }

        final duration = soundDuration();
        return duration > 0 && linear > duration ? duration : linear;

    }

    /**
     * The time of the audio clock the players reach a position that is
     * ahead of them (after going back to the start of their loop if needed).
     */
    function timeOfPosition(target:Float, now:Float):Float {

        final current = positionAt(now);
        var ahead = target - current;
        if (ahead < 0 && looping) {
            ahead = (loopLimit() - current) + (target - loopFrom);
        }
        if (ahead < 0) ahead = 0;
        // Not before the players themselves start
        final from = now > anchorTime ? now : anchorTime;
        return from + ahead / (anchorPitch > 0 ? anchorPitch : 1);

    }

    /** Positions are computed from here on: the pitch or the loop changed */
    function reanchor():Void {

        if (!clocked) return;

        final now = audio.time;
        if (now > anchorTime) {
            anchorPosition = positionAt(now);
            anchorTime = now;
        }
        anchorPitch = effectivePitch();

    }

    function applyLoop():Void {

        for (i in 0..._players.length) {
            final layerPlayer = _players[i];
            if (looping) layerPlayer.setLoopRegion(loopFrom, loopTo);
            layerPlayer.loop = looping;
        }

    }

    /**
     * Goes to a section of the event. When the change happens is what the
     * transitions of the event say: now, at the next beat, at the next bar
     * or at the end of the section the instance is in.
     *
     * ```haxe
     * music.goTo('battle');
     * ```
     *
     * Asking for another section while a change is waiting replaces it.
     *
     * @param name The name of the section
     * @return `false` if the event has no section with that name
     */
    public function goTo(name:String):Bool {

        if (destroyed) return false;

        final target = event.sectionIndex(name);
        if (target == -1) {
            log.warning('Audio event ${event.name}: no section named $name');
            return false;
        }

        if (player == null || paused) {
            // Not started, or paused: it starts or resumes in that section
            wantedIndex = target;
            return true;
        }

        cancelPending();

        if (target == sectionIndex && !finishing) return true;

        var when = 'now';
        var fade = 0.0;
        final fromName = currentSection;
        for (i in 0...event.transitions.length) {
            final transition = event.transitions[i];
            if ((transition.from == '*' || transition.from == fromName) && (transition.to == '*' || transition.to == name)) {
                when = transition.when;
                fade = transition.fade;
                break;
            }
        }

        // A beat needs a tempo, and a time to wait for needs a clock
        if ((when == 'beat' || when == 'bar') && event.tempo <= 0) when = 'now';
        if (!clocked) when = 'now';

        if (when == 'now') {
            changeSectionNow(target, fade);
        }
        else {
            scheduleSection(target, when);
        }

        return true;

    }

    /** The section to be in once the sound starts or resumes, or -1 */
    var wantedIndex:Int = -1;

    function changeSectionNow(target:Int, fade:Float):Void {

        final previous = _players;
        final offset = event.sections[target].start;

        if (player != null) {
            player.offComplete(playerComplete);
            player.offDestroy(playerDestroyed);
            player = null;
        }

        sectionIndex = target;
        setLoopForSection(offset);

        final started = startPlayers(offset, true, fade > 0);
        if (started == null) {
            destroy();
            return;
        }

        // The players that leave: faded out, or cut when the new ones are heard
        final out = fade > 0 ? fade : 0.02;
        for (i in 0...previous.length) {
            outgoing.push(previous[i]);
            watchOutgoing(previous[i]);
            previous[i].fadeOut(out);
        }

        takePlayers(started);

        if (crossTween != null) {
            final tween = crossTween;
            crossTween = null;
            tween.destroy();
        }
        if (fade > 0) {
            crossGain = 0;
            final tween = Tween.start(this, Easing.LINEAR, fade, 0, 1, function(value, time) {
                crossGain = value;
                applyVolume();
            });
            crossTween = tween;
            tween.onceComplete(this, function() {
                if (crossTween == tween) crossTween = null;
            });
        }
        else {
            crossGain = 1;
            applyVolume();
        }

        emitSection(event.sections[target].name);

    }

    function scheduleSection(target:Int, when:String):Void {

        final now = audio.time;
        final current = positionAt(now);
        final rate = anchorPitch > 0 ? anchorPitch : 1.0;

        // Where the section the players are in ends
        final sectionLimit = looping ? loopLimit() : (sectionIndex >= 0 ? sectionEnd(sectionIndex) : soundDuration());

        // The first place to change at that leaves the engine the time to
        // get the change: walked along what the players will play, back to
        // the start of their loop included. `ahead` is how far it is.
        var step = 0.0;
        if (when == 'beat' || when == 'bar') {
            step = 60.0 / event.tempo;
            if (when == 'bar') step *= event.beatsPerBar;
        }

        var boundary = -1.0;
        var ahead = 0.0;
        var from = current;
        var wrapped = false;
        var tries = 0;
        while (tries < 4096) {
            tries++;
            var candidate = sectionLimit;
            if (step > 0) {
                final next = (Math.floor(from / step + 0.000001) + 1) * step;
                if (next < sectionLimit - 0.000001) candidate = next;
            }
            ahead += candidate - from;
            if (ahead / rate >= SCHEDULE_LEAD) {
                boundary = candidate;
                break;
            }
            if (candidate >= sectionLimit - 0.000001) {
                // Too close to the end of the section: the players go back
                // to the start of their loop, or never get anywhere again
                if (!looping || loopFrom >= sectionLimit) break;
                from = loopFrom;
                wrapped = true;
            }
            else {
                from = candidate;
            }
        }

        if (boundary < 0) {
            changeSectionNow(target, 0);
            return;
        }

        // Not before the players themselves start
        final time = (now > anchorTime ? now : anchorTime) + ahead / rate;

        // The players that take over: silent until their time
        final keptIndex = sectionIndex;
        final keptLooping = looping;
        final keptFrom = loopFrom;
        final keptTo = loopTo;
        final keptTime = startedTime;
        final keptPosition = startedPosition;

        sectionIndex = target;
        setLoopForSection(event.sections[target].start);
        final started = startPlayers(event.sections[target].start, true, false, time);
        final targetLooping = looping;
        final targetFrom = loopFrom;
        final targetTo = loopTo;

        sectionIndex = keptIndex;
        looping = keptLooping;
        loopFrom = keptFrom;
        loopTo = keptTo;

        if (started == null) {
            startedTime = keptTime;
            startedPosition = keptPosition;
            return;
        }

        // The players that leave end at the boundary, to the sample. When
        // they go back to the start of their loop before they get to it,
        // they are told once they did: until then the boundary is behind them.
        pendingBoundary = boundary;
        pendingAskedAt = current;
        pendingEndSet = false;
        if (!wrapped) endPlayersAtBoundary();

        pendingIndex = target;
        pendingTime = time;
        pendingPlayers = started;
        pendingLooping = targetLooping;
        pendingFrom = targetFrom;
        pendingTo = targetTo;
        pendingStartedTime = startedTime;
        pendingStartedPosition = startedPosition;

        // The current players are still the ones positions are computed from
        startedTime = keptTime;
        startedPosition = keptPosition;

        // The instance must not end with the players that leave
        if (player != null) {
            player.offComplete(playerComplete);
            player.offDestroy(playerDestroyed);
        }

    }

    var pendingBoundary:Float = 0;

    /** Whether the players that leave were told where to end */
    var pendingEndSet:Bool = false;

    /** Where the players were when the change was scheduled */
    var pendingAskedAt:Float = 0;

    function endPlayersAtBoundary():Void {

        pendingEndSet = true;

        final boundary = pendingBoundary;
        final duration = soundDuration();
        audio.beginBatch();
        for (i in 0..._players.length) {
            final layerPlayer = _players[i];
            if (looping && boundary >= loopLimit() - 0.000001) {
                layerPlayer.loop = false;
            }
            if (boundary < duration - 0.000001) {
                layerPlayer.endPosition = boundary;
            }
        }
        audio.endBatch();

    }

    var pendingLooping:Bool = false;

    var pendingFrom:Float = 0;

    var pendingTo:Float = 0;

    var pendingStartedTime:Float = 0;

    var pendingStartedPosition:Float = 0;

    /** The scheduled change is due: its players are the ones of the instance now */
    function completePending():Void {

        final previous = _players;
        final target = pendingIndex;
        final started = pendingPlayers;

        pendingIndex = -1;
        pendingPlayers = null;
        player = null;

        // They end by themselves at the boundary: kept until then
        for (i in 0...previous.length) {
            if (previous[i].destroyed) continue;
            if (pendingEndSet) {
                outgoing.push(previous[i]);
                watchOutgoing(previous[i]);
            }
            else {
                // They were never told where to end: the time of the change is here already
                previous[i].stop();
            }
        }

        sectionIndex = target;
        looping = pendingLooping;
        loopFrom = pendingFrom;
        loopTo = pendingTo;
        startedTime = pendingStartedTime;
        startedPosition = pendingStartedPosition;

        takePlayers(started);
        applyVolume();

        emitSection(event.sections[target].name);

    }

    /** Takes back a change that was scheduled and did not happen yet */
    function cancelPending():Void {

        if (pendingIndex == -1) return;

        final started = pendingPlayers;
        pendingIndex = -1;
        pendingPlayers = null;

        if (started != null) {
            for (i in 0...started.length) started[i].stop();
        }

        // The players that were leaving stay
        pendingEndSet = false;
        for (i in 0..._players.length) {
            final layerPlayer = _players[i];
            layerPlayer.endPosition = 0;
            if (looping) {
                layerPlayer.setLoopRegion(loopFrom, loopTo);
                layerPlayer.loop = true;
            }
        }

        if (player != null) {
            player.onceComplete(this, playerComplete);
            player.onDestroy(this, playerDestroyed);
        }

    }

    function watchOutgoing(leaving:SoundPlayer):Void {

        leaving.onDestroy(this, function(_) {
            outgoing.remove(leaving);
        });

    }

    /**
     * Jumps to a position of the sound, in seconds from its start, and
     * goes on playing from there. Every layer jumps together, to the
     * sample where the backend keeps time (`audio.preciseTiming`).
     *
     * ```haxe
     * music.seek(12.5);
     * ```
     *
     * The instance is then in the section that position is in, and loops
     * if that section does. A change of section that was waiting is
     * forgotten. A paused instance stays paused and resumes from there.
     * A jump to the end of the sound ends the instance.
     *
     * The section the instance lands in is told by `section` at the next
     * update, when it is not the one it was in.
     *
     * @param position Where to jump to, in seconds. Kept between the
     *                 start and the end of the sound
     */
    public function seek(position:Float):Void {

        if (destroyed) return;

        final duration = soundDuration();
        if (position < 0 || Math.isNaN(position)) position = 0;
        if (duration > 0 && position > duration) position = duration;

        if (player == null) {
            // Still waiting for its delay: it starts from there
            startOffset = position;
            return;
        }

        // What was asked before the jump was about where the sound was
        if (pendingIndex != -1) cancelPending();
        wantedIndex = -1;

        final previousSection = sectionIndex;
        sectionIndex = sectionAt(position);
        setLoopForSection(position);
        lastBeat = -1;

        if (duration > 0 && position >= duration - 0.000001 && !looping) {
            // Nothing is left to play: the instance ends as when its sound does, on every backend
            player.offComplete(playerComplete);
            player.offDestroy(playerDestroyed);
            playerComplete();
            return;
        }

        if (clocked) {
            if (paused) {
                // Resuming starts the players again, from the position they were paused at
                pausedPosition = position;
            }
            else {
                // New players at a known time, as for a change of section: positions stay exact
                final previous = _players;
                player.offComplete(playerComplete);
                player.offDestroy(playerDestroyed);
                player = null;

                final started = startPlayers(position, true, false);
                if (started == null) {
                    destroy();
                    return;
                }

                // The players that leave are cut when the new ones are heard
                for (i in 0...previous.length) {
                    outgoing.push(previous[i]);
                    watchOutgoing(previous[i]);
                    previous[i].endPosition = 0;
                    previous[i].fadeOut(0.02);
                }

                takePlayers(started);
                applyVolume();
            }
        }
        else {
            // One plain sound: the engine moves it
            audio.beginBatch();
            for (i in 0..._players.length) {
                final layerPlayer = _players[i];
                layerPlayer.position = position;
                if (looping) layerPlayer.setLoopRegion(loopFrom, loopTo);
                layerPlayer.loop = looping;
            }
            audio.endBatch();
        }

        if (sectionIndex != previousSection && sectionIndex >= 0) announceSection = true;

    }

    /**
     * Lets the sound reach its end instead of looping: a music leaves its
     * loop and plays what comes after it. When the event names a section
     * to finish with, the instance goes to it first, as `goTo()` does, and
     * ends with it. `complete` is emitted at the end.
     */
    public function finish():Void {

        if (destroyed || finishing) return;

        finishing = true;

        if (player == null) return;

        final finishIndex = event.finishTo != null ? event.sectionIndex(event.finishTo) : -1;
        if (finishIndex != -1 && finishIndex != sectionIndex) {
            goTo(event.finishTo);
            return;
        }

        cancelPending();
        leaveLoop();

    }

    /** The players stop looping and play on from where they are */
    function leaveLoop():Void {

        if (!looping) return;

        reanchor();
        looping = false;
        loopFrom = 0;
        loopTo = 0;
        for (i in 0..._players.length) _players[i].loop = false;

    }

/// Parameters and position

    /**
     * Sets a parameter for this instance only. For a parameter of the
     * mixer, this instance stops following the value everything else
     * shares and keeps its own.
     *
     * ```haxe
     * var engine = audio.play(Banks.CAR.ENGINE);
     * engine.set('rpm', 0.6);
     * ```
     */
    public function set(name:String, value:Float):Void {

        if (destroyed) return;

        var param = localParam(name);
        if (param == null) {
            param = new AudioParam(name);
            var model:AudioParam = null;
            for (i in 0...event.params.length) {
                if (event.params[i].name == name) model = event.params[i];
            }
            if (model == null) model = audio.param(name);
            if (model != null) {
                param.min = model.min;
                param.max = model.max;
                param.speed = model.speed;
                param.defaultValue = model.defaultValue;
                param.jump(model.current);
            }
            if (localParams == null) localParams = [];
            localParams.push(param);
            // The first value given before the sound starts is where the parameter starts
            if (player == null) param.jump(value);
        }
        param.value = value;

    }

    /**
     * Gets the value of a parameter for this instance: its own if it has
     * one, the default of its event or the value of the mixer otherwise.
     */
    public function get(name:String):Float {

        final param = resolveParam(name);
        return param != null ? param.value : 0;

    }

    /**
     * Makes this instance follow a visual: its pan comes from how far to
     * the left or to the right of the listener the visual is on screen, and
     * its volume from its distance to the listener (see `audio.listener`
     * and the position settings of the event).
     *
     * The sound keeps its last pan and volume if the visual is destroyed.
     */
    public function follow(visual:Visual):Void {

        followed = visual;
        if (player != null) {
            applyAll();
        }

    }

    /**
     * Stops following a visual: the instance gets back the pan and the
     * volume it has without a position.
     */
    public function unfollow():Void {

        followed = null;
        positionVolume = 1;
        positionPan = 0;
        applyVolume();
        applyPan();

    }

    function localParam(name:String):Null<AudioParam> {

        if (localParams == null) return null;
        for (i in 0...localParams.length) {
            if (localParams[i].name == name) return localParams[i];
        }
        return null;

    }

    /**
     * The parameter a curve reads: the one of this instance, else the one
     * of its event, else the one of the mixer.
     */
    function resolveParam(name:String):Null<AudioParam> {

        final own = localParam(name);
        if (own != null) return own;
        for (i in 0...event.params.length) {
            if (event.params[i].name == name) return event.params[i];
        }
        return audio.param(name);

    }

    @:allow(ceramic.Audio)
    function update(delta:Float):Void {

        if (destroyed || player == null) return;

        if (!paused) updateTimeline();

        if (destroyed || player == null) return;

        if (localParams == null && followed == null && event.curves.length == 0 && event.layers.length == 0) return;

        if (localParams != null) {
            for (i in 0...localParams.length) localParams[i].update(delta);
        }

        final previousPitch = curvePitch;

        // Volumes and pans are only given to the players when they changed
        final before = dynamicsStamp();
        computeDynamics();
        if (dynamicsStamp() != before) {
            applyVolume();
            applyPan();
        }
        if (curvePitch != previousPitch) applyPitch();

    }

    /** Changes when a volume or a pan that comes from the curves or the position changed */
    function dynamicsStamp():Float {

        var stamp = curveVolume * 3.0 + positionVolume * 7.0 + curvePan * 11.0 + positionPan * 13.0;
        if (layerVolumes != null) {
            for (i in 0...layerVolumes.length) stamp += layerVolumes[i] * (17.0 + i) + layerPans[i] * (29.0 + i);
        }
        return stamp;

    }

    /** Sections, scheduled changes and beats */
    function updateTimeline():Void {

        if (!event.hasTimeline) return;

        final now = clocked ? audio.time : 0.0;

        if (announceSection) {
            announceSection = false;
            if (sectionIndex >= 0) {
                final index = sectionIndex;
                emitSection(event.sections[index].name);
                if (destroyed || player == null) return;
                if (sectionIndex == index) followSection(index);
            }
        }

        if (pendingIndex != -1) {
            if (now >= pendingTime) {
                completePending();
            }
            else if (!pendingEndSet && positionAt(now) < pendingAskedAt - 0.000001) {
                // Back at the start of their loop: the boundary is ahead of them now
                endPlayersAtBoundary();
            }
            if (destroyed || player == null) return;
        }

        final current = clocked ? positionAt(now) : player.position;

        // The sound went on into the next section by itself
        if (pendingIndex == -1 && event.sections.length > 0 && !looping) {
            final index = sectionAt(current);
            if (index != sectionIndex && index != -1) {
                sectionIndex = index;
                final section = event.sections[index];
                final finishIndex = finishing && event.finishTo != null ? event.sectionIndex(event.finishTo) : -1;

                if (section.loop && !finishing) {
                    // The loop is set before the players get to its end
                    looping = true;
                    loopFrom = section.start;
                    loopTo = sectionEnd(index);
                    applyLoop();
                }
                else if (finishing && index == finishIndex) {
                    // The section the instance finishes with is the last thing it plays
                    final limit = sectionEnd(index);
                    if (limit < soundDuration() - 0.000001) {
                        for (i in 0..._players.length) _players[i].endPosition = limit;
                    }
                }

                emitSection(section.name);
                if (destroyed || player == null) return;

                if (sectionIndex == index) followSection(index);
            }
        }

        if (event.tempo > 0) {
            final index = Math.floor(current * event.tempo / 60.0 + 0.000001);
            if (index != lastBeat) {
                final first = lastBeat == -1;
                lastBeat = index;
                // The beat the sound starts on is told too
                if (!first || index >= 0) emitBeat(index);
            }
        }

    }

    function computeDynamics():Void {

        curveVolume = 1;
        curvePan = 0;
        curvePitch = 1;

        final curves = event.curves;
        for (i in 0...curves.length) {
            final entry = curves[i];
            final param = resolveParam(entry.param);
            if (param == null) continue;
            final value = entry.curve.evaluate(param.current);
            switch entry.target {
                case 'pan': curvePan += value;
                case 'pitch': curvePitch *= value;
                default: curveVolume *= value;
            }
        }

        final layers = event.layers;
        if (layers.length > 0) {
            if (layerVolumes == null || layerVolumes.length != layers.length) {
                layerVolumes = [for (i in 0...layers.length) 1.0];
                layerPans = [for (i in 0...layers.length) 0.0];
            }
            for (i in 0...layers.length) {
                var layerGain = layers[i].volume;
                var layerPan = 0.0;
                final layerCurves = layers[i].curves;
                for (j in 0...layerCurves.length) {
                    final entry = layerCurves[j];
                    final param = resolveParam(entry.param);
                    if (param == null) continue;
                    final value = entry.curve.evaluate(param.current);
                    if (entry.target == 'pan') layerPan += value;
                    else layerGain *= value;
                }
                layerVolumes[i] = layerGain;
                layerPans[i] = layerPan;
            }
        }

        if (followed != null && !followed.destroyed) {
            final listener = audio.listener;
            followed.visualToScreen(followed.width * followed.anchorX, followed.height * followed.anchorY, _point);
            final dx = _point.x - listener.x;
            final dy = _point.y - listener.y;

            final half = screen.width * 0.5;
            var side = half > 0 ? dx / half : 0;
            if (side < -1) side = -1;
            if (side > 1) side = 1;
            positionPan = side * event.panAmount;

            if (event.silentDistance > event.fullVolumeDistance) {
                final distance = Math.sqrt(dx * dx + dy * dy);
                var t = (distance - event.fullVolumeDistance) / (event.silentDistance - event.fullVolumeDistance);
                if (t < 0) t = 0;
                if (t > 1) t = 1;
                positionVolume = event.falloff != null ? event.falloff.evaluate(t) : 1 - t;
                if (positionVolume < 0) positionVolume = 0;
            }
            else {
                positionVolume = 1;
            }
        }

    }

/// Controls

    /**
     * Pauses the instance. It can be resumed later from the same position.
     */
    public function pause():Void {

        if (paused) return;
        paused = true;

        if (player == null) return;

        if (clocked) {
            // A change that was waiting is asked again when the instance resumes
            if (pendingIndex != -1) {
                wantedIndex = pendingIndex;
                cancelPending();
            }
            pausedPosition = positionAt(audio.time);
        }

        audio.beginBatch();
        for (i in 0..._players.length) _players[i].pause();
        audio.endBatch();

    }

    /**
     * Resumes the instance from where it was paused.
     */
    public function resume():Void {

        if (!paused) return;
        paused = false;

        if (player == null) return;

        if (clocked) {
            // Started again at a known time, so that positions stay exact
            final previous = _players;
            player.offComplete(playerComplete);
            player.offDestroy(playerDestroyed);
            player = null;

            final started = startPlayers(pausedPosition, true, false);
            for (i in 0...previous.length) previous[i].stop();
            if (started == null) {
                destroy();
                return;
            }
            takePlayers(started);
            applyVolume();
        }
        else {
            audio.beginBatch();
            for (i in 0..._players.length) _players[i].resume();
            audio.endBatch();
        }

        if (wantedIndex != -1) {
            final wanted = wantedIndex;
            wantedIndex = -1;
            if (wanted < event.sections.length) goTo(event.sections[wanted].name);
        }

    }

    /**
     * Stops the instance. `complete` is not emitted.
     * @param fadeOut Duration of the fade, in seconds. The `fadeOut` of the
     *                event when not given. With `0` the sound is cut.
     */
    public function stop(?fadeOut:Float):Void {

        if (destroyed) return;

        final duration:Float = fadeOut != null ? fadeOut : event.fadeOut;

        if (duration <= 0 || player == null || paused) {
            destroy();
            return;
        }

        stopping = true;
        fadeTo(0, duration, true);

    }

    function fadeTo(gain:Float, duration:Float, stopAfter:Bool):Void {

        if (fadeTween != null) {
            final previous = fadeTween;
            fadeTween = null;
            previous.destroy();
        }

        final tween = Tween.start(this, Easing.LINEAR, duration, fadeGain, gain, function(value, time) {
            fadeGain = value;
            applyVolume();
        });
        fadeTween = tween;
        tween.onceComplete(this, function() {
            if (fadeTween == tween) fadeTween = null;
            if (stopAfter) destroy();
        });

    }

    /**
     * The volume given to the player: event, random variation, instance
     * and fade.
     */
    @:allow(ceramic.AudioEvent)
    inline function effectiveVolume():Float {

        return event.volume * volumeFactor * volume * fadeGain * curveVolume * positionVolume;

    }

    /** The volume given to the player of a layer */
    inline function layerVolume(index:Int):Float {

        return effectiveVolume() * crossGain * (layerVolumes != null && index < layerVolumes.length ? layerVolumes[index] : 1.0);

    }

    inline function effectivePitch():Float {

        return event.pitch * pitchFactor * pitch * curvePitch;

    }

    inline function effectivePan():Float {

        return clampPan(event.pan + pan + curvePan + positionPan);

    }

    inline function clampPan(value:Float):Float {

        return value < -1 ? -1 : (value > 1 ? 1 : value);

    }

    function applyVolume():Void {

        for (i in 0..._players.length) {
            final layerPlayer = _players[i];
            // Not the setter of the player: it is the instance that fades
            @:bypassAccessor layerPlayer.volume = layerVolume(i);
            @:privateAccess layerPlayer.applyVolume();
        }

    }

    function applyPitch():Void {

        if (_players.length == 0) return;

        final value = effectivePitch();
        // Positions are computed with the pitch: from here on with the new one
        reanchor();

        audio.beginBatch();
        for (i in 0..._players.length) _players[i].pitch = value;
        audio.endBatch();

    }

    function applyPan():Void {

        final value = effectivePan();
        for (i in 0..._players.length) {
            _players[i].pan = clampPan(value + (layerPans != null && i < layerPans.length ? layerPans[i] : 0));
        }

    }

    /**
     * The settings of the event changed while this instance plays
     */
    function applyAll():Void {

        computeDynamics();
        applyVolume();
        if (_players.length > 0 && _players[0].pitch != effectivePitch()) applyPitch();
        applyPan();
        if (player != null && !event.hasTimeline) player.loop = event.loop && !finishing;

    }

    function playerComplete():Void {

        if (destroyed) return;
        player = null;
        emitComplete();
        destroy();

    }

    function playerDestroyed(_):Void {

        // Stopped from somewhere else: its sound or its bus was destroyed
        if (destroyed) return;
        player = null;
        destroy();

    }

    override function destroy() {

        if (fadeTween != null) {
            final tween = fadeTween;
            fadeTween = null;
            tween.destroy();
        }
        if (crossTween != null) {
            final tween = crossTween;
            crossTween = null;
            tween.destroy();
        }

        if (player != null) {
            player.offComplete(playerComplete);
            player.offDestroy(playerDestroyed);
            player = null;
        }

        final toStop = _players;
        _players = [];
        for (i in 0...toStop.length) {
            if (!toStop[i].destroyed) toStop[i].stop();
        }

        if (pendingPlayers != null) {
            final waiting = pendingPlayers;
            pendingPlayers = null;
            for (i in 0...waiting.length) {
                if (!waiting[i].destroyed) waiting[i].stop();
            }
        }

        final leaving = outgoing;
        outgoing = [];
        for (i in 0...leaving.length) {
            if (!leaving[i].destroyed) leaving[i].stop();
        }

        if (event != null) event._instances.remove(this);
        if (audio != null) @:privateAccess audio._instances.remove(this);

        super.destroy();

    }

}
