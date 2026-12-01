package backend;

import backend.AudioFilterBuffer;
import ceramic.Path;
import ceramic.Shortcuts.*;
import ceramic.WaitCallbacks;
import clay.Clay;
import clay.Immediate;

using StringTools;

/**
 * Clay backend audio implementation providing comprehensive sound management.
 * 
 * This class handles:
 * - Audio resource loading and caching with reference counting
 * - Sound playback control (play, pause, stop, loop)
 * - Audio properties manipulation (volume, pan, pitch, position)
 * - Streaming audio support for large files
 * - Real-time audio filters and effects processing
 * - Multi-bus audio system for grouping and mixing
 * - Web Audio context management for browser compatibility
 * - Platform-specific optimizations (native vs web)
 * 
 * The audio system uses Clay's underlying audio engine which supports:
 * - On web: Web Audio API with AudioWorklet support
 * - On native: Custom audio mixing with SDL audio backend
 * 
 * Audio resources are cached and reference counted to avoid redundant loading
 * and ensure proper memory management.
 */
class Audio implements spec.Audio {

/// Lifecycle

    /**
     * Creates a new Audio backend instance.
     */
    public function new() {}

/// Public API

    /**
     * Loads an audio resource from a file path or URL.
     * 
     * The method handles:
     * - Local file loading (relative to assets path)
     * - URL loading (http/https)
     * - Cached resource reuse with reference counting
     * - Asynchronous and synchronous loading modes
     * - Streaming mode for large audio files
     * 
     * @param path The path to the audio file (relative to assets or absolute/URL)
     * @param options Optional loading configuration:
     *                - loadMethod: SYNC for synchronous loading, ASYNC (default) for asynchronous
     *                - stream: true to stream large files instead of loading entirely in memory
     *                - immediate: Custom immediate callback queue for synchronization
     * @param _done Callback invoked with the loaded resource or null on failure
     */
    public function load(path:String, ?options:LoadAudioOptions, _done:AudioResource->Void):Void {

        var synchronous = options != null && options.loadMethod == SYNC;
        var immediate = options != null ? options.immediate : null;
        var done = function(resource:AudioResource) {
            final fn = function() {
                _done(resource);
                _done = null;
            };
            if (immediate != null)
                immediate.push(fn);
            else
                ceramic.App.app.onceImmediate(fn);
        };

        var isStream:Bool = (options != null && options.stream == true);

        var isUrl:Bool = path.startsWith('http://') || path.startsWith('https://');
        path = Path.isAbsolute(path) || isUrl ?
            path
        :
            Path.join([ceramic.App.app.settings.assetsPath, path]);

        // Is resource already loaded?
        if (loadedAudioResources.exists(path)) {
            loadedAudioRetainCount.set(path, loadedAudioRetainCount.get(path) + 1);
            var existing = loadedAudioResources.get(path);
            done(existing);
            return;
        }

        // Is resource currently loading?
        if (loadingAudioCallbacks.exists(path)) {
            // Yes, just bind it
            loadingAudioCallbacks.get(path).push(function(resource:AudioResource) {
                if (resource != null) {
                    var retain = loadedAudioRetainCount.exists(path) ? loadedAudioRetainCount.get(path) : 0;
                    loadedAudioRetainCount.set(path, retain + 1);
                }
                done(resource);
            });
            return;
        }

        // Remove ?something in path
        var cleanedPath = path;
        if (!isUrl) {
            var questionMarkIndex = cleanedPath.indexOf('?');
            if (questionMarkIndex != -1) {
                cleanedPath = cleanedPath.substr(0, questionMarkIndex);
            }
        }

        // Create callbacks list with first entry
        loadingAudioCallbacks.set(path, [function(resource:AudioResource) {
            if (resource != null) {
                var retain = loadedAudioRetainCount.exists(path) ? loadedAudioRetainCount.get(path) : 0;
                loadedAudioRetainCount.set(path, retain + 1);
            }
            done(resource);
        }]);

        var fullPath = isUrl ? cleanedPath : Clay.app.assets.fullPath(cleanedPath);

        function doFail() {

            var callbacks = loadingAudioCallbacks.get(path);
            loadingAudioCallbacks.remove(path);
            for (callback in callbacks) {
                try {
                    callback(null);
                }
                catch (e:Dynamic) {
                    ceramic.App.app.onceImmediate(() -> {
                        throw e;
                    });
                }
            }

        }

        // Audio disabled (`settings.audio = false`): an empty placeholder,
        // loaded without reading the file
        if (!Clay.app.audio.enabled) {
            logAudioDisabled('load', 'load of $path');
            final placeholder = new clay.audio.AudioData(Clay.app, {id: fullPath, isStream: isStream});
            final resource = new clay.audio.AudioSource(Clay.app, placeholder);
            loadedAudioResources.set(path, resource);
            final callbacks = loadingAudioCallbacks.get(path);
            loadingAudioCallbacks.remove(path);
            for (callback in callbacks) {
                callback(resource);
            }
            return;
        }

        // Load audio
        Clay.app.audio.loadData(fullPath, isStream, null, !synchronous, function(audioData) {

            if (audioData == null) {
                doFail();
                return;
            }

            // Create audio source
            var resource = new clay.audio.AudioSource(Clay.app, audioData);

            // Success
            loadedAudioResources.set(path, resource);
            var callbacks = loadingAudioCallbacks.get(path);
            loadingAudioCallbacks.remove(path);
            for (callback in callbacks) {
                callback(resource);
            }
        });

        // Needed to ensure a synchronous load will be done before the end of the frame
        if (immediate != null) {
            immediate.push(Immediate.flush);
        }
        else {
            ceramic.App.app.onceImmediate(Immediate.flush);
        }

    }

    var nextSamplesBufferIndex:Int = 0;

    var audioDisabledLogged:Map<String,Bool> = null;

    /**
     * Logs that audio is disabled, once per run for each kind of call:
     * loading a sound, creating one from samples, playing, adding a filter.
     */
    function logAudioDisabled(kind:String, what:String):Void {

        if (audioDisabledLogged == null) audioDisabledLogged = new Map();
        if (audioDisabledLogged.exists(kind)) return;
        audioDisabledLogged.set(kind, true);
        log.warning('Audio is disabled (settings.audio = false): $what ignored, every audio call does nothing');

    }

