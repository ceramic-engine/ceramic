package backend;

import ceramic.Path;
import unityengine.AudioClip;
import unityengine.ResourceRequest;

using StringTools;

#if !no_backend_docs
/**
 * Unity backend implementation for audio playback and management.
 *
 * Everything that is heard is mixed by the audio engine of ceramic for
 * Unity (see `CeramicAudioApi`): unmanaged C# compiled by Burst, hosted by a
 * single Unity audio source. It mixes the voices, the busses and the master
 * bus, and runs the audio filter worklets of the app, which the unity build
 * of ceramic compiles to Burst C# as well.
 *
 * Nothing of the app runs on the audio thread: this class only talks to the
 * engine from the main thread. On Unity 6000.3 and above the engine is
 * hosted by a scriptable audio generator, and the audio thread runs no
 * managed code at all: a collection of the garbage collector does not hold
 * the sound.
 *
 * The samples of a sound are decoded and kept in memory by the engine: the
 * `stream` loading option has no effect.
 *
 * @see AudioResourceImpl The Unity-specific audio resource wrapper
 * @see AudioHandleImpl The Unity-specific playback handle
 * @see CeramicAudioApi The audio engine
 */
#end
class Audio implements spec.Audio {

/// Lifecycle

    #if !no_backend_docs
    /**
     * Create a new Unity audio backend instance.
     * The audio engine is created when first needed.
     */
    #end
    public function new() {}

    var inited:Bool = false;

