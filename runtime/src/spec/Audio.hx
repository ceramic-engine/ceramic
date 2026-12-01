package spec;

import backend.AudioHandle;
import backend.AudioResource;
import backend.Float32Array;
import backend.LoadAudioOptions;

/**
 * Backend interface for audio operations.
 * 
 * This interface defines the contract that all backend implementations (Clay, Unity, Headless, Web)
 * must fulfill to provide audio functionality in Ceramic. It handles loading, playback control,
 * real-time effects, and bus management.
 * 
 * The audio system uses a bus-based architecture where sounds can be routed to different buses
 * for group control and effects processing. Buses are numbered: bus 0 is the master bus, which
 * every other bus plays into. The runtime gives each `ceramic.AudioBus` its number.
 */
interface Audio {

    /**
     * Loads an audio file from the specified path.
     * @param path The path to the audio file (relative to assets directory)
     * @param options Optional loading configuration (streaming, format hints, etc.)
     * @param done Callback invoked with the loaded AudioResource or null on failure
     */
    function load(path:String, ?options:LoadAudioOptions, done:AudioResource->Void):Void;

    /**
     * Creates an audio resource from raw PCM sample data.
     * @param buffer The raw audio sample data as 32-bit floats (-1.0 to 1.0 range)
     * @param samples The total number of samples in the buffer
     * @param channels The number of audio channels (1 for mono, 2 for stereo)
     * @param sampleRate The sample rate in Hz (e.g., 44100, 48000)
     * @param interleaved Whether samples are interleaved (L,R,L,R) or planar (L,L,L...,R,R,R)
     * @return A new AudioResource containing the audio data
     */
    function createFromSamplesBuffer(buffer:Float32Array, samples:Int, channels:Int, sampleRate:Float, interleaved:Bool):AudioResource;

    /**
     * Gets the decoded samples of an audio resource.
     *
     * The buffer given to `done` has the same layout on every backend, which is also
     * the one audio filter worklets process: 32 bit float samples in the -1 to 1 range,
     * planar (every sample of the first channel, then every sample of the second one,
     * and so on, not interleaved). Its length is `samples * channels`.
     *
     * The buffer is a copy: changing it doesn't change the audio resource.
     *
     * When the samples can't be provided (streamed audio, a backend without audio data),
     * `done` is called with a `null` buffer and `0` for the other values.
     *
     * @param audio The audio resource to read
     * @param done Called with the buffer, the number of samples of one channel,
     *             the number of channels and the sample rate in Hz
     */
    function getSamplesBuffer(audio:AudioResource, done:(buffer:Float32Array, samples:Int, channels:Int, sampleRate:Float)->Void):Void;

    /**
     * Checks if the backend supports hot-reloading of audio files.
     * When true, the audio system can detect file changes and reload automatically.
     * @return True if hot-reload is supported, false otherwise
     */
    function supportsHotReloadPath():Bool;

    /**
     * Gets the duration of an audio resource in seconds.
     * @param audio The audio resource to query
     * @return The duration in seconds, or -1 if unknown (e.g., for streams)
     */
    function getDuration(audio:AudioResource):Float;

    /**
     * Resumes the audio context after user interaction.
     * This is required on web platforms where audio contexts start suspended
     * until user interaction occurs (click, touch, etc.).
     * @param done Callback invoked with true on success, false on failure
     */
    function resumeAudioContext(done:Bool->Void):Void;

    /**
     * Destroys an audio resource and frees its memory.
     * After calling this, the AudioResource should not be used.
     * @param audio The audio resource to destroy
     */
    function destroy(audio:AudioResource):Void;

    /**
     * Plays an audio resource with the specified parameters.
     * @param audio The audio resource to play
     * @param volume The playback volume (0.0 to 1.0, default 0.5)
     * @param pan The stereo panning (-1.0 for left, 0.0 for center, 1.0 for right)
     * @param pitch The playback pitch/speed multiplier (1.0 is normal speed)
     * @param position The starting position in seconds
     * @param loop Whether to loop playback when reaching the end
     * @param bus The audio bus to route this sound through (0 is the master bus,
     *            which every other bus plays into)
     * @return An AudioHandle for controlling the playing sound
     */
    function play(audio:AudioResource, volume:Float = 0.5, pan:Float = 0, pitch:Float = 1, position:Float = 0, loop:Bool = false, bus:Int = 0):AudioHandle;