    /**
     * Creates an audio resource from raw PCM sample data.
     * 
     * This is useful for:
     * - Procedurally generated audio
     * - Audio synthesis
     * - Converting from other audio formats
     * 
     * @param buffer The raw PCM samples as 32-bit floats
     * @param samples Number of sample frames (total samples / channels)
     * @param channels Number of audio channels (1 for mono, 2 for stereo)
     * @param sampleRate Sample rate in Hz (e.g., 44100, 48000)
     * @param interleaved Whether samples are interleaved (LRLRLR) or planar (LLL...RRR...)
     * @return The created audio resource, or null on failure
     */
    public function createFromSamplesBuffer(buffer:Float32Array, samples:Int, channels:Int, sampleRate:Float, interleaved:Bool):AudioResource {

        var id = 'samples:' + (nextSamplesBufferIndex++);

        var audioData = if (!Clay.app.audio.enabled) {
            // Audio disabled: an empty placeholder
            logAudioDisabled('samples', 'sound created from samples');
            new clay.audio.AudioData(Clay.app, {id: id, channels: channels});
        }
        else Clay.app.audio.dataFromPCM(
            id, buffer, samples, channels, sampleRate, interleaved
        );

        if (audioData != null) {
            var resource = new clay.audio.AudioSource(Clay.app, audioData);
            loadedAudioResources.set(id, resource);
            loadedAudioRetainCount.set(id, 1);
            return resource;
        }

        return null;

    }

    /**
     * Gets the decoded samples of an audio resource, as 32 bit float planar samples
     * (one channel after another, not interleaved), the layout audio filter worklets process.
     *
     * The buffer is a copy. `done` is called with a `null` buffer when the samples
     * can't be provided (streamed audio, audio disabled).
     *
     * @param resource The audio resource to read
     * @param done Called with the buffer, the number of samples of one channel,
     *             the number of channels and the sample rate in Hz
     */
    public function getSamplesBuffer(resource:AudioResource, done:(buffer:Float32Array, samples:Int, channels:Int, sampleRate:Float)->Void):Void {

        var source:clay.audio.AudioSource = resource;
        var data = source != null ? source.data : null;

        if (data == null || data.destroyed || data.isStream) {
            done(null, 0, 0, 0);
            return;
        }

        #if web

        // Web Audio keeps decoded audio as one float array per channel
        var webBuffer:js.html.audio.AudioBuffer = untyped data.buffer;
        if (webBuffer == null) {
            done(null, 0, 0, 0);
            return;
        }

        var samples:Int = webBuffer.length;
        var channels:Int = webBuffer.numberOfChannels;
        var result = new Float32Array(samples * channels);
        var target:js.lib.Float32Array = cast result;
        for (channel in 0...channels) {
            target.set(webBuffer.getChannelData(channel), channel * samples);
        }
        done(result, samples, channels, webBuffer.sampleRate);

        #elseif (cpp && !clay_no_audio)

        // SoLoud keeps decoded audio as planar float samples
        var soloudData:clay.soloud.SoloudAudioData = Std.isOfType(data, clay.soloud.SoloudAudioData) ? cast data : null;
        var wav = soloudData != null ? soloudData.wav : null;
        if (wav == null || untyped __cpp__('{0} == NULL', wav) || untyped __cpp__('{0}->mData == NULL', wav)) {
            done(null, 0, 0, 0);
            return;
        }

        var samples:Int = wav.mSampleCount;
        var channels:Int = wav.mChannels;
        var sampleRate:Float = wav.mBaseSamplerate;
        var total = samples * channels;
        var result = new Float32Array(total);
        var pointer = wav.mData;
        for (i in 0...total) {
            result[i] = pointer.at(i);
        }
        done(result, samples, channels, sampleRate);

        #else

        done(null, 0, 0, 0);

        #end

    }

    /**
     * Gets the duration of an audio resource in seconds.
     * 
     * @param resource The audio resource to query
     * @return Duration in seconds, or 0 if unknown
     */
    inline public function getDuration(resource:AudioResource):Float {

        return (resource:clay.audio.AudioSource).getDuration();

    }

    #if web
    /**
     * Resumes the Web Audio context after user interaction.
     * 
     * Modern browsers require user interaction before playing audio.
     * This method resumes a suspended audio context, typically called
     * after the first user click or touch.
     * 
     * @param done Callback with success status
     */
    public function resumeAudioContext(done:Bool->Void):Void {

        var webAudio:clay.web.WebAudio = cast Clay.app.audio;
        if (webAudio != null && !webAudio.enabled) {
            // No audio context to resume
            done(false);
            return;
        }
        if (webAudio != null) {
            try {
                var context:Dynamic = webAudio.context;
                context.resume().then(() -> {
                    done(true);
                }, () -> {
                    done(false);
                });
            }
            catch (e:Dynamic) {
                ceramic.Shortcuts.log.error('Failed to resume audio context: $e');
            }
        }

    }
    #else
    /**
     * No-op on native platforms where audio context is always active.
     * @param done Always called with true
     */
    public function resumeAudioContext(done:Bool->Void):Void {
        done(true);
    }
    #end

    /**
     * Indicates whether this backend supports hot-reloading audio files.
     * @return true (Clay backend supports audio hot-reload)
     */
    inline public function supportsHotReloadPath():Bool {

        return true;

    }

    /**
     * Destroys an audio resource and frees associated memory.
     * 
     * Uses reference counting - the resource is only truly destroyed
     * when all references are released.
     * 
     * @param audio The audio resource to destroy
     */
    inline public function destroy(audio:AudioResource):Void {

        var id:String = null;
        for (key => val in loadedAudioResources) {
            if (val == audio) {
                id = key;
            }
        }
        if (id == null) {
            log.error('Failed to destroy audio resource: $audio because id could not be resolved');
        }
        else {
            if (loadedAudioRetainCount.get(id) > 1) {
                loadedAudioRetainCount.set(id, loadedAudioRetainCount.get(id) - 1);
            }
            else {
                loadedAudioResources.remove(id);
                loadedAudioRetainCount.remove(id);
                (audio:clay.audio.AudioSource).destroy();
            }
        }

    }

    /**
     * Plays an audio resource with specified parameters.
     * 
     * @param audio The audio resource to play
     * @param volume Playback volume (0.0 to 1.0, default 0.5)
     * @param pan Stereo panning (-1.0 left to 1.0 right, 0 center)
     * @param pitch Playback speed/pitch multiplier (1.0 = normal)
     * @param position Start position in seconds
     * @param loop Whether to loop the audio
     * @param bus Audio bus index for routing (0 = master)
     * @return Handle for controlling this audio instance, or null if nothing plays
     */
    public function play(audio:AudioResource, volume:Float = 0.5, pan:Float = 0, pitch:Float = 1, position:Float = 0, loop:Bool = false, bus:Int = 0):AudioHandle {

        if (!Clay.app.audio.active) {
            if (!Clay.app.audio.enabled) logAudioDisabled('play', 'play');
            return null;
        }

        var audioResource:clay.audio.AudioSource = audio;
        var isStream = audioResource.data.isStream;

        // These options are ignored on streamed sounds
        if (isStream) {
            position = 0;
            pitch = 1;
            pan = 0;
        }

        // The sound and its settings reach the audio engine together: no
        // block is mixed with the sound at another pan, pitch or position
        Clay.app.audio.beginBatch();

        var handle:AudioHandle = null;
        if (loop) {
            handle = Clay.app.audio.loop(audioResource, volume, false, bus);
        }
        else {
            handle = Clay.app.audio.play(audioResource, volume, false, bus);
        }

        if (handle == null || (handle:Int) == -1) {
            Clay.app.audio.endBatch();
            return null;
        }

        if (pan != 0) {
            Clay.app.audio.pan(handle, pan);
        }
        if (pitch != 1) Clay.app.audio.pitch(handle, pitch);
        if (position != 0) Clay.app.audio.position(handle, position);

        Clay.app.audio.endBatch();

        return handle;

    }

