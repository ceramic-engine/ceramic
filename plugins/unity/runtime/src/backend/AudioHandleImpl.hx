package backend;

import unityengine.AudioSource;

using ceramic.Extensions;

#if !no_backend_docs
/**
 * Unity-specific implementation of an audio playback handle.
 * 
 * This class manages an individual audio playback instance, wrapping either:
 * - Unity's AudioSource component for standard playback
 * - MiniLoud audio system for buses with audio filters
 * 
 * The handle provides real-time control over playback parameters and manages
 * the lifecycle of Unity AudioSource components through an object pool to
 * minimize allocations and garbage collection.
 * 
 * Key features:
 * - Lazy AudioSource allocation (only when play() is called)
 * - Automatic AudioSource recycling when playback completes
 * - Support for audio bus routing with effects
 * - Alternative MiniLoud backend for filtered audio
 * 
 * @see backend.Audio The main audio backend that creates handles
 * @see AudioSources The AudioSource pool manager
 * @see MiniLoudAudio Alternative audio system for filtered playback
 */
#end
class AudioHandleImpl {

    #if !no_backend_docs
    /** Shared AudioSources pool manager */
    #end
    static var _audioSources:AudioSources = null;

    #if !no_backend_docs
    /** Every handle that is playing or paused, on either playback path */
    #end
    static var _live:Array<AudioHandleImpl> = [];

    static var _ended:Array<AudioHandleImpl> = [];

    #if !no_backend_docs
    /**
     * The volume set on each bus (1.0 when never set). Unity mixes the
     * busses side by side, so a bus volume is applied to each voice of the
     * bus, with the volume of the master bus (0) on top.
     */
    #end
    static var _busVolumes:Array<Float> = [];

    #if !no_backend_docs
    /** Called when a sound that does not loop reaches its end */
    #end
    static var _complete:(handle:AudioHandle)->Void = null;

    static function busVolume(busIndex:Int):Float {
        return busIndex >= 0 && busIndex < _busVolumes.length ? _busVolumes[busIndex] : 1.0;
    }

    static function setBusVolume(busIndex:Int, volume:Float):Void {
        if (busIndex < 0) return;
        while (_busVolumes.length <= busIndex) _busVolumes.push(1.0);
        _busVolumes[busIndex] = volume;
        for (i in 0..._live.length) {
            final handle = _live[i];
            // The master bus applies to every voice
            if (busIndex == 0 || handle.busIndex == busIndex) {
                handle.applyVolume();
            }
        }
    }

    inline function effectiveVolume():Float {
        var result = volume * busVolume(busIndex);
        if (busIndex != 0) result *= busVolume(0);
        return result;
    }

    function applyVolume():Void {
        if (!useMiniLoud) {
            if (audioSource != null)
                audioSource.volume = effectiveVolume();
        }
        else if (miniLoudHandle != null) {
            _audioSources.miniLoudObject(busIndex).miniLoudAudio.SetVolume(miniLoudHandle, effectiveVolume());
        }
    }

    #if !no_backend_docs
    /**
     * Audio volume level (0.0 to 1.0).
     * Changes are immediately applied to the active AudioSource.
     * Default: 0.5
     */
    #end
    public var volume(default, set):Float = 0.5;
    function set_volume(volume:Float):Float {
        if (this.volume != volume) {
            this.volume = volume;
            applyVolume();
        }
        return volume;
    }

    #if !no_backend_docs
    /**
     * Stereo pan position (-1.0 = left, 0.0 = center, 1.0 = right).
     * Changes are immediately applied to the active AudioSource.
     * Default: 0.0 (center)
     */
    #end
    public var pan(default, set):Float = 0;
    function set_pan(pan:Float):Float {
        if (this.pan != pan) {
            this.pan = pan;
            if (!useMiniLoud) {
                if (audioSource != null)
                    audioSource.panStereo = pan;
            }
            else if (miniLoudHandle != null) {
                _audioSources.miniLoudObject(busIndex).miniLoudAudio.SetPan(miniLoudHandle, pan);
            }
        }
        return pan;
    }

    #if !no_backend_docs
    /**
     * Pitch multiplier for playback speed (0.5 = half speed, 2.0 = double speed).
     * Also affects the pitch of the audio. Values below 0 play audio backwards.
     * Default: 1.0 (normal speed)
     */
    #end
    public var pitch(default, set):Float = 1;
    function set_pitch(pitch:Float):Float {
        if (this.pitch != pitch) {
            this.pitch = pitch;
            if (!useMiniLoud) {
                if (audioSource != null)
                    audioSource.pitch = pitch;
            }
            else if (miniLoudHandle != null) {
                _audioSources.miniLoudObject(busIndex).miniLoudAudio.SetPitch(miniLoudHandle, pitch);
            }
        }
        return pitch;
    }