    /**
     * Pauses playback of an audio handle.
     * The sound can be resumed from the same position with resume().
     * @param handle The audio handle to pause
     */
    function pause(handle:AudioHandle):Void;

    /**
     * Resumes playback of a paused audio handle.
     * Playback continues from where it was paused.
     * @param handle The audio handle to resume
     */
    function resume(handle:AudioHandle):Void;

    /**
     * Stops playback of an audio handle.
     * Unlike pause, this cannot be resumed - the handle becomes invalid.
     * @param handle The audio handle to stop
     */
    function stop(handle:AudioHandle):Void;

    /**
     * Gets the current volume of an audio handle.
     * @param handle The audio handle to query
     * @return The current volume (0.0 to 1.0)
     */
    function getVolume(handle:AudioHandle):Float;

    /**
     * Sets the volume of an audio handle.
     * @param handle The audio handle to modify
     * @param volume The new volume (0.0 to 1.0)
     */
    function setVolume(handle:AudioHandle, volume:Float):Void;

    /**
     * Gets the current stereo panning of an audio handle.
     * @param handle The audio handle to query
     * @return The current pan value (-1.0 for left, 0.0 for center, 1.0 for right)
     */
    function getPan(handle:AudioHandle):Float;

    /**
     * Sets the stereo panning of an audio handle.
     * @param handle The audio handle to modify
     * @param pan The new pan value (-1.0 for left, 0.0 for center, 1.0 for right)
     */
    function setPan(handle:AudioHandle, pan:Float):Void;

    /**
     * Gets the current pitch/speed multiplier of an audio handle.
     * @param handle The audio handle to query
     * @return The current pitch multiplier (1.0 is normal speed)
     */
    function getPitch(handle:AudioHandle):Float;

    /**
     * Sets the pitch/speed multiplier of an audio handle.
     * This affects both pitch and playback speed proportionally.
     * @param handle The audio handle to modify
     * @param pitch The new pitch multiplier (0.5 = half speed/octave down, 2.0 = double speed/octave up)
     */
    function setPitch(handle:AudioHandle, pitch:Float):Void;

    /**
     * Gets the current playback position of an audio handle.
     * @param handle The audio handle to query
     * @return The current position in seconds
     */
    function getPosition(handle:AudioHandle):Float;

    /**
     * Sets the playback position of an audio handle.
     * @param handle The audio handle to modify
     * @param position The new position in seconds
     */
    function setPosition(handle:AudioHandle, position:Float):Void;

    /**
     * Changes whether an audio handle that is playing or paused loops.
     * @param handle The audio handle to modify
     * @param loop Whether playback restarts when reaching the end
     */
    function setLoop(handle:AudioHandle, loop:Bool):Void;

    /**
     * Sets the function called when a sound that does not loop reaches its
     * end by itself. It is not called for a sound that was stopped. Called
     * on the main thread; the handle is not valid anymore after the call.
     * @param complete The function to call, with the handle of the sound
     */
    function bindComplete(complete:(handle:AudioHandle)->Void):Void;

    /**
     * Whether this backend keeps time to the sample: sounds started in a
     * batch start together, `playAt()` starts a sound at a time of the
     * audio clock, and a loop region is followed without a gap.
     *
     * When it does not, these calls still work, but a sound starts when its
     * call reaches the audio engine: sounds meant to be heard as one can be
     * a few milliseconds apart.
     */
    function supportsPreciseTiming():Bool;

    /**
     * The time of the audio clock, in seconds: what the `time` of `playAt()`
     * refers to. It moves forward as the audio engine produces sound, by
     * steps of one audio block.
     */
    function getTime():Float;

    /**
     * Starts a batch: what is asked until `endBatch()` (sounds played,
     * paused, resumed, their volume, pan, pitch or position changed) is
     * heard from the same instant on, and the sounds played in the batch
     * start together. Batches can be nested. Keep a batch short.
     */
    function beginBatch():Void;