    /**
     * Pauses audio playback.
     * @param handle The audio instance handle
     */
    public function pause(handle:AudioHandle):Void {

        // Also while audio is suspended: what is set then must hold when it resumes
        if (!Clay.app.audio.enabled) return;
        if (handle == null || (handle:Int) == -1) return;

        Clay.app.audio.pause(handle);

    }

    /**
     * Resumes paused audio playback.
     * @param handle The audio instance handle
     */
    public function resume(handle:AudioHandle):Void {

        // Also while audio is suspended: what is set then must hold when it resumes
        if (!Clay.app.audio.enabled) return;
        if (handle == null || (handle:Int) == -1) return;

        Clay.app.audio.unPause(handle);

    }

    /**
     * Stops audio playback and releases the handle.
     * @param handle The audio instance handle
     */
    public function stop(handle:AudioHandle):Void {

        // Also while audio is suspended: a sound that is stopped must not
        // be heard again when audio resumes
        if (!Clay.app.audio.enabled) return;
        if (handle == null || (handle:Int) == -1) return;

        Clay.app.audio.stop(handle);

    }

    /**
     * Gets the current volume of an audio instance.
     * @param handle The audio instance handle
     * @return Volume level (0.0 to 1.0)
     */
    public function getVolume(handle:AudioHandle):Float {

        if (!Clay.app.audio.active) return 0;
        if (handle == null || (handle:Int) == -1) return 0;

        return Clay.app.audio.volumeOf(handle);

    }

    /**
     * Sets the volume of an audio instance.
     * @param handle The audio instance handle
     * @param volume New volume level (0.0 to 1.0)
     */
    public function setVolume(handle:AudioHandle, volume:Float):Void {

        // Also while audio is suspended: what is set then must hold when it resumes
        if (!Clay.app.audio.enabled) return;
        if (handle == null || (handle:Int) == -1) return;

        Clay.app.audio.volume(handle, volume);

    }

    /**
     * Gets the current stereo pan position.
     * @param handle The audio instance handle
     * @return Pan value (-1.0 left to 1.0 right, 0 center)
     */
    public function getPan(handle:AudioHandle):Float {

        if (!Clay.app.audio.active) return 0;
        if (handle == null || (handle:Int) == -1) return 0;

        return Clay.app.audio.panOf(handle);

    }

    /**
     * Sets the stereo pan position.
     * Note: Pan cannot be changed for streaming sounds.
     * @param handle The audio instance handle
     * @param pan New pan value (-1.0 left to 1.0 right, 0 center)
     */
    public function setPan(handle:AudioHandle, pan:Float):Void {

        // Also while audio is suspended: what is set then must hold when it resumes
        if (!Clay.app.audio.enabled) return;
        if (handle == null || (handle:Int) == -1) return;

        // Forbid changing pan of streaming sounds
        var instance = Clay.app.audio.instanceOf(handle);
        if (instance != null && instance.source.data.isStream) return;

        Clay.app.audio.pan(handle, pan);

    }

    /**
     * Gets the current pitch/speed multiplier.
     * @param handle The audio instance handle
     * @return Pitch multiplier (1.0 = normal speed)
     */
    public function getPitch(handle:AudioHandle):Float {

        if (!Clay.app.audio.active) return 1;
        if (handle == null || (handle:Int) == -1) return 1;

        return Clay.app.audio.pitchOf(handle);

    }

    /**
     * Sets the pitch/speed multiplier.
     * Note: Pitch cannot be changed for streaming sounds.
     * @param handle The audio instance handle
     * @param pitch New pitch multiplier (1.0 = normal, 2.0 = double speed)
     */
    public function setPitch(handle:AudioHandle, pitch:Float):Void {

        // Also while audio is suspended: what is set then must hold when it resumes
        if (!Clay.app.audio.enabled) return;
        if (handle == null || (handle:Int) == -1) return;

        // Forbid changing pitch of streaming sounds
        var instance = Clay.app.audio.instanceOf(handle);
        if (instance != null && instance.source.data.isStream) return;

        Clay.app.audio.pitch(handle, pitch);

    }

    /**
     * Gets the current playback position in seconds.
     * @param handle The audio instance handle
     * @return Position in seconds from the start
     */
    public function getPosition(handle:AudioHandle):Float {

        if (!Clay.app.audio.active) return 0;
        if (handle == null || (handle:Int) == -1) return 0;

        return Clay.app.audio.positionOf(handle);

    }

    /**
     * Sets the playback position (seeks to a time).
     * Note: Position cannot be changed for streaming sounds.
     * @param handle The audio instance handle
     * @param position New position in seconds
     */
    public function setPosition(handle:AudioHandle, position:Float):Void {

        // Also while audio is suspended: what is set then must hold when it resumes
        if (!Clay.app.audio.enabled) return;
        if (handle == null || (handle:Int) == -1) return;

        // Forbid changing position of streaming sounds
        var instance = Clay.app.audio.instanceOf(handle);
        if (instance != null && instance.source.data.isStream) return;

        Clay.app.audio.position(handle, position);

    }

    /**
     * Changes whether a sound that is playing or paused loops.
     * @param handle The audio instance handle
     * @param loop Whether playback restarts when reaching the end
     */
    public function setLoop(handle:AudioHandle, loop:Bool):Void {

        if (!Clay.app.audio.enabled) return;
        if (handle == null || (handle:Int) == -1) return;

        Clay.app.audio.setLoop(handle, loop);

    }

    /**
     * Sets the function called when a sound that does not loop reaches its end.
     * @param complete The function to call, with the handle of the sound
     */
    public function bindComplete(complete:(handle:AudioHandle)->Void):Void {

        this.complete = complete;

    }

    var complete:(handle:AudioHandle)->Void = null;

    /**
     * Sounds started in a batch start together, `playAt()` starts a sound
     * at a time of the audio clock and loop regions are followed to the
     * sample: by the audio engine on native, by Web Audio on the web.
     */
    inline public function supportsPreciseTiming():Bool {

        return true;

    }

    public function getTime():Float {

        if (!Clay.app.audio.active) return 0;

        return Clay.app.audio.time();

    }

