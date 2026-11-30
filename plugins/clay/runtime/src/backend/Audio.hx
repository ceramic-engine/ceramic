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
     * Creates a muted audio handle (not implemented in Clay backend).
     * @param audio The audio resource
     * @return -1 (invalid handle)
     */
    inline public function mute(audio:AudioResource):AudioHandle {

        return -1;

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
     * @return Handle for controlling this audio instance, or -1 if failed
     */
    public function play(audio:AudioResource, volume:Float = 0.5, pan:Float = 0, pitch:Float = 1, position:Float = 0, loop:Bool = false, bus:Int = 0):AudioHandle {

        if (!Clay.app.audio.active) {
            if (!Clay.app.audio.enabled) logAudioDisabled('play', 'play');
            return -1;
        }

        var audioResource:clay.audio.AudioSource = audio;
        var isStream = audioResource.data.isStream;

        // These options are ignored on streamed sounds
        if (isStream) {
            position = 0;
            pitch = 1;
            pan = 0;
        }

        var handle:AudioHandle = null;
        if (loop) {
            handle = Clay.app.audio.loop(audioResource, volume, false, bus);
        }
        else {
            handle = Clay.app.audio.play(audioResource, volume, false, bus);
        }

        if (pan != 0) {
            Clay.app.audio.pan(handle, pan);
        }
        if (pitch != 1) Clay.app.audio.pitch(handle, pitch);
        if (position != 0) Clay.app.audio.position(handle, position);

        return handle;

    }

    /**
     * Pauses audio playback.
     * @param handle The audio instance handle
     */
    public function pause(handle:AudioHandle):Void {

        if (!Clay.app.audio.active) return;
        if (handle == null || (handle:Int) == -1) return;

        Clay.app.audio.pause(handle);

    }

    /**
     * Resumes paused audio playback.
     * @param handle The audio instance handle
     */
    public function resume(handle:AudioHandle):Void {

        if (!Clay.app.audio.active) return;
        if (handle == null || (handle:Int) == -1) return;

        Clay.app.audio.unPause(handle);

    }

    /**
     * Stops audio playback and releases the handle.
     * @param handle The audio instance handle
     */
    public function stop(handle:AudioHandle):Void {

        if (!Clay.app.audio.active) return;
        if (handle == null || (handle:Int) == -1) return;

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

        if (!Clay.app.audio.active) return;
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

        if (!Clay.app.audio.active) return;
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

        if (!Clay.app.audio.active) return;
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

        if (!Clay.app.audio.active) return;
        if (handle == null || (handle:Int) == -1) return;

        // Forbid changing position of streaming sounds
        var instance = Clay.app.audio.instanceOf(handle);
        if (instance != null && instance.source.data.isStream) return;

        Clay.app.audio.position(handle, position);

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
        final wait = new WaitCallbacks(() -> onReady(bus));
        #end
        final filterWorkletReady = wait.callback();
        final busFilterReady = wait.callback();

        var createClayBusFilter = false;

        #if sys

        // What the first filter of a bus needs. The main thread is the only
        // one that adds to these arrays: it can look at them without a lock.
        var newFilters:Array<AudioFilterInfo> = null;
        var newLock:Null<ceramic.SpinLock> = null;
        var newCallbacks:Array<()->Void> = null;
        if (filterIdsByBus[bus] == null) {
            newFilters = [];
            newLock = new ceramic.SpinLock();
            newCallbacks = [];
        }

        audioFiltersLock.acquire();

        var filters = filterIdsByBus[bus];
        if (filters == null) {
            filters = newFilters;
            filterIdsByBus[bus] = filters;
            filterLocksByBus[bus] = newLock;
            postWorkletSyncCallbacksByBus[bus] = newCallbacks;
            createClayBusFilter = true;
        }

        // The list of a bus only changes while the lock of that bus is held,
        // as the audio thread walks it with that lock only. The callback is
        // queued in the same step: when the audio thread sees it, it has
        // seen the filter too.
        // (Pushing can make an array grow, which allocates while the lock is
        // held. A thread that waits for a `SpinLock` does it inside a GC
        // free zone, so a collection started here does not wait for it.)
        final byBusLock = filterLocksByBus[bus];
        final callbacks = postWorkletSyncCallbacksByBus[bus];
        byBusLock.acquire();
        audioFiltersLock.release();
        _widen();
        filters.push(filterInfo);
        callbacks.push(filterWorkletReady);
        byBusLock.release();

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
            // held, and the worklet of a filter is only read while it is
            // held: the audio thread may be creating that worklet, and
            // stores it with this lock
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
            // No worklet yet: if the audio thread is creating it right now,
            // it will find the filter gone from the list when it comes to
            // store it, and destroy it itself
            if (worklet != null) {
                ceramic.AudioFilters.destroyWorklet(
                    bus,
                    resolvedInfo.id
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
     * Internal audio processing callback for native platforms.
     *
     * Called by Clay's audio thread to process audio through filters.
     * This method:
     * - Creates worklets for new filters
     * - Updates filter parameters from main thread
     * - Processes audio through all filters on the bus
     *
     * Locks: `audioFiltersLock` protects the arrays indexed by bus (which
     * list, which lock and which callbacks belong to a bus). The lock of a
     * bus protects the content of its list of filters, the `worklet` and
     * `paramsDirty` of each of them, and its list of callbacks. The lock of
     * a bus is always taken while `audioFiltersLock` is held, never the
     * other way around.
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

        #if sys
        audioFiltersLock.acquire();
        #end

        var postSyncCbs:Array<()->Void> = null;

        var filters = filterIdsByBus[bus];
        if (filters != null) {
            #if sys
            final byBusLock = filterLocksByBus[bus];
            final callbacks = postWorkletSyncCallbacksByBus[bus];
            byBusLock.acquire();
            audioFiltersLock.release();
            #end

            _widen();

            var i = 0;
            while (i < filters.length) {
                final filterInfo = filters[i];

                // Create filter worklet if needed
                if (filterInfo.worklet == null) {
                    // Creating a worklet allocates and runs its constructor:
                    // done without the lock, which is taken again to store it
                    final filterId = filterInfo.id;
                    final workletClass = filterInfo.workletClass;
                    #if sys
                    byBusLock.release();
                    #end
                    _widen();
                    final worklet = ceramic.AudioFilters.createWorklet(
                        bus,
                        filterId,
                        workletClass
                    );
                    #if sys
                    byBusLock.acquire();
                    #end
                    if (filters.indexOf(filterInfo) != -1) {
                        filterInfo.worklet = worklet;
                    }
                    else {
                        // The filter was removed while the worklet was being
                        // created. The main thread found no worklet to
                        // destroy: it is done here.
                        #if sys
                        byBusLock.release();
                        #end
                        ceramic.AudioFilters.destroyWorklet(
                            bus,
                            filterId
                        );
                        #if sys
                        byBusLock.acquire();
                        #end
                    }
                    // The list may have changed while the lock was released:
                    // it is walked again from its start (what is done is not
                    // done twice: worklets exist, params are not dirty anymore)
                    i = 0;
                    continue;
                }

                // Update worklet params from filter if needed
                if (filterInfo.paramsDirty) {
                    ceramic.AudioFilters.beginUpdateFilterWorkletParams(
                        bus,
                        filterInfo.id
                    );

                    filterInfo.filter.acquireParams();
                    final filterParams = @:privateAccess filterInfo.filter.params;
                    final workletParams = @:privateAccess filterInfo.worklet.params;
                    for (p in 0...filterParams.length) {
                        workletParams[p] = filterParams[p];
                    }
                    // Params changed while copying are copied again next time:
                    // notifying from here would try to acquire the locks this
                    // thread is already holding
                    filterInfo.paramsDirty = filterInfo.filter.releaseParams(false);

                    ceramic.AudioFilters.endUpdateFilterWorkletParams(
                        bus,
                        filterInfo.id
                    );
                }

                i++;
            }

            // The callbacks queued with the filters seen above: every one of
            // these filters has its worklet now (or was removed)
            #if sys
            final count = callbacks.length;
            if (count > 0) {
                // The array that receives them is allocated without the lock.
                // Meanwhile the main thread can only add callbacks at the end
                // of the list: the first `count` ones are still the same.
                byBusLock.release();
                postSyncCbs = [];
                postSyncCbs.resize(count);
                byBusLock.acquire();
                for (n in 0...count) {
                    postSyncCbs[n] = callbacks.shift();
                }
            }
            byBusLock.release();
            #end
        }
        #if sys
        else {
            audioFiltersLock.release();
        }
        #end

        // Make sure worklets are in sync
        ceramic.AudioFilters.syncWorklets();

        // Notify worklet post-sync callbacks
        if (postSyncCbs != null) {
            _notifyCallbacksInMainThread(postSyncCbs);
        }

        // Do the actual processing

        ceramic.AudioFilters.processBusAudioWorklets(
            bus, buffer, aSamples, aChannels, aSamplerate, time
        );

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
    /** Per-bus callbacks to execute once the audio thread created the worklets of the bus */
    static final postWorkletSyncCallbacksByBus:Array<Array<()->Void>> = [];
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
