package backend;

#if !no_backend_docs
/**
 * Implementation class for audio handles in the headless backend.
 * 
 * This class stores all the audio playback properties that would
 * normally control audio output. In headless mode, these properties
 * are maintained for API compatibility but don't affect any actual
 * audio playback since no sound is produced.
 * 
 * The audio handle maintains the following properties:
 * - Volume: 0.0 (silent) to 1.0 (full volume)
 * - Pan: -1.0 (left) to 1.0 (right)
 * - Pitch: Playback speed multiplier (1.0 = normal)
 * - Position: Current playback position in seconds
 */
#end
class AudioHandleImpl {
    #if !no_backend_docs
    /**
     * Audio playback volume (0.0 to 1.0).
     * Default is 0.5 (50% volume).
     */
    #end
    public var volume:Float = 0.5;
    
    #if !no_backend_docs
    /**
     * Stereo pan position (-1.0 to 1.0).
     * -1.0 = full left, 0.0 = center, 1.0 = full right.
     * Default is 0.0 (center).
     */
    #end
    public var pan:Float = 0;
    
    #if !no_backend_docs
    /**
     * Playback pitch/speed multiplier.
     * 1.0 = normal speed, 2.0 = double speed, 0.5 = half speed.
     * Default is 1.0 (normal speed).
     */
    #end
    public var pitch:Float = 1;
    
    #if !no_backend_docs
    /**
     * Current playback position in seconds.
     * Default is 0.0 (beginning).
     */
    #end
    public var position:Float = 0;
    
    #if !no_backend_docs
    /**
     * Creates a new audio handle with default values.
     */
    #end
    /** Whether the sound restarts when it reaches its end */
    public var loop:Bool = false;

    /** Whether the sound is paused */
    public var paused:Bool = false;

    /** Whether the sound was stopped or reached its end */
    public var stopped:Bool = false;

    /** The bus the sound plays on */
    public var bus:Int = 0;

    /** Duration of the sound in seconds */
    public var duration:Float = 0;

    /** Start of the loop, in seconds */
    public var loopStart:Float = 0;

    /** End of the loop, in seconds. 0: the end of the sound */
    public var loopEnd:Float = 0;

    /** Where the sound ends, in seconds. 0: its own end */
    public var endPosition:Float = 0;

    /** How many times the sound went back to the start of its loop */
    public var wraps:Int = 0;

    /** The time of the audio clock the sound starts at, when it was scheduled */
    public var startTime:Float = -1;

    /** A fade of the volume that is running: where it goes and how long it still takes */
    public var fadeTo:Float = 0;

    public var fadeLeft:Float = 0;

    public function new() {}
}