    public function beginBatch():Void {

        if (!Clay.app.audio.enabled) return;

        Clay.app.audio.beginBatch();

    }

    public function endBatch():Void {

        if (!Clay.app.audio.enabled) return;

        Clay.app.audio.endBatch();

    }

    public function playAt(audio:AudioResource, volume:Float, pan:Float, pitch:Float, position:Float, loop:Bool, bus:Int, time:Float):AudioHandle {

        if (!Clay.app.audio.active) {
            if (!Clay.app.audio.enabled) logAudioDisabled('play', 'play');
            return null;
        }

        var audioResource:clay.audio.AudioSource = audio;

        // These options are ignored on streamed sounds
        if (audioResource.data.isStream) {
            position = 0;
            pitch = 1;
            pan = 0;
        }

        var handle:AudioHandle = Clay.app.audio.playScheduled(audioResource, volume, pan, pitch, position, loop, bus, time);

        if (handle == null || (handle:Int) == -1) return null;

        return handle;

    }

    public function setLoopRegion(handle:AudioHandle, start:Float, end:Float):Void {

        if (!Clay.app.audio.enabled) return;
        if (handle == null || (handle:Int) == -1) return;

        Clay.app.audio.setLoopRegion(handle, start, end);

    }

    public function setEndPosition(handle:AudioHandle, position:Float):Void {

        if (!Clay.app.audio.enabled) return;
        if (handle == null || (handle:Int) == -1) return;

        Clay.app.audio.setEndPosition(handle, position);

    }

    public function fadeVolume(handle:AudioHandle, volume:Float, duration:Float):Void {

        if (!Clay.app.audio.enabled) return;
        if (handle == null || (handle:Int) == -1) return;

        Clay.app.audio.fadeVolume(handle, volume, duration);

    }

    public function fadeBusVolume(bus:Int, volume:Float, duration:Float):Void {

        if (!Clay.app.audio.enabled) return;

        Clay.app.audio.fadeBusVolume(bus, volume, duration);

    }

    /**
     * Clay tells that a sound reached its end. A looping sound tells it each
     * time it starts over: only the end of a sound that does not loop is
     * passed on.
     */
    @:allow(backend.ClayEvents)
    function handleAudioEnd(handle:clay.audio.AudioHandle):Void {

        if (complete == null) return;
        // A sound that loops can end too, when it has an end position
        if (!Clay.app.audio.isOver(handle)) return;

        complete(handle);

    }

    /**
     * Sets the volume of a bus, applied after its filters.
     * @param bus The audio bus number (0 for the master bus)
     * @param volume The new volume of the bus
     */
    public function setBusVolume(bus:Int, volume:Float):Void {

        if (!Clay.app.audio.enabled) return;

        Clay.app.audio.setBusVolume(bus, volume);

    }

    /**
     * Gets the level of a bus, after its filters and its volume.
     * @param bus The audio bus number (0 for the master bus)
     */
    public function getBusLevel(bus:Int):Float {

        if (!Clay.app.audio.active) return 0;

        #if (cpp && ceramic_standalone_audio_worklets)
        // A bus with filters: read where they end. The master bus is read
        // where it leaves the engine, which is after its filters already.
        if (bus != 0) {
            final filters = filterIdsByBus[bus];
            if (filters != null && filters.length > 0) {
                // Asked to the engine too, so that it knows the bus is watched
                Clay.app.audio.busLevel(bus);
                return AudioWorklets.busPeak(bus) * Clay.app.audio.getBusVolume(bus) * Clay.app.audio.busLevelScale();
            }
        }
        #end

        return Clay.app.audio.busLevel(bus);

    }

    /**
     * Releases a bus that is not used anymore.
     * @param bus The audio bus number
     */
    public function destroyBus(bus:Int):Void {

        if (!Clay.app.audio.enabled) return;
        if (bus <= 0) return;

        #if !(cpp && ceramic_standalone_audio_worklets)
        if (activeBusFilters[bus] == true) {
            // The bus got its filter function, which stays in place for the
            // next bus that gets this number: only its volume is reset
            Clay.app.audio.setBusVolume(bus, 1.0);
            return;
        }
        #end

        #if web
        if (filterIdsByBus[bus] != null) {
            // A filter was asked for this bus and what processes its
            // filters is still being set up: it will be attached to this
            // bus, and it is only asked for once for a bus number. The bus
            // is kept for the next one that gets this number, as above.
            Clay.app.audio.setBusVolume(bus, 1.0);
            return;
        }
        #end

        Clay.app.audio.destroyBus(bus);

    }