    #if !no_backend_docs
    /** Flag to prevent recursive updates when syncing position */
    #end
    var updateAudioSourceOnSetPosition:Bool = true;

    #if !no_backend_docs
    /**
     * Current playback position in seconds.
     * Can be set to seek to a specific time.
     * Clamped to prevent Unity errors at exact end position.
     */
    #end
    public var position(default, set):Float = 0;
    function set_position(position:Float):Float {
        if (this.position != position) {
            position = Math.min(position, length - 0.00001); // Never set exactly to "length" because Unity doesn't like it
            this.position = position;
            if (updateAudioSourceOnSetPosition) {
                if (!useMiniLoud) {
                    if (audioSource != null)
                        audioSource.time = position;
                }
                else if (miniLoudHandle != null) {
                    _audioSources.miniLoudObject(busIndex).miniLoudAudio.SetPosition(miniLoudHandle, position);
                }
            }
        }
        return position;
    }

    #if !no_backend_docs
    /**
     * Whether to loop playback when reaching the end.
     * Default: false
     */
    #end
    public var loop(default, set):Bool = false;
    function set_loop(loop:Bool):Bool {
        if (this.loop != loop) {
            this.loop = loop;
            if (!useMiniLoud) {
                if (audioSource != null)
                    audioSource.loop = loop;
            }
            else if (miniLoudHandle != null && !stopped) {
                // No way to change it on a voice that is playing: start a
                // new voice from the same position
                final miniLoud = _audioSources.miniLoudObject(busIndex).miniLoudAudio;
                miniLoud.Stop(miniLoudHandle);
                miniLoudHandle = miniLoud.Play(resource.miniLoudAudioResource, effectiveVolume(), pan, pitch, position, loop);
                if (paused) miniLoud.Pause(miniLoudHandle);
            }
        }
        return loop;
    }

    #if !no_backend_docs
    /** `true` once the sound was stopped or reached its end */
    #end
    var stopped:Bool = false;

    #if !no_backend_docs
    /** The audio resource being played */
    #end
    public var resource:AudioResourceImpl = null;

    #if !no_backend_docs
    /** Unity AudioSource component (null until play() is called) */
    #end
    var audioSource:AudioSource = null;

    #if !no_backend_docs
    /** Whether to use MiniLoud instead of Unity AudioSource (for filtered buses) */
    #end
    var useMiniLoud:Bool = false;

    #if !no_backend_docs
    /** Handle for MiniLoud playback (when useMiniLoud is true) */
    #end
    var miniLoudHandle:MiniLoudAudio.MiniLoudAudioHandle = null;

    #if !no_backend_docs
    /** Cached audio length in seconds */
    #end
    var length:Float = 0;

    #if !no_backend_docs
    /** Audio bus index for routing */
    #end
    var busIndex:Int = 0;

    #if !no_backend_docs
    /** Current pause state */
    #end
    var paused:Bool = false;

    #if !no_backend_docs
    /**
     * Create a new audio handle for the given resource.
     * @param resource The audio resource to play
     * @param busIndex The audio bus for routing (0 = default)
     * @param useMiniLoud Whether to use MiniLoud backend (for filtered buses)
     */
    #end
    public function new(resource:AudioResourceImpl, busIndex:Int, useMiniLoud:Bool) {

        this.resource = resource;
        this.busIndex = busIndex;
        this.length = resource.unityResource.length;

        this.useMiniLoud = useMiniLoud;

        if (_audioSources == null) {
            _audioSources = AudioSources.shared;
        }

    }

    #if !no_backend_docs
    /**
     * Called each frame to check if audio sources can be recycled.
     * This is registered with the app update loop by AudioSources.
     * Completed playbacks have their AudioSource components returned to the pool.
     * @param delta Time since last frame (unused)
     */
    #end
    static function _update(delta:Float):Void {

        for (i in 0..._live.length) {
            final handle = _live[i];
            if (handle.stopped) continue;

            if (!handle.useMiniLoud) {
                if (handle.audioSource == null) {
                    // Can happen if destroyed after switching from play mode to edit mode
                    handle.stopped = true;
                    _ended.push(handle);
                }
                else {
                    handle.updateAudioSourceOnSetPosition = false;
                    handle.position = handle.audioSource.time;
                    handle.updateAudioSourceOnSetPosition = true;
                    if (!handle.paused && !handle.audioSource.isPlaying) {
                        // The source stopped by itself: the sound reached its
                        // end (a looping source keeps playing)
                        _ended.push(handle);
                    }
                }
            }
            else if (!handle.paused) {
                // Nothing tells when a voice of the C# mixer is over: its
                // position follows the time of the app
                var position = handle.position + delta * handle.pitch;
                if (position >= handle.length) {
                    if (handle.loop && handle.length > 0) {
                        while (position >= handle.length) position -= handle.length;
                    }
                    else {
                        _ended.push(handle);
                        continue;
                    }
                }
                handle.updateAudioSourceOnSetPosition = false;
                handle.position = position;
                handle.updateAudioSourceOnSetPosition = true;
            }
        }

        while (_ended.length > 0) {
            final handle = _ended.shift();
            final natural = !handle.stopped;
            handle.finish();
            if (natural && _complete != null) {
                _complete(handle);
            }
        }

        // Handles finished in between (stopped) leave the list
        var i = _live.length - 1;
        while (i >= 0) {
            if (_live[i].stopped) _live.splice(i, 1);
            i--;
        }

    }