    function init():Void {

        if (inited) return;
        inited = true;

        // `ceramic_unity_audio_filter_host` hosts the engine in an
        // OnAudioFilterRead callback even where a scriptable generator
        // exists (same mix, but the audio thread then runs managed code)
        CeramicAudioApi.Init(#if ceramic_unity_audio_filter_host true #else false #end);

    }

/// Public API

    #if !no_backend_docs
    /**
     * Load an audio file from Unity's Resources folder.
     *
     * The loading process:
     * 1. Normalizes the path (absolute or relative to assets)
     * 2. Checks if already loaded (returns cached with increased retain count)
     * 3. Checks if currently loading (adds callback to queue)
     * 4. Loads via Unity's Resources API
     * 5. Hands the samples of the clip to the audio engine, and unloads the clip
     * 6. Caches the result and notifies all waiting callbacks
     *
     * Unless the load is synchronous, it takes several frames and does not
     * hold the app: the samples are copied a part at a time, and a clip
     * imported with "Load In Background" (what the unity build of ceramic
     * sets) is decoded by Unity away from the main thread.
     *
     * File extensions are automatically stripped for Unity Resources API.
     * HTTP/HTTPS URLs are not currently supported.
     *
     * @param path Path to the audio file (relative to Resources or absolute)
     * @param options Loading options (`loadMethod`)
     * @param _done Callback with loaded AudioResource or null on failure
     */
    #end
    public function load(path:String, ?options:LoadAudioOptions, _done:AudioResource->Void):Void {

        init();

        var done = function(resource:AudioResource) {
            ceramic.App.app.onceImmediate(function() {
                _done(resource);
                _done = null;
            });
        };

        path = Path.isAbsolute(path) || path.startsWith('http://') || path.startsWith('https://') ?
            path
        :
            Path.join([ceramic.App.app.settings.assetsPath, path]);

        if (path.startsWith('http://') || path.startsWith('https://')) {
            // Not implemented (yet?)
            done(null);
            return;
        }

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

        // Create callbacks list with first entry
        loadingAudioCallbacks.set(path, [function(resource:AudioResource) {
            if (resource != null) {
                var retain = loadedAudioRetainCount.exists(path) ? loadedAudioRetainCount.get(path) : 0;
                loadedAudioRetainCount.set(path, retain + 1);
            }
            done(resource);
        }]);

        // Load audio from Unity API
        var extension = Path.extension(path);
        if (soundExtensions == null)
            soundExtensions = ceramic.App.app.backend.info.soundExtensions();
        var unityPath = path;
        if (extension != null && soundExtensions.indexOf(extension.toLowerCase()) != -1) {
            unityPath = unityPath.substr(0, unityPath.length - extension.length - 1);
        }
        final synchronous = options != null && options.loadMethod == SYNC;

        function finish(resource:AudioResourceImpl) {
            var callbacks = loadingAudioCallbacks.get(path);
            loadingAudioCallbacks.remove(path);
            for (callback in callbacks) {
                callback(resource);
            }
        }

        // The engine keeps the samples of the clip: they are copied a part at a
        // time, over as many frames as it takes, so that a long sound does not
        // hold the app. A synchronous load copies them all at once
        function readClip(clip:AudioClip) {
            if (clip == null) {
                finish(null);
                return;
            }
            final clipLoad = CeramicAudioApi.BeginSoundFromClip(clip);
            var readMore:Void->Void = null;
            readMore = function() {
                final soundId = CeramicAudioApi.ContinueSoundFromClip(clipLoad, synchronous ? 0 : LOAD_SECONDS_PER_FRAME);
                if (soundId == CLIP_PENDING) {
                    ceramic.App.app.backend.onceNextUpdate(readMore);
                    return;
                }
                var resource:AudioResourceImpl = null;
                if (soundId >= 0) {
                    resource = new AudioResourceImpl(path, soundId);
                    loadedAudioResources.set(path, resource);
                }
                else {
                    ceramic.Shortcuts.log.error('Failed to read the samples of audio clip: $path (its load type must be "Decompress On Load")');
                }
                // The clip is not needed anymore
                untyped __cs__('UnityEngine.Resources.UnloadAsset({0})', clip);
                finish(resource);
            };
            readMore();
        }

        if (synchronous) {
            readClip(untyped __cs__('UnityEngine.Resources.Load<UnityEngine.AudioClip>({0})', unityPath));
        }
        else {
            var request:ResourceRequest = untyped __cs__('UnityEngine.Resources.LoadAsync<UnityEngine.AudioClip>({0})', unityPath);
            var checkRequest:Void->Void = null;
            checkRequest = function() {
                if (request.isDone) {
                    readClip(cast request.asset);
                }
                else {
                    ceramic.App.app.backend.onceNextUpdate(checkRequest);
                }
            };
            checkRequest();
        }

    }

    /** What `CeramicAudioApi.ContinueSoundFromClip` returns while there is more to read. */
    static inline final CLIP_PENDING:Int = -2;

    /** Time given at each frame to the copy of the samples of a sound that is loading, in seconds. */
    static inline final LOAD_SECONDS_PER_FRAME:Float = 0.002;

    var nextSamplesBufferIndex:Int = 0;

    #if !no_backend_docs
    /**
     * Create an audio resource from raw PCM sample data.
     *
     * The samples are copied by the audio engine. Supports both interleaved
     * and planar layouts. The resource is cached with a unique id.
     *
     * @param buffer Raw PCM samples as 32-bit floats
     * @param samples Number of samples per channel
     * @param channels Number of audio channels (1=mono, 2=stereo)
     * @param sampleRate Sample rate in Hz (e.g., 44100, 48000)
     * @param interleaved true if samples are interleaved, false if planar
     * @return Created AudioResource or null on failure
     */
    #end
    public function createFromSamplesBuffer(buffer:Float32Array, samples:Int, channels:Int, sampleRate:Float, interleaved:Bool):AudioResource {

        init();

        var id = 'samples:' + (nextSamplesBufferIndex++);

        var data:Float32Array = buffer;
        if (!interleaved && channels > 1) {
            // Convert planar to interleaved
            data = new Float32Array(samples * channels);
            for (i in 0...samples) {
                for (j in 0...channels) {
                    data[i * channels + j] = buffer[j * samples + i];
                }
            }
        }

        final soundId = CeramicAudioApi.CreateSound(data, samples, channels, Std.int(sampleRate));
        if (soundId < 0) return null;

        var resource = new AudioResourceImpl(id, soundId);
        loadedAudioResources.set(id, resource);
        loadedAudioRetainCount.set(id, 1);
        return resource;

    }

    #if !no_backend_docs
    /**
     * Get the duration of an audio resource in seconds.
     * @param audio The audio resource
     * @return Duration in seconds
     */
    #end
    inline public function getDuration(audio:AudioResource):Float {

        return (audio:AudioResourceImpl).duration;

    }

    #if !no_backend_docs
    /**
     * Gets the decoded samples of a sound, as 32 bit float planar samples
     * (one channel after another, not interleaved).
     * The engine keeps interleaved samples: they are reordered here.
     * @param audio The audio resource to read
     * @param done Called with the buffer, the number of samples of one channel,
     *             the number of channels and the sample rate in Hz, or with a
     *             `null` buffer when the samples can't be read
     */
    #end
    public function getSamplesBuffer(audio:AudioResource, done:(buffer:Float32Array, samples:Int, channels:Int, sampleRate:Float)->Void):Void {

        if (audio == null) {
            done(null, 0, 0, 0);
            return;
        }

        final soundId = (audio:AudioResourceImpl).soundId;
        final samples:Int = CeramicAudioApi.SoundFrames(soundId);
        final channels:Int = CeramicAudioApi.SoundChannels(soundId);
        final interleaved:Float32Array = CeramicAudioApi.SoundSamples(soundId);
        if (interleaved == null || samples <= 0 || channels <= 0) {
            done(null, 0, 0, 0);
            return;
        }

        var result:Float32Array;
        if (channels == 1) {
            result = interleaved;
        }
        else {
            // Convert interleaved to planar
            result = new Float32Array(samples * channels);
            for (i in 0...samples) {
                for (j in 0...channels) {
                    result[j * samples + i] = interleaved[i * channels + j];
                }
            }
        }

        done(result, samples, channels, CeramicAudioApi.SoundSampleRate(soundId));

    }

    #if !no_backend_docs
    /**
     * Resume the audio context (required for web, no-op for Unity).
     * @param done Callback with success status (always true)
     */
    #end
    inline public function resumeAudioContext(done:Bool->Void):Void {

        done(true);

    }

    #if !no_backend_docs
    /**
     * Destroy an audio resource and release its memory.
     * Uses reference counting: the samples are only released when the
     * retain count reaches 0. The sounds that were playing them are stopped.
     * @param audio The audio resource to destroy
     */
    #end
    public function destroy(audio:AudioResource):Void {

        var id = (audio:AudioResourceImpl).path;
        if (loadedAudioRetainCount.get(id) > 1) {
            loadedAudioRetainCount.set(id, loadedAudioRetainCount.get(id) - 1);
        }
        else {
            loadedAudioResources.remove(id);
            loadedAudioRetainCount.remove(id);
            final soundId = (audio:AudioResourceImpl).soundId;
            // The engine stops the voices that play these samples
            final stopped:Array<Int> = [];
            for (handle in live) {
                if (handle.resource == (audio:AudioResourceImpl) && !handle.stopped) {
                    stopped.push(handle.id);
                    handle.stopped = true;
                }
            }
            for (key in stopped) {
                final handle = live.get(key);
                live.remove(key);
                handle.id = -1;
            }
            CeramicAudioApi.DestroySound(soundId);
        }

    }

    #if !no_backend_docs
    /**
     * Play an audio resource with specified parameters.
     * Creates a new AudioHandle that controls the playback instance.
     *
     * @param audio The audio resource to play
     * @param volume Volume level (0.0 to 1.0)
     * @param pan Stereo pan (-1.0 = left, 0.0 = center, 1.0 = right)
     * @param pitch Pitch multiplier (1.0 = normal)
     * @param position Start position in seconds
     * @param loop Whether to loop the playback
     * @param bus Audio bus index for routing and effects
     * @return Handle for controlling the playback
     */
    #end
    public function play(audio:AudioResource, volume:Float = 0.5, pan:Float = 0, pitch:Float = 1, position:Float = 0, loop:Bool = false, bus:Int = 0):AudioHandle {

        return playAt(audio, volume, pan, pitch, position, loop, bus, 0);

    }

    /**
     * What is asked during a frame reaches the audio thread at once, at the
     * end of that frame: sounds played in the same frame start on the same
     * sample, a scheduled sound starts on the sample of its time, and a
     * loop region is followed by the engine.
     */
    inline public function supportsPreciseTiming():Bool {

        return true;

    }

    public function getTime():Float {

        init();
        return CeramicAudioApi.Time();

    }

    /**
     * Nothing to do: a frame is a batch already.
     */
    public function beginBatch():Void {}

    public function endBatch():Void {}

    public function getBusLevel(bus:Int):Float {

        init();
        return CeramicAudioApi.BusPeak(bus);

    }

    public function setLoopRegion(handle:AudioHandle, start:Float, end:Float):Void {

        final h:AudioHandleImpl = handle;
        if (!h.stopped) CeramicAudioApi.SetLoopRegion(h.id, start, end);

    }

    public function setEndPosition(handle:AudioHandle, position:Float):Void {

        final h:AudioHandleImpl = handle;
        if (!h.stopped) CeramicAudioApi.SetEndPosition(h.id, position);

    }

    public function fadeVolume(handle:AudioHandle, volume:Float, duration:Float):Void {

        final h:AudioHandleImpl = handle;
        h.volume = volume;
        if (!h.stopped) CeramicAudioApi.FadeVolume(h.id, volume, duration);

    }

    public function fadeBusVolume(bus:Int, volume:Float, duration:Float):Void {

        init();
        CeramicAudioApi.FadeBusVolume(bus, volume, duration);

    }

    public function playAt(audio:AudioResource, volume:Float, pan:Float, pitch:Float, position:Float, loop:Bool, bus:Int, time:Float):AudioHandle {

        init();

        final resource:AudioResourceImpl = audio;
        final handle = new AudioHandleImpl(resource, bus);
        handle.volume = volume;
        handle.pan = pan;
        handle.pitch = pitch;
        handle.loop = loop;
        handle.position = position;

        handle.id = CeramicAudioApi.PlayAt(resource.soundId, volume, pan, pitch, position, loop, bus, time > 0 ? time : 0);
        if (handle.id < 0) {
            // Every voice of the engine is taken: nothing is heard, and the
            // sound is reported over at the next update
            handle.stopped = true;
            failed.push(handle);
        }
        else {
            live.set(handle.id, handle);
        }

        return handle;

    }

    public function pause(handle:AudioHandle):Void {

        final h:AudioHandleImpl = handle;
        if (h.stopped || h.paused) return;
        h.position = CeramicAudioApi.GetPosition(h.id);
        h.paused = true;
        CeramicAudioApi.Pause(h.id);

    }

    public function resume(handle:AudioHandle):Void {

        final h:AudioHandleImpl = handle;
        if (h.stopped || !h.paused) return;
        h.paused = false;
        CeramicAudioApi.Resume(h.id);

    }

    public function stop(handle:AudioHandle):Void {

        final h:AudioHandleImpl = handle;
        if (h.stopped) return;
        h.stopped = true;
        h.paused = false;
        h.position = 0;
        CeramicAudioApi.Stop(h.id);
        live.remove(h.id);
        h.id = -1;

    }

    public function getVolume(handle:AudioHandle):Float {

        return (handle:AudioHandleImpl).volume;

    }

    public function setVolume(handle:AudioHandle, volume:Float):Void {

        final h:AudioHandleImpl = handle;
        h.volume = volume;
        if (!h.stopped) CeramicAudioApi.SetVolume(h.id, volume);

    }

    public function getPan(handle:AudioHandle):Float {

        return (handle:AudioHandleImpl).pan;

    }

    public function setPan(handle:AudioHandle, pan:Float):Void {

        final h:AudioHandleImpl = handle;
        h.pan = pan;
        if (!h.stopped) CeramicAudioApi.SetPan(h.id, pan);

    }

    public function getPitch(handle:AudioHandle):Float {

        return (handle:AudioHandleImpl).pitch;

    }

    public function setPitch(handle:AudioHandle, pitch:Float):Void {

        final h:AudioHandleImpl = handle;
        h.pitch = pitch;
        if (!h.stopped) CeramicAudioApi.SetPitch(h.id, pitch);

    }

    public function getPosition(handle:AudioHandle):Float {

        final h:AudioHandleImpl = handle;
        if (h.stopped) return 0;
        if (!h.paused) h.position = CeramicAudioApi.GetPosition(h.id);
        return h.position;

    }

    public function setPosition(handle:AudioHandle, position:Float):Void {

        final h:AudioHandleImpl = handle;
        if (h.stopped) return;
        h.position = position;
        CeramicAudioApi.SetPosition(h.id, position);

    }

    #if !no_backend_docs
    /**
     * Change whether a sound that is playing or paused loops.
     * @param handle The audio handle to modify
     * @param loop Whether playback restarts when reaching the end
     */
    #end
    public function setLoop(handle:AudioHandle, loop:Bool):Void {

        final h:AudioHandleImpl = handle;
        h.loop = loop;
        if (!h.stopped) CeramicAudioApi.SetLoop(h.id, loop);

    }

    #if !no_backend_docs
    /**
     * Set the function called when a sound that does not loop reaches its end.
     * @param complete The function to call, with the handle of the sound
     */
    #end
    public function bindComplete(complete:(handle:AudioHandle)->Void):Void {

        this.complete = complete;

    }

    #if !no_backend_docs
    /**
     * Set the volume of a bus. Like on the other backends, it is applied to
     * what leaves the filters of the bus, and the volume of the master
     * bus (0) to everything that is heard.
     *
     * @param bus The audio bus index (0 for the master bus)
     * @param volume The new volume of the bus
     */
    #end
    public function setBusVolume(bus:Int, volume:Float):Void {

        init();
        CeramicAudioApi.SetBusVolume(bus, volume);

    }

    #if !no_backend_docs
    /**
     * Release a bus that is not used anymore: its volume is reset for the
     * next bus that gets this index.
     * @param bus The audio bus index
     */
    #end
    public function destroyBus(bus:Int):Void {

        init();
        CeramicAudioApi.SetBusVolume(bus, 1.0);

    }

    #if !no_backend_docs
    /**
     * Hands to the audio thread, all at once, what was asked of the sounds
     * since the last time: sounds played in the same update start on the
     * same sample.
     */
    #end
    @:allow(backend.Backend)
    function flush():Void {

        if (!inited) return;

        CeramicAudioApi.Flush();

    }

    #if !no_backend_docs
    /**
     * Follows the sounds that are playing and the filters: tells the sounds
     * that reached their end, the filters that started processing, and
     * gives the engine the params that changed.
     * @param delta Time elapsed since the last update in seconds
     */
    #end
    @:allow(backend.Backend)
    function update(delta:Float):Void {

        if (!inited) return;

        CeramicAudioApi.Update();

        // Sounds that could not be played
        while (failed.length > 0) {
            final handle = failed.shift();
            if (complete != null) complete(handle);
        }

        // Sounds that reached their end
        var ended = CeramicAudioApi.PollEnded();
        while (ended != -1) {
            final handle = live.get(ended);
            if (handle != null) {
                live.remove(ended);
                handle.stopped = true;
                handle.id = -1;
                if (complete != null) complete(handle);
            }
            ended = CeramicAudioApi.PollEnded();
        }

        // Filters whose worklet processed its first block
        var ready = CeramicAudioApi.PollFilterReady();
        while (ready != -1) {
            final info = filters.get(ready);
            if (info != null && info.onReady != null) {
                final onReady = info.onReady;
                info.onReady = null;
                onReady(info.bus);
            }
            ready = CeramicAudioApi.PollFilterReady();
        }

        // Params that changed
        for (info in filters) {
            if (info.paramsDirty) {
                // A batch of changes is being written (`acquireParams()`):
                // it is handed over as a whole once released
                if (@:privateAccess info.filter.paramsAcquired) continue;
                info.paramsDirty = false;
                final count = stageParams(info.filter);
                if (count > 0) {
                    CeramicAudioApi.SetFilterParams(info.id, paramsScratch, count);
                }
            }
        }

    }

    #if !no_backend_docs
    /**
     * Copies the params of a filter into the staging buffer.
     * @return The number of params
     */
    #end
    function stageParams(filter:ceramic.AudioFilter):Int {

        final filterParams = @:privateAccess filter.params;
        final count = filterParams.length;
        if (paramsScratch.length < count) {
            paramsScratch = new cs.NativeArray<Float>(count);
        }
        for (p in 0...count) {
            paramsScratch[p] = filterParams[p];
        }
        return count;

    }

    #if !no_backend_docs
    /**
     * Check if hot reload is supported for audio paths.
     * Unity backend doesn't support hot reload.
     * @return Always false
     */
    #end
    inline public function supportsHotReloadPath():Bool {

        return false;

    }

    #if !no_backend_docs
    /**
     * Add an audio filter to a bus.
     *
     * Its worklet is created at once, in the Burst C# the unity build of
     * ceramic compiled from the worklet classes of the app, and handed to
     * the audio thread. Filters are processed in the order they were added.
     *
     * @param bus The audio bus index
     * @param filter The audio filter to add
     * @param onReady Called once the filter processed its first block
     */
    #end
    public function addFilter(bus:Int, filter:ceramic.AudioFilter, onReady:(bus:Int)->Void):Void {

        init();

        final className = Type.getClassName(filter.workletClass());
        final typeId = CeramicAudioWorkletTypes.IdOf(className);
        if (typeId < 0) {
            ceramic.Shortcuts.log.error('Audio filter worklet $className was not compiled with the app: the filter is ignored');
            return;
        }

        final count = stageParams(filter);
        if (!CeramicAudioApi.AddFilter(bus, filter.filterId, typeId, paramsScratch, count)) {
            ceramic.Shortcuts.log.error('Failed to add audio filter $className to bus $bus');
            return;
        }

        filters.set(filter.filterId, {
            id: filter.filterId,
            bus: bus,
            filter: filter,
            onReady: onReady
        });

    }

    #if !no_backend_docs
    /**
     * Remove an audio filter from a bus.
     *
     * @param bus The audio bus index
     * @param filterId The unique ID of the filter to remove
     */
    #end
    public function removeFilter(bus:Int, filterId:Int):Void {

        if (!filters.exists(filterId)) return;
        filters.remove(filterId);
        CeramicAudioApi.RemoveFilter(filterId);

    }

    #if !no_backend_docs
    /**
     * Notify that filter parameters have changed and need syncing.
     * They are given to the engine at the next update.
     *
     * @param bus The audio bus index
     * @param filterId The filter whose parameters changed
     */
    #end
    public function filterParamsChanged(bus:Int, filterId:Int):Void {

        final info = filters.get(filterId);
        if (info != null) info.paramsDirty = true;

    }

/// Internal

    var complete:(handle:AudioHandle)->Void = null;

    #if !no_backend_docs
    /** The sounds that are playing or paused, by the handle of their voice in the engine */
    #end
    var live:Map<Int,AudioHandleImpl> = new Map();

    #if !no_backend_docs
    /** The sounds that could not be played, reported over at the next update */
    #end
    var failed:Array<AudioHandleImpl> = [];

    #if !no_backend_docs
    /** The filters that are on a bus, by their id */
    #end
    var filters:Map<Int,AudioFilterInfo> = new Map();

    #if !no_backend_docs
    /** Staging buffer used to pass filter params to the engine */
    #end
    var paramsScratch:cs.NativeArray<Float> = new cs.NativeArray<Float>(8);

    #if !no_backend_docs
    /** Cached list of supported sound file extensions */
    #end
    var soundExtensions:Array<String> = null;

    #if !no_backend_docs
    /** Callbacks waiting for audio resources currently being loaded */
    #end
    var loadingAudioCallbacks:Map<String,Array<AudioResource->Void>> = new Map();

    #if !no_backend_docs
    /** Cache of loaded audio resources by path */
    #end
    var loadedAudioResources:Map<String,AudioResourceImpl> = new Map();

    #if !no_backend_docs
    /** Reference count for loaded resources (for memory management) */
    #end
    var loadedAudioRetainCount:Map<String,Int> = new Map();

} //Audio
