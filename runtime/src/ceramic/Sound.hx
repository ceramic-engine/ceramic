package ceramic;

import ceramic.Assets;
import ceramic.Shortcuts.*;

/**
 * Represents a loaded sound that can be played multiple times.
 * 
 * Sound instances are typically created by loading audio assets,
 * but can also be created from raw PCM sample data.
 * 
 * Features:
 * - Multiple simultaneous playback instances
 * - Volume, pan, and pitch control
 * - A bus to play on, for collective control and filters
 * - Looping support
 * 
 * Each time you call `play()`, a new SoundPlayer instance is created,
 * allowing the same sound to be played multiple times simultaneously.
 * 
 * ```haxe
 * // Load and play a sound
 * var sound = assets.sound('jump');
 * sound.volume = 0.8;
 * sound.play();
 * 
 * // Play with custom parameters
 * var player = sound.play(0, true, 0.5, -0.3, 1.2);
 * 
 * // Create sound from raw samples
 * var customSound = Sound.fromSamplesBuffer(
 *     samples, frameCount, 2, 44100, true
 * );
 * ```
 * 
 * @see SoundPlayer
 * @see SoundAsset
 * @see AudioBus
 */
class Sound extends Entity {

    /**
     * The backend audio resource containing the actual audio data.
     */
    public var backendItem:backend.AudioResource;

    /**
     * The asset this sound was loaded from, if any.
     * Automatically destroyed when the sound is destroyed.
     */
    public var asset:SoundAsset;

    /**
     * The bus this sound plays on, unless another one is given to `play()`.
     * The master bus (`audio.master`) by default. Setting it does not move
     * the players that are already playing.
     */
    public var bus(get, set):AudioBus;
    function get_bus():AudioBus {
        // A bus that was destroyed since: back to the master bus
        if (_bus == null || _bus.destroyed) return audio.master;
        return _bus;
    }
    function set_bus(bus:AudioBus):AudioBus {
        _bus = bus;
        return bus;
    }

    var _bus:AudioBus = null;

/// Lifecycle

    /**
     * Create a new sound from raw PCM sample data.
     * Useful for procedural audio generation or custom audio processing.
     * 
     * @param buffer Float32Array containing the raw PCM samples
     * @param samples Number of sample frames (total samples divided by channel count)
     * @param channels Number of audio channels (1 = mono, 2 = stereo, etc.)
     * @param sampleRate Sample rate in Hz (e.g., 44100, 48000)
     * @param interleaved Whether the PCM data is interleaved (LRLRLR...) or planar (LLL...RRR...)
     * @return A new Sound instance ready to be played
     */
    public static function fromSamplesBuffer(buffer:Float32Array, samples:Int, channels:Int, sampleRate:Float, interleaved:Bool):Sound {

        var backendItem = app.backend.audio.createFromSamplesBuffer(buffer, samples, channels, sampleRate, interleaved);
        return new Sound(backendItem);

    }

    /**
     * Create a new Sound from a backend audio resource.
     * Usually you don't call this directly - use asset loading or fromSamplesBuffer instead.
     * @param backendItem The backend audio resource
     */
    public function new(backendItem:backend.AudioResource) {

        super();

        this.backendItem = backendItem;

    }

    override function destroy() {

        super.destroy();

        // Stop what is still playing this sound
        final players = audio.players;
        var i = players.length - 1;
        while (i >= 0) {
            if (i < players.length && players[i].sound == this) players[i].stop();
            i--;
        }

        if (asset != null) asset.destroy();

        app.backend.audio.destroy(backendItem);
        backendItem = null;

    }

/// Public API

    /**
     * Default volume when playing this sound.
     * Range: 0.0 (silent) to 1.0 (full volume)
     * The volume of the bus it plays on applies on top of it.
     */
    public var volume:Float = 0.5;

    /**
     * Default pan when playing this sound.
     * Range: -1.0 (full left) to 1.0 (full right)
     * 0.0 = center (default)
     */
    public var pan:Float = 0;

    /**
     * Default pitch when playing this sound.
     * 1.0 = normal pitch (default)
     * 0.5 = one octave lower
     * 2.0 = one octave higher
     */
    public var pitch:Float = 1;