    /**
     * Adds an audio filter to a specific bus for real-time processing.
     *
     * Filters are processed in the order they are added. The system supports:
     * - Multiple filters per bus
     * - Real-time parameter updates
     * - AudioWorklet processing on web
     * - Native filter processing on desktop/mobile
     *
     * Must be called from the main thread.
     *
     * @param bus The audio bus to add the filter to (0 = master)
     * @param filter The audio filter instance to add
     * @param onReady Callback when the filter is ready for processing
     */
    public function addFilter(bus:Int, filter:ceramic.AudioFilter, onReady:(bus:Int)->Void):Void {
        if (!Clay.app.audio.enabled) {
            // Audio disabled: the filter never processes anything
            logAudioDisabled('filter', 'audio filter');
            return;
        }

        #if (cpp && ceramic_standalone_audio_worklets)

        _standaloneAddFilter(bus, filter, onReady);

        #else

        // Everything that allocates is built before a lock is taken
        final filterWorkletClass = filter.workletClass();
        final filterInfo:AudioFilterInfo = {
            id: filter.filterId,
            filter: filter,
            workletClass: filterWorkletClass
        };

        #if sys
        // A filter removed before it got ready is not told ready afterwards
        // (`removed` is only used by the main thread)
        final wait = new WaitCallbacks(() -> {
            if (!filterInfo.removed) onReady(bus);
        });
        #else
        // A filter removed before it got ready is not told ready afterwards
        final wait = new WaitCallbacks(() -> {
            if (!filterInfo.removed) onReady(bus);
        });
        #end
        final filterWorkletReady = wait.callback();
        final busFilterReady = wait.callback();

        var createClayBusFilter = false;

        #if sys

        // The audio thread allocates nothing: the worklet is created here,
        // on the main thread, gets the current params of the filter before
        // any other thread knows it, and joins the worklets of its bus.
        // The audio thread only finds it there.
        final worklet = ceramic.AudioFilters.instantiateWorklet(bus, filter.filterId, filterWorkletClass);
        final filterParams = @:privateAccess filter.params;
        final workletParams = @:privateAccess worklet.params;
        for (p in 0...filterParams.length) {
            if (p < workletParams.length) workletParams[p] = filterParams[p];
        }
        filterInfo.worklet = worklet;
        ceramic.AudioFilters.addWorklet(worklet, true);

        _bindFiltersUpdateIfNeeded();

        // What the first filter of a bus needs. The main thread is the only
        // one that adds to these arrays: it can look at them without a lock.
        var newFilters:Array<AudioFilterInfo> = null;
        var newLock:Null<ceramic.SpinLock> = null;
        var newProgress:AudioFiltersProgress = null;
        if (filterIdsByBus[bus] == null) {
            newFilters = [];
            newLock = new ceramic.SpinLock();
            newProgress = new AudioFiltersProgress();
        }

        // Told ready by the update tick of the main thread, once the audio
        // thread has processed a block with this filter (no callback is
        // queued from the audio thread, which would allocate there)
        final pendingReady:AudioFilterPendingReady = {
            bus: bus,
            filterId: filter.filterId,
            added: 0,
            cb: filterWorkletReady
        };

        audioFiltersLock.acquire();

        var filters = filterIdsByBus[bus];
        if (filters == null) {
            filters = newFilters;
            filterIdsByBus[bus] = filters;
            filterLocksByBus[bus] = newLock;
            filtersProgressByBus[bus] = newProgress;
            createClayBusFilter = true;
        }

        // The list of a bus only changes while the lock of that bus is held,
        // as the audio thread walks it with that lock only. The number of
        // additions is counted in the same step: when the audio thread has
        // seen that count, it has seen the filter too.
        // (Pushing can make an array grow, which allocates while the lock is
        // held. A thread that waits for a `SpinLock` does it inside a GC
        // free zone, so a collection started here does not wait for it.)
        final byBusLock = filterLocksByBus[bus];
        final progress = filtersProgressByBus[bus];
        byBusLock.acquire();
        audioFiltersLock.release();
        _widen();
        filters.push(filterInfo);
        progress.added++;
        pendingReady.added = progress.added;
        byBusLock.release();

        pendingFiltersReady.push(pendingReady);

        #else

        var filters = filterIdsByBus[bus];
        if (filters == null) {
            filters = [];
            filterIdsByBus[bus] = filters;
            createClayBusFilter = true;
        }
        filters.push(filterInfo);

        #end

        #if web
        var addBusFilterWorklet:()->Void = function() {
            // Removed before its bus was ready: the worklet must not be
            // created after the message that removes it was sent
            if (filterInfo.removed) return;
            Clay.app.audio.addBusFilterWorklet(
                bus,
                filter.filterId,
                filterWorkletClass,
                () -> {
                    filterWorkletReady();
                }
            );
        };
        #end

        if (createClayBusFilter) {
            #if (cpp && !documentation)
            Clay.app.audio.createBusFilter(
                bus,
                cpp.Callable.fromStaticFunction(_clayFilterCreate),
                cpp.Callable.fromStaticFunction(_clayFilterDestroy),
                cpp.Callable.fromStaticFunction(AudioFilterProcessShim._clayFilterProcess)
            );
            #elseif web
            Clay.app.audio.createBusFilter(
                #if ceramic_web_minify
                "audio-worklets.min.js",
                #else
                "audio-worklets.js",
                #end
                bus,
                (bus, instanceId) -> {
                    _clayFilterCreate(bus, instanceId);
                    if (addBusFilterWorklet != null) {
                        final cb = addBusFilterWorklet;
                        addBusFilterWorklet = null;
                        cb();
                    }
                },
                _clayFilterDestroy
            );
            #end
        }
        #if web
        else {
            // The clay bus filter already exists (or its creation is in
            // flight), so the callback above won't run for this filter: its
            // worklet still needs to be created. Do it right away if the bus
            // filter is ready, or defer to when it becomes ready otherwise.
            // Without this, a filter added to an existing bus (e.g. re-added
            // after being removed) never gets its worklet instance on web,
            // and stops processing audio or reacting to param changes.
            final hasBusFilterNow = activeBusFilters.length > bus ? (activeBusFilters[bus] ?? false) : false;
            if (hasBusFilterNow) {
                final cb = addBusFilterWorklet;
                addBusFilterWorklet = null;
                cb();
            }
            else {
                if (busFilterReadyCallbacks[bus] == null) {
                    busFilterReadyCallbacks[bus] = [];
                }
                busFilterReadyCallbacks[bus].push(() -> {
                    if (addBusFilterWorklet != null) {
                        final cb = addBusFilterWorklet;
                        addBusFilterWorklet = null;
                        cb();
                    }
                });
            }
        }
        #end

        #if sys
        audioFiltersLock.acquire();
        #end

        // Trigger ready if the bus filter is already created
        final hasBusFilter = activeBusFilters.length > bus ? (activeBusFilters[bus] ?? false) : false;
        if (hasBusFilter) {
            #if sys
            audioFiltersLock.release();
            #end

            busFilterReady();
        }
        else {
            if (busFilterReadyCallbacks[bus] == null) {
                busFilterReadyCallbacks[bus] = [];
            }
            busFilterReadyCallbacks[bus].push(busFilterReady);

            #if sys
            audioFiltersLock.release();
            #end
        }

        #end

    }

    /**
     * Removes an audio filter from a bus.
     *
     * Must be called from the main thread.
     *
     * @param bus The audio bus containing the filter
     * @param filterId The unique ID of the filter to remove
     */
    public function removeFilter(bus:Int, filterId:Int):Void {
        if (!Clay.app.audio.enabled) return;

        #if (cpp && ceramic_standalone_audio_worklets)

        _standaloneRemoveFilter(bus, filterId);

        #elseif sys

        var resolvedInfo:AudioFilterInfo = null;
        var worklet:ceramic.AudioFilterWorklet = null;

        audioFiltersLock.acquire();

        var filters = filterIdsByBus[bus];
        if (filters != null) {
            // The list of a bus only changes while the lock of that bus is
            // held: the audio thread walks it with that lock
            final byBusLock = filterLocksByBus[bus];
            byBusLock.acquire();
            audioFiltersLock.release();
            _widen();

            for (i in 0...filters.length) {
                final filterInfo = filters[i];
                if (filterInfo.id == filterId) {
                    resolvedInfo = filterInfo;
                    break;
                }
            }
            if (resolvedInfo != null) {
                // (unlike `splice`, `remove` does not allocate)
                filters.remove(resolvedInfo);
                worklet = resolvedInfo.worklet;
            }

            byBusLock.release();
        }
        else {
            audioFiltersLock.release();
        }

        if (resolvedInfo != null) {
            resolvedInfo.removed = true;

            // A filter removed before it got ready is not told ready afterwards
            var i = pendingFiltersReady.length - 1;
            while (i >= 0) {
                final pending = pendingFiltersReady[i];
                if (pending.bus == bus && pending.filterId == filterId) {
                    pendingFiltersReady.splice(i, 1);
                }
                i--;
            }

            // The worklet leaves its bus at once, from this thread: when
            // this returns the audio thread does not process it anymore
            if (worklet != null) {
                ceramic.AudioFilters.destroyWorklet(
                    bus,
                    resolvedInfo.id,
                    true
                );
            }
        }

        #else

        var filters = filterIdsByBus[bus];
        if (filters != null) {
            var index = -1;
            for (i in 0...filters.length) {
                final filterInfo = filters[i];
                if (filterInfo.id == filterId) {
                    index = i;
                    break;
                }
            }
            if (index != -1) {
                filters[index].removed = true;
                filters.splice(index, 1);
            }
        }

        #if web
        Clay.app.audio.destroyBusFilterWorklet(
            bus,
            filterId
        );
        #end

        #end

    }