    #if !no_backend_docs
    /**
     * The sound is over, stopped or at its end: what it used goes back.
     */
    #end
    function finish():Void {

        stopped = true;
        if (audioSource != null) {
            recycleAudioSource();
        }
        miniLoudHandle = null;

    }

    #if !no_backend_docs
    /**
     * Ensure an AudioSource is allocated and synchronized with current parameters.
     * Called before playback operations to lazily allocate from the pool.
     */
    #end
    inline function syncAudioSource():Void {

        if (!useMiniLoud) {
            if (audioSource == null) {
                audioSource = _audioSources.get();

                audioSource.clip = resource.unityResource;
                audioSource.time = position;
                audioSource.panStereo = pan;
                audioSource.pitch = pitch;
                audioSource.volume = effectiveVolume();
                audioSource.loop = loop;

                final bus = _audioSources.bus(busIndex);
                if (bus != null) {
                    audioSource.outputAudioMixerGroup = bus.mixerGroup;
                }
            }
        }

    }

    #if !no_backend_docs
    /**
     * Return the AudioSource to the pool for reuse.
     * Called when playback completes or is stopped.
     */
    #end
    function recycleAudioSource():Void {

        var _source = audioSource;
        audioSource = null;
        _audioSources.recycle(_source);

    }

/// Public API

    #if !no_backend_docs
    /**
     * Start or restart audio playback.
     * Allocates an AudioSource from the pool if needed.
     * For filtered buses, uses MiniLoud instead of Unity AudioSource.
     */
    #end
    public function play():Void {

        paused = false;
        stopped = false;
        if (_live.indexOf(this) == -1) _live.push(this);
        if (!useMiniLoud) {
            syncAudioSource();
            audioSource.Play();
        }
        else {
            miniLoudHandle = _audioSources.miniLoudObject(busIndex).miniLoudAudio.Play(
                resource.miniLoudAudioResource,
                effectiveVolume(),
                pan,
                pitch,
                position,
                loop
            );
        }

    }

    #if !no_backend_docs
    /**
     * Pause audio playback.
     * The AudioSource is kept allocated to preserve position.
     */
    #end
    public function pause():Void {

        if (stopped) return;
        paused = true;
        if (!useMiniLoud) {
            if (audioSource != null) {
                audioSource.Pause();
            }
        }
        else {
            if (miniLoudHandle != null) {
                _audioSources.miniLoudObject(busIndex).miniLoudAudio.Pause(miniLoudHandle);
            }
        }

    }

    #if !no_backend_docs
    /**
     * Resume paused audio playback.
     * Ensures AudioSource is allocated if it was recycled.
     */
    #end
    public function resume():Void {

        if (stopped) return;
        paused = false;
        if (!useMiniLoud) {
            syncAudioSource();
            audioSource.UnPause();
        }
        else {
            if (miniLoudHandle != null) {
                _audioSources.miniLoudObject(busIndex).miniLoudAudio.Resume(miniLoudHandle);
            }
        }

    }

    #if !no_backend_docs
    /**
     * Stop audio playback and reset position to beginning.
     * The AudioSource will be recycled on the next frame.
     */
    #end
    public function stop():Void {

        if (stopped) return;

        paused = false;
        if (!useMiniLoud) {
            if (audioSource != null) {
                audioSource.Stop();
            }
        }
        else {
            if (miniLoudHandle != null) {
                _audioSources.miniLoudObject(busIndex).miniLoudAudio.Stop(miniLoudHandle);
            }
        }

        // Its audio source goes back to the pool; the handle leaves the
        // list of live handles at the next update
        finish();

        updateAudioSourceOnSetPosition = false;
        position = 0;
        updateAudioSourceOnSetPosition = true;

    }

}