    /**
     * Sound duration in seconds.
     * Read-only property calculated from the audio data.
     */
    public var duration(get, never):Float;
    inline function get_duration():Float {
        return app.backend.audio.getDuration(backendItem);
    }

    /**
     * Provide the decoded samples of this sound as a buffer.
     *
     * The buffer has the layout audio filter worklets process, on every target:
     * 32 bit float samples in the -1 to 1 range, planar (every sample of the first
     * channel, then every sample of the second one, not interleaved), so the sample
     * at `index` of `channel` is `buffer[channel * samples + index]`.
     *
     * The buffer is a copy: changing it doesn't change the sound. Use
     * `Sound.fromSamplesBuffer()` to create a sound from samples.
     *
     * ```haxe
     * sound.toSamplesBuffer((buffer, samples, channels, sampleRate) -> {
     *     if (buffer != null) {
     *         var peaks = AudioPeaks.compute(buffer, samples, channels, 200);
     *     }
     * });
     * ```
     *
     * @param done Called with the buffer, the number of samples of one channel, the
     *             number of channels and the sample rate in Hz. The buffer is `null`
     *             (and the other values `0`) when the samples can't be provided:
     *             streamed sounds, or a target without audio data.
     */
    public function toSamplesBuffer(done:(buffer:Float32Array, samples:Int, channels:Int, sampleRate:Float)->Void):Void {

        if (backendItem == null) {
            done(null, 0, 0, 0);
            return;
        }

        app.backend.audio.getSamplesBuffer(backendItem, done);

    }

    /**
     * Play the sound with optional parameters.
     * Creates a new SoundPlayer instance for this playback.
     *
     * If volume/pan/pitch are not provided, the sound's default values are used.
     * What is heard also depends on the bus the sound plays on, and on the
     * master bus (see `AudioBus`).
     *
     * @param position Start position in seconds (0 = beginning)
     * @param loop Whether to loop the sound continuously
     * @param volume Volume override (0-1, null = use default)
     * @param pan Pan override (-1 to 1, null = use default)
     * @param pitch Pitch override (1 = normal, null = use default)
     * @param bus Bus to play on (null = use sound's default bus)
     * @return A SoundPlayer instance to control this specific playback
     */
    public function play(position:Float = 0, loop:Bool = false, ?volume:Float, ?pan:Float, ?pitch:Float, ?bus:AudioBus):SoundPlayer {

        if (volume == null) volume = this.volume;
        if (pan == null) pan = this.pan;
        if (pitch == null) pitch = this.pitch;
        if (bus == null || bus.destroyed) bus = this.bus;

        return new SoundPlayer(this, bus, volume, pan, pitch, position, loop);

    }

    /**
     * Play the sound from a given time of the audio clock (see
     * `audio.time`), to the sample on the targets that keep time that way
     * (see `audio.preciseTiming`). This is how a sound is made to start
     * exactly when another one reaches a bar, for instance.
     *
     * ```haxe
     * // Half a second from now
     * var player = sound.playAt(audio.time + 0.5);
     * ```
     *
     * @param time When the sound starts, in seconds of the audio clock. A
     *             time that is past starts it as soon as possible.
     * @param position Start position in seconds (0 = beginning)
     * @param loop Whether to loop the sound continuously
     * @param volume Volume override (0-1, null = use default)
     * @param pan Pan override (-1 to 1, null = use default)
     * @param pitch Pitch override (1 = normal, null = use default)
     * @param bus Bus to play on (null = use sound's default bus)
     * @return A SoundPlayer instance to control this specific playback
     */
    public function playAt(time:Float, position:Float = 0, loop:Bool = false, ?volume:Float, ?pan:Float, ?pitch:Float, ?bus:AudioBus):SoundPlayer {

        if (volume == null) volume = this.volume;
        if (pan == null) pan = this.pan;
        if (pitch == null) pitch = this.pitch;
        if (bus == null || bus.destroyed) bus = this.bus;

        return new SoundPlayer(this, bus, volume, pan, pitch, position, loop, time >= 0 ? time : 0);

    }

}