    /**
     * Notifies the audio system that filter parameters have changed.
     *
     * This triggers an update of the filter's processing parameters.
     * On web, parameters are sent to the AudioWorklet.
     * On native, parameters are marked dirty for the next process cycle.
     *
     * Must be called from the main thread.
     *
     * @param bus The audio bus containing the filter
     * @param filterId The unique ID of the filter that changed
     */
    public function filterParamsChanged(bus:Int, filterId:Int):Void {
        if (!Clay.app.audio.enabled) return;

        #if (cpp && ceramic_standalone_audio_worklets)

        // The params are handed to the audio thread by the update tick
        final filters = filterIdsByBus[bus];
        if (filters != null) {
            for (i in 0...filters.length) {
                final filterInfo = filters[i];
                if (filterInfo.id == filterId) {
                    filterInfo.paramsDirty = true;
                    break;
                }
            }
        }

        #else

        #if sys
        audioFiltersLock.acquire();
        #end

        var filters = filterIdsByBus[bus];
        if (filters != null) {
            #if sys
            final byBusLock = filterLocksByBus[bus];
            byBusLock.acquire();
            audioFiltersLock.release();
            #end

            var paramIndex:Int = 0;
            for (i in 0...filters.length) {
                final filterInfo = filters[i];
                final filter = filterInfo.filter;
                if (filterInfo.id == filterId) {
                    #if web
                    for (p in 0...filter.numParams()) {
                        Clay.app.audio.setWorkletParameterByIndexWhenReady(bus, paramIndex, @:privateAccess filter.params[p]);
                        paramIndex++;
                    }
                    #else
                    filterInfo.paramsDirty = true;
                    #end
                    break;
                }
                else {
                    paramIndex += filter.numParams();
                }
            }

            #if sys
            byBusLock.release();
            #end
        }
        #if sys
        else {
            audioFiltersLock.release();
        }
        #end

        #end

    }

    #if !(cpp && ceramic_standalone_audio_worklets)

    /**
     * Internal callback when Clay creates a bus filter instance.
     * Notifies waiting callbacks that the bus filter is ready.
     * @param bus The bus index
     * @param instanceId The filter instance ID
     */
    static function _clayFilterCreate(bus:Int, instanceId:Int):Void {
        var toNotify:Array<()->Void> = null;
        #if sys
        audioFiltersLock.acquire();
        #end
        final hasBusFilter = activeBusFilters.length > bus ? (activeBusFilters[bus] ?? false) : false;
        activeBusFilters[bus] = true;
        if (!hasBusFilter) {
            if (busFilterReadyCallbacks.length > bus) {
                final callbacks = busFilterReadyCallbacks[bus];
                if (callbacks != null && callbacks.length > 0) {
                    // The whole list is taken and a new one will be created
                    // when needed: nothing is copied while the lock is held
                    toNotify = callbacks;
                    busFilterReadyCallbacks[bus] = null;
                }
            }
        }
        #if sys
        audioFiltersLock.release();
        #end
        if (toNotify != null) {
            _notifyCallbacksInMainThread(toNotify);
        }
    }

    /**
     * Executes callbacks on the main thread for thread safety.
     * @param toNotify Array of callbacks to execute
     */
    static function _notifyCallbacksInMainThread(toNotify:Array<()->Void>):Void {
        ceramic.Runner.runInMain(() -> {
            for (i in 0...toNotify.length) {
                final cb = toNotify[i];
                cb();
            }
        });
    }

    /**
     * Internal callback when Clay destroys a bus filter instance.
     * @param bus The bus index
     * @param instanceId The filter instance ID
     */
    static function _clayFilterDestroy(bus:Int, instanceId:Int):Void {
        #if sys
        audioFiltersLock.acquire();
        #end
        activeBusFilters[bus] = false;
        #if sys
        audioFiltersLock.release();
        #end
    }

    #end

    #if (cpp && !ceramic_standalone_audio_worklets)

    /**
     * Test only (`ceramic_audio_filters_widen`): keeps the calling thread
     * busy for a moment, without any blocking call nor allocation, inside
     * the sections where the main thread and the audio thread hand data
     * over. The stress test (`tests/audio-filters`) uses it to make both
     * threads meet in these sections much more often.
     */
    inline static function _widen():Void {
        #if ceramic_audio_filters_widen
        final end = haxe.Timer.stamp() + 0.0001;
        while (haxe.Timer.stamp() < end) {}
        #end
    }

    /**
     * Binds the update tick of the main thread that tells filters ready.
     * Called from the main thread when a filter is added.
     */
    static function _bindFiltersUpdateIfNeeded():Void {

        if (filtersUpdateBound) return;
        filtersUpdateBound = true;

        ceramic.App.app.onUpdate(null, _filtersUpdate);

    }

    /**
     * Update tick of the main thread: tells ready the filters that the
     * audio thread has processed a block with. The audio thread only
     * writes a number, read here.
     */
    static function _filtersUpdate(delta:Float):Void {

        if (pendingFiltersReady.length == 0) return;

        var toNotify:Array<()->Void> = null;
        var i = 0;
        while (i < pendingFiltersReady.length) {
            final pending = pendingFiltersReady[i];
            // (the main thread is the only one that changes these arrays)
            final byBusLock = filterLocksByBus[pending.bus];
            final progress = filtersProgressByBus[pending.bus];
            byBusLock.acquire();
            final processed = progress.processed;
            byBusLock.release();
            if (processed >= pending.added) {
                pendingFiltersReady.splice(i, 1);
                if (toNotify == null) toNotify = [];
                toNotify.push(pending.cb);
            }
            else {
                i++;
            }
        }

        if (toNotify != null) {
            for (n in 0...toNotify.length) {
                final cb = toNotify[n];
                cb();
            }
        }

    }