    /**
     * Ends a batch started with `beginBatch()`.
     */
    function endBatch():Void;

    /**
     * Same as `play()`, for a sound that starts at a given time of the
     * audio clock (see `getTime()`). A time that is past, or negative,
     * starts the sound as soon as possible.
     * @param time When the sound starts, in seconds of the audio clock
     * @return An AudioHandle for controlling the playing sound
     */
    function playAt(audio:AudioResource, volume:Float, pan:Float, pitch:Float, position:Float, loop:Bool, bus:Int, time:Float):AudioHandle;

    /**
     * Sets the part of a sound it loops on: when the sound loops and reaches
     * `end`, it goes on from `start`, without a gap. A sound that is past
     * `end` plays to its own end first. When the sound does not loop (or
     * stops looping), it plays on to its own end.
     * Has no effect on a streamed sound.
     * @param handle The audio handle to modify
     * @param start Start of the loop, in seconds from the start of the sound
     * @param end End of the loop, in seconds. `0` or less is the end of the sound
     */
    function setLoopRegion(handle:AudioHandle, start:Float, end:Float):Void;

    /**
     * Makes a sound end when it reaches a position, instead of its own end.
     * A sound that loops on a part that ends before that position keeps
     * looping. Has no effect on a streamed sound.
     * @param handle The audio handle to modify
     * @param position Where the sound ends, in seconds from its start. `0`
     *                 or less is the end of the sound
     */
    function setEndPosition(handle:AudioHandle, position:Float):Void;

    /**
     * Brings the volume of an audio handle to a value over a duration. The
     * audio engine does it, so the fade is smooth whatever the frame rate.
     * Setting the volume replaces a fade that is running.
     * @param handle The audio handle to modify
     * @param volume The volume to reach
     * @param duration The duration of the fade, in seconds
     */
    function fadeVolume(handle:AudioHandle, volume:Float, duration:Float):Void;

    /**
     * Brings the volume of a bus to a value over a duration, as
     * `fadeVolume()` does for a sound.
     * @param bus The audio bus number (0 for the master bus)
     * @param volume The volume to reach
     * @param duration The duration of the fade, in seconds
     */
    function fadeBusVolume(bus:Int, volume:Float, duration:Float):Void;

    /**
     * Sets the volume of a bus, applied after the filters of that bus.
     * Bus 0 is the master bus: every other bus plays into it, so its volume
     * and its filters apply to everything that is heard.
     * @param bus The audio bus number (0 for the master bus)
     * @param volume The new volume of the bus (1.0 by default)
     */
    function setBusVolume(bus:Int, volume:Float):Void;

    /**
     * Gets the level of a bus: the highest sample of what left it lately,
     * after its filters and its volume. `0` is silence, `1` is full scale,
     * more is a bus that clips. Meant to be read once per frame, to show a
     * meter or to follow how loud a bus is.
     * @param bus The audio bus number (0 for the master bus)
     */
    function getBusLevel(bus:Int):Float;

    /**
     * Releases what the backend holds for a bus that is not used anymore.
     * Its filters were removed and its sounds stopped before this is called.
     * Never called for the master bus.
     * @param bus The audio bus number
     */
    function destroyBus(bus:Int):Void;

    /**
     * Adds an audio filter to a bus for real-time effects processing.
     * Filters are processed in the order they are added.
     * @param bus The audio bus number to add the filter to
     * @param filter The AudioFilter instance to add (e.g., LowPassFilter, HighPassFilter)
     * @param onReady Callback invoked when the filter is ready to process audio
     */
    function addFilter(bus:Int, filter:ceramic.AudioFilter, onReady:(bus:Int)->Void):Void;

    /**
     * Removes an audio filter from a bus.
     * @param bus The audio bus number to remove the filter from
     * @param filterId The ID of the filter to remove (from AudioFilter.id)
     */
    function removeFilter(bus:Int, filterId:Int):Void;

    /**
     * Notifies the backend that a filter's parameters have changed.
     * This allows the backend to update real-time processing accordingly.
     * @param bus The audio bus number containing the filter
     * @param filterId The ID of the filter whose parameters changed
     */
    function filterParamsChanged(bus:Int, filterId:Int):Void;

}