    /**
     * Internal audio processing callback for native platforms.
     *
     * Called by Clay's audio thread to process audio through filters.
     * This method:
     * - Updates filter parameters from main thread
     * - Processes audio through all filters on the bus
     * - Records which filters it has processed a block with
     *
     * It allocates nothing: this thread is attached to the garbage
     * collector for the time of the call, but everything it uses was
     * created by the main thread (worklets, lists, locks), and what it
     * tells the main thread is a number. It never waits for a batch of
     * params being written either.
     *
     * Locks: `audioFiltersLock` protects the arrays indexed by bus (which
     * list, which lock and which progress belong to a bus). The lock of a
     * bus protects the content of its list of filters, the `paramsDirty`
     * of each of them, and its progress. The lock of a bus is always taken
     * while `audioFiltersLock` is held, never the other way around.
     *
     * @param bus The audio bus being processed
     * @param instanceId The filter instance ID
     * @param aBuffer Raw pointer to audio buffer
     * @param aSamples Number of sample frames to process
     * @param aChannels Number of audio channels
     * @param aSamplerate Sample rate in Hz
     * @param time Current audio time in seconds
     */
    static function _clayFilterProcess(bus:Int, instanceId:Int, buffer:AudioFilterBuffer, aSamples:Int, aChannels:Int, aSamplerate:Float, time:Float):Void {

        #if !documentation

        audioFiltersLock.acquire();

        var byBusLock:Null<ceramic.SpinLock> = null;
        var progress:AudioFiltersProgress = null;
        var added:Int = 0;

        final filters = filterIdsByBus[bus];
        if (filters != null) {
            byBusLock = filterLocksByBus[bus];
            progress = filtersProgressByBus[bus];
            byBusLock.acquire();
            audioFiltersLock.release();

            _widen();

            for (i in 0...filters.length) {
                final filterInfo = filters[i];

                // Update worklet params from filter if needed
                if (filterInfo.paramsDirty) {
                    final filter = filterInfo.filter;
                    // A change or a batch of changes is being written: the
                    // params stay dirty and are copied by a later block,
                    // this thread does not wait for the main thread
                    if (filter.tryLockParamsForCopy()) {
                        ceramic.AudioFilters.beginUpdateFilterWorkletParams(
                            bus,
                            filterInfo.id
                        );

                        final filterParams = @:privateAccess filter.params;
                        final workletParams = @:privateAccess filterInfo.worklet.params;
                        for (p in 0...filterParams.length) {
                            workletParams[p] = filterParams[p];
                        }
                        // A change written after this copy marks the params
                        // dirty again, with the lock of the bus, so after
                        // this line
                        filterInfo.paramsDirty = false;

                        ceramic.AudioFilters.endUpdateFilterWorkletParams(
                            bus,
                            filterInfo.id
                        );

                        filter.unlockParamsAfterCopy();
                    }
                }
            }

            // Every filter added so far has its worklet on the bus already
            // (the main thread puts it there before the filter joins the
            // list): the block processed below runs them all
            added = progress.added;

            byBusLock.release();
        }
        else {
            audioFiltersLock.release();
        }

        // Do the actual processing

        ceramic.AudioFilters.processBusAudioWorklets(
            bus, buffer, aSamples, aChannels, aSamplerate, time
        );

        // The filters seen above have processed a block
        if (progress != null) {
            byBusLock.acquire();
            if (added > progress.processed) progress.processed = added;
            byBusLock.release();
        }

        #end

    }

    #end

    #if (cpp && ceramic_standalone_audio_worklets)

    /*
     * Standalone audio worklets mode.
     *
     * The audio thread only runs the standalone `audio_worklets` library
     * (plain C++): it never enters the hxcpp runtime and never reads any of
     * the state below. That state is used by the main thread only, so it
     * needs no lock. The hand over to the audio thread happens inside the
     * library (see `audio_worklets.cpp`).
     */

    /** Whether the standalone audio worklets library has been initialized */
    static var standaloneWorkletsInited:Bool = false;

    /** Whether the audio engine currently has our filter function on a bus */
    static final standaloneBusFilterCreated:Array<Bool> = [];

    /** Filters whose worklet did not process a block yet, with the callback to call when it did */
    static final pendingStandaloneWorkletReady:Array<{bus:Int, filterId:Int, cb:()->Void}> = [];

    /** Staging buffer used to pass filter params to the standalone library (never empty) */
    static final standaloneParamsScratch:Array<cpp.Float64> = [0.0];

    /**
     * Initializes the standalone audio worklets library and binds the
     * main-thread update tick that polls its state. Called from the main
     * thread the first time a filter is added.
     */
    static function _initStandaloneWorkletsIfNeeded():Void {

        if (standaloneWorkletsInited) return;
        standaloneWorkletsInited = true;

        AudioWorklets.init();

        ceramic.App.app.onUpdate(null, _standaloneWorkletsUpdate);

    }

    /**
     * Copies the params of a filter into the staging buffer.
     * @return The number of params
     */
    static function _standaloneStageParams(filter:ceramic.AudioFilter):Int {

        final filterParams = @:privateAccess filter.params;
        final numParams = filterParams.length;
        while (standaloneParamsScratch.length < numParams) {
            standaloneParamsScratch.push(0);
        }
        for (p in 0...numParams) {
            standaloneParamsScratch[p] = filterParams[p];
        }
        return numParams;

    }

    static function _standaloneAddFilter(bus:Int, filter:ceramic.AudioFilter, onReady:(bus:Int)->Void):Void {

        _initStandaloneWorkletsIfNeeded();

        var filters = filterIdsByBus[bus];
        if (filters == null) {
            filters = [];
            filterIdsByBus[bus] = filters;
        }

        // The worklet is created right away and starts with the current
        // params of the filter: its first block already sees them
        final filterWorkletClass = filter.workletClass();
        final workletClassName = Type.getClassName(filterWorkletClass);
        final numParams = _standaloneStageParams(filter);
        if (AudioWorklets.addBusFilter(
            bus, filter.filterId, workletClassName,
            cpp.NativeArray.address(standaloneParamsScratch, 0).constRaw, numParams
        ) == 0) {
            throw 'Audio filter worklet class not found in the standalone audio worklets library: ' + workletClassName;
        }

        filters.push({
            id: filter.filterId,
            filter: filter,
            workletClass: filterWorkletClass
        });

        // No callback can come from the audio thread: the update tick looks
        // at whether the worklet processed a block, which also tells the
        // audio engine has our filter function on the bus
        pendingStandaloneWorkletReady.push({
            bus: bus,
            filterId: filter.filterId,
            cb: () -> onReady(bus)
        });

        // First filter of the bus: the audio engine gets our filter function.
        // The callbacks handed to it are raw C function pointers into the
        // standalone library, and `attachHaxeThread` is disabled: the audio
        // thread is never attached to the hxcpp runtime.
        final created = standaloneBusFilterCreated.length > bus ? (standaloneBusFilterCreated[bus] ?? false) : false;
        if (!created) {
            standaloneBusFilterCreated[bus] = true;
            Clay.app.audio.createBusFilter(
                bus,
                AudioWorkletsCallbacks.createFunc(),
                AudioWorkletsCallbacks.destroyFunc(),
                AudioWorkletsCallbacks.filterFunc(),
                false /* attachHaxeThread */
            );
        }

    }

    static function _standaloneRemoveFilter(bus:Int, filterId:Int):Void {

        final filters = filterIdsByBus[bus];
        if (filters == null) return;

        var index = -1;
        for (i in 0...filters.length) {
            if (filters[i].id == filterId) {
                index = i;
                break;
            }
        }
        if (index == -1) return;
        filters.splice(index, 1);

        // A filter removed before it got ready is not told ready afterwards
        var i = pendingStandaloneWorkletReady.length - 1;
        while (i >= 0) {
            final pending = pendingStandaloneWorkletReady[i];
            if (pending.bus == bus && pending.filterId == filterId) {
                pendingStandaloneWorkletReady.splice(i, 1);
            }
            i--;
        }

        // The audio thread stops using the worklet at its next block at the
        // latest; the library frees it once the audio thread is past it
        AudioWorklets.destroyBusFilter(bus, filterId);

        // Last filter of the bus: our filter function is taken off the bus,
        // and put back when a filter is added again. The audio engine does
        // it while holding its audio mutex: when this returns, the audio
        // thread is not inside the filter function of this bus and will not
        // call it anymore, so what it was using can be freed at once.
        if (filters.length == 0 && standaloneBusFilterCreated[bus] == true) {
            standaloneBusFilterCreated[bus] = false;
            Clay.app.audio.destroyBusFilter(bus);
            AudioWorklets.collect();
        }

    }

    /**
     * Main-thread update tick for the standalone audio worklets mode.
     *
     * The standalone audio thread never runs any haxe/hxcpp code, so no
     * callback can come from it: whether a worklet started processing is
     * polled from here, dirty filter params are handed to the standalone
     * library, and what the audio thread does not use anymore is freed.
     */
    static function _standaloneWorkletsUpdate(delta:Float):Void {

        // Free the worklets removed while the audio thread was using them
        AudioWorklets.collect();

        // Callbacks of the worklets that are now processing audio
        var toNotify:Array<()->Void> = null;
        var i = 0;
        while (i < pendingStandaloneWorkletReady.length) {
            final pending = pendingStandaloneWorkletReady[i];
            if (AudioWorklets.filterReady(pending.bus, pending.filterId) != 0) {
                pendingStandaloneWorkletReady.splice(i, 1);
                if (toNotify == null) toNotify = [];
                toNotify.push(pending.cb);
            }
            else {
                i++;
            }
        }

        // Hand dirty filter params to the standalone library
        for (bus in 0...filterIdsByBus.length) {
            final filters = filterIdsByBus[bus];
            if (filters == null) continue;
            for (f in 0...filters.length) {
                final filterInfo = filters[f];
                if (filterInfo.paramsDirty) {
                    // A batch of changes is being written (`acquireParams()`):
                    // it is handed over as a whole once released
                    if (@:privateAccess filterInfo.filter.paramsAcquired) continue;
                    filterInfo.paramsDirty = false;
                    final numParams = _standaloneStageParams(filterInfo.filter);
                    if (numParams > 0) {
                        AudioWorklets.setParams(
                            bus, filterInfo.id,
                            cpp.NativeArray.address(standaloneParamsScratch, 0).constRaw,
                            numParams
                        );
                    }
                }
            }
        }

        if (toNotify != null) {
            for (n in 0...toNotify.length) {
                final cb = toNotify[n];
                cb();
            }
        }

    }

    #end

/// Internal

    #if (sys && !(cpp && ceramic_standalone_audio_worklets))
    /** Lock of the arrays indexed by bus below (see `_clayFilterProcess`) */
    static final audioFiltersLock = new ceramic.SpinLock();
    /** Per-bus locks: the list of filters of a bus, their worklets and its callbacks */
    static final filterLocksByBus:Array<ceramic.SpinLock> = [];
    /** Per-bus counts of filters added and of filters that processed a block (see `AudioFiltersProgress`) */
    static final filtersProgressByBus:Array<AudioFiltersProgress> = [];
    /** Main thread only: filters that did not process a block yet, with the callback to call when they did */
    static final pendingFiltersReady:Array<AudioFilterPendingReady> = [];
    /** Main thread only: whether the update tick that tells filters ready is bound */
    static var filtersUpdateBound:Bool = false;
    #end

    /** Active filters indexed by bus number */
    static final filterIdsByBus:Array<Array<AudioFilterInfo>> = [];

    #if !(cpp && ceramic_standalone_audio_worklets)
    /** Tracks which buses have active filters */
    static final activeBusFilters:Array<Bool> = [];

    /** Callbacks waiting for bus filter creation */
    static final busFilterReadyCallbacks:Array<Array<()->Void>> = [];
    #end

    /** Callbacks for audio resources currently loading */
    var loadingAudioCallbacks:Map<String,Array<AudioResource->Void>> = new Map();

    /** Cached audio resources indexed by path */
    var loadedAudioResources:Map<String,AudioResource> = new Map();

    /** Reference count for each loaded audio resource */
    var loadedAudioRetainCount:Map<String,Int> = new Map();

}

#if (sys && !(cpp && ceramic_standalone_audio_worklets))

/**
 * How far the audio thread is with the filters of a bus. Both fields are
 * only read and written while holding the lock of the bus.
 */
private class AudioFiltersProgress {

    /** Number of filters added to the bus since the start (written by the main thread) */
    public var added:Int = 0;

    /** The value of `added` the audio thread had seen before the last block it processed (written by the audio thread) */
    public var processed:Int = 0;

    public function new() {}

}

/**
 * A filter waiting to be told ready (main thread only).
 */
@:structInit
private class AudioFilterPendingReady {

    public var bus:Int;

    public var filterId:Int;

    /** The number of filters added to the bus when this one joined it */
    public var added:Int;

    public var cb:()->Void;

}

#end

#if (cpp && !documentation && !ceramic_standalone_audio_worklets)

/**
 * Module-private shim holding the raw native audio callback: its signature
 * is fixed by the C ABI (raw `float*` buffer) and such types cannot get
 * valid scriptable glue when the host is compiled with `-D scriptable`.
 * Private classes are excluded from that glue, and the raw pointer is
 * wrapped here before reaching `Audio`.
 */
@:access(backend.Audio)
private class AudioFilterProcessShim {

    public static function _clayFilterProcess(bus:Int, instanceId:Int, aBuffer:cpp.RawPointer<cpp.Float32>, aSamples:cpp.UInt32, aChannels:cpp.UInt32, aSamplerate:cpp.Float32, time:cpp.Float64):Void {

        Audio._clayFilterProcess(
            bus, instanceId,
            new AudioFilterBuffer(cpp.Pointer.fromRaw(aBuffer)),
            aSamples, aChannels, aSamplerate, time
        );

    }

}

#end
