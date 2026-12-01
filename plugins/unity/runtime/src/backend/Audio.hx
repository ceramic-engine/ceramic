package backend;

import ceramic.Path;
import ceramic.WaitCallbacks;
import unityengine.AudioClip;

using StringTools;

#if !no_backend_docs
/**
 * Unity backend implementation for audio playback and management.
 * 
 * This class provides the bridge between Ceramic's audio system and Unity's
 * AudioSource/AudioClip system. It handles:
 * - Loading audio resources from Unity's Resources folder
 * - Playing, pausing, and controlling audio playback
 * - Managing audio buses with effects processing
 * - Audio filter worklet integration for DSP effects
 * - Resource lifecycle management with reference counting
 * 
 * The implementation uses Unity's built-in audio system while providing
 * Ceramic's unified audio API, including support for:
 * - Multiple audio buses with independent effects chains
 * - Real-time audio filtering via worklets
 * - 3D spatial audio via pan controls
 * - Pitch shifting and time stretching
 * 
 * @see AudioResourceImpl The Unity-specific audio resource wrapper
 * @see AudioHandleImpl The Unity-specific playback handle
 * @see AudioSources Unity audio source pool manager
 */
#end
class Audio implements spec.Audio {

/// Lifecycle

    #if !no_backend_docs
    /**
     * Create a new Unity audio backend instance.
     * Initializes the audio system but doesn't create any Unity objects yet.
     */
    #end
    public function new() {}

/// Public API

    #if !no_backend_docs
    /**
     * Load an audio file from Unity's Resources folder or file system.
     * 
     * The loading process:
     * 1. Normalizes the path (absolute or relative to assets)
     * 2. Checks if already loaded (returns cached with increased retain count)
     * 3. Checks if currently loading (adds callback to queue)
     * 4. Loads via Unity's Resources.Load<AudioClip> API
     * 5. Caches the result and notifies all waiting callbacks
     * 
     * File extensions are automatically stripped for Unity Resources API.
     * HTTP/HTTPS URLs are not currently supported.
     * 
     * @param path Path to the audio file (relative to Resources or absolute)
     * @param options Loading options (currently unused)
     * @param _done Callback with loaded AudioResource or null on failure
     */
    #end
    public function load(path:String, ?options:LoadAudioOptions, _done:AudioResource->Void):Void {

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

        // Load
        function doLoad() {

            // Load audio from Unity API
            var extension = Path.extension(path);
            if (soundExtensions == null)
                soundExtensions = ceramic.App.app.backend.info.soundExtensions();
            var unityPath = path;
            if (extension != null && soundExtensions.indexOf(extension.toLowerCase()) != -1) {
                unityPath = unityPath.substr(0, unityPath.length - extension.length - 1);
            }
            var unityResource:AudioClip = untyped __cs__('UnityEngine.Resources.Load<UnityEngine.AudioClip>({0})', unityPath);

            if (unityResource != null) {

                function doCreate() {
                    var resource = new AudioResourceImpl(path, unityResource);

                    loadedAudioResources.set(path, resource);
                    var callbacks = loadingAudioCallbacks.get(path);
                    loadingAudioCallbacks.remove(path);
                    for (callback in callbacks) {
                        callback(resource);
                    }
                }

                doCreate();
            }
            else {

                function doFail() {
                    var callbacks = loadingAudioCallbacks.get(path);
                    loadingAudioCallbacks.remove(path);
                    for (callback in callbacks) {
                        callback(null);
                    }
                }

                doFail();
            }
        }

        doLoad();

    }

    var nextSamplesBufferIndex:Int = 0;

    #if !no_backend_docs
    /**
     * Create an audio resource from raw PCM sample data.
     * 
     * This method creates a Unity AudioClip from the provided samples and
     * wraps it in an AudioResource. Supports both interleaved and planar
     * audio formats. The resource is automatically cached with a unique ID.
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

        var id = 'samples:' + (nextSamplesBufferIndex++);

        var unityResource = AudioClip.Create(
            id, samples, channels, Std.int(sampleRate), false
        );

        if (unityResource != null) {

            if (interleaved) {
                unityResource.SetData(buffer, 0);
            }
            else {
                // Convert planar to interleaved
                var interleavedBuffer = new Float32Array(samples * channels);
                for (i in 0...samples) {
                    for (j in 0...channels) {
                        var planarIndex = j * samples + i;
                        var interleavedIndex = i * channels + j;
                        interleavedBuffer[interleavedIndex] = buffer[planarIndex];
                    }
                }
                unityResource.SetData(interleavedBuffer, 0);
            }

            var resource = new AudioResourceImpl(id, unityResource);
            loadedAudioResources.set(id, resource);
            loadedAudioRetainCount.set(id, 1);
            return resource;
        }

        return null;
    }

    #if !no_backend_docs
    /**
     * Get the duration of an audio resource in seconds.
     * @param audio The audio resource
     * @return Duration in seconds
     */
    #end
    inline public function getDuration(audio:AudioResource):Float {

        return (audio:AudioResourceImpl).unityResource.length;

    }

    #if !no_backend_docs
    /**
     * Gets the decoded samples of an audio clip, as 32 bit float planar samples
     * (one channel after another, not interleaved).
     * Unity provides interleaved samples: they are reordered here.
     * @param audio The audio resource to read
     * @param done Called with the buffer, the number of samples of one channel,
     *             the number of channels and the sample rate in Hz, or with a
     *             `null` buffer when the clip data can't be read
     */
    #end
    public function getSamplesBuffer(audio:AudioResource, done:(buffer:Float32Array, samples:Int, channels:Int, sampleRate:Float)->Void):Void {

        var clip = audio != null ? (audio:AudioResourceImpl).unityResource : null;
        if (clip == null) {
            done(null, 0, 0, 0);
            return;
        }

        var samples:Int = clip.samples;
        var channels:Int = clip.channels;
        if (samples <= 0 || channels <= 0) {
            done(null, 0, 0, 0);
            return;
        }

        var interleaved = new Float32Array(samples * channels);
        if (!clip.GetData(interleaved, 0)) {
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

        done(result, samples, channels, clip.frequency);

    }

    #if !no_backend_docs
    /**
     * Resume the audio context (required for web, no-op for Unity).
     * Unity doesn't have the same audio context restrictions as web browsers,
     * so this always succeeds immediately.
     * @param done Callback with success status (always true)
     */
    #end
    inline public function resumeAudioContext(done:Bool->Void):Void {

        done(true);

    }

    #if !no_backend_docs
    /**
     * Destroy an audio resource and release its memory.
     * Uses reference counting - only unloads from Unity when retain count reaches 0.
     * @param audio The audio resource to destroy
     */
    #end
    inline public function destroy(audio:AudioResource):Void {

        var id = (audio:AudioResourceImpl).path;
        if (loadedAudioRetainCount.get(id) > 1) {
            loadedAudioRetainCount.set(id, loadedAudioRetainCount.get(id) - 1);
        }
        else {
            loadedAudioResources.remove(id);
            loadedAudioRetainCount.remove(id);
            untyped __cs__('UnityEngine.Resources.UnloadAsset({0})', (audio:AudioResourceImpl).unityResource);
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

        // The filters of the master bus (0) process the final mix: only the
        // sounds of another bus with filters go through the mixer of that bus
        var handle = new AudioHandleImpl(audio, bus, bus != 0 && busHasFilter[bus] == true);

        handle.volume = volume;
        handle.pan = pan;
        handle.pitch = pitch;
        handle.position = position;
        handle.loop = loop;

        handle.play();

        return handle;

    }

    #if !no_backend_docs
    /**
     * Pause audio playback.
     * @param handle The audio handle to pause
     */
    #end
    public function pause(handle:AudioHandle):Void {

        (handle:AudioHandleImpl).pause();

    }

    #if !no_backend_docs
    /**
     * Resume paused audio playback.
     * @param handle The audio handle to resume
     */
    #end
    public function resume(handle:AudioHandle):Void {

        (handle:AudioHandleImpl).resume();

    }

    #if !no_backend_docs
    /**
     * Stop audio playback completely.
     * @param handle The audio handle to stop
     */
    #end
    public function stop(handle:AudioHandle):Void {

        (handle:AudioHandleImpl).stop();

    }

    public function getVolume(handle:AudioHandle):Float {

        return (handle:AudioHandleImpl).volume;

    }

    public function setVolume(handle:AudioHandle, volume:Float):Void {

        (handle:AudioHandleImpl).volume = volume;

    }

    public function getPan(handle:AudioHandle):Float {

        return (handle:AudioHandleImpl).pan;

    }

    public function setPan(handle:AudioHandle, pan:Float):Void {

        (handle:AudioHandleImpl).pan = pan;

    }

    public function getPitch(handle:AudioHandle):Float {

        return (handle:AudioHandleImpl).pitch;

    }

    public function setPitch(handle:AudioHandle, pitch:Float):Void {

        (handle:AudioHandleImpl).pitch = pitch;

    }

    public function getPosition(handle:AudioHandle):Float {

        return (handle:AudioHandleImpl).position;

    }

    public function setPosition(handle:AudioHandle, position:Float):Void {

        (handle:AudioHandleImpl).position = position;

    }

    #if !no_backend_docs
    /**
     * Change whether a sound that is playing or paused loops.
     * @param handle The audio handle to modify
     * @param loop Whether playback restarts when reaching the end
     */
    #end
    public function setLoop(handle:AudioHandle, loop:Bool):Void {

        (handle:AudioHandleImpl).loop = loop;

    }

    #if !no_backend_docs
    /**
     * Set the function called when a sound that does not loop reaches its end.
     * @param complete The function to call, with the handle of the sound
     */
    #end
    public function bindComplete(complete:(handle:AudioHandle)->Void):Void {

        @:privateAccess AudioHandleImpl._complete = complete;

    }

    #if !no_backend_docs
    /**
     * Set the volume of a bus.
     *
     * The volume of the master bus (0) is applied to the final mix, and
     * the volume of a bus with filters to what leaves these filters: like
     * on the other backends, a bus volume comes after the filters.
     *
     * @param bus The audio bus index (0 for the master bus)
     * @param volume The new volume of the bus
     */
    #end
    public function setBusVolume(bus:Int, volume:Float):Void {

        @:privateAccess AudioHandleImpl.setBusVolume(bus, volume);

    }

    #if !no_backend_docs
    /**
     * Release a bus that is not used anymore: its volume and what is known
     * of its filters are reset for the next bus that gets this index.
     * @param bus The audio bus index
     */
    #end
    public function destroyBus(bus:Int):Void {

        @:privateAccess AudioHandleImpl.setBusVolume(bus, 1.0);

        // The next bus that gets this index starts without filters: its
        // sounds are played by Unity until it gets one
        busHasFilter[bus] = false;

    }

    #if !no_backend_docs
    /**
     * Follows the sounds that are playing: their position, and their end.
     * @param delta Time elapsed since the last update in seconds
     */
    #end
    @:allow(backend.Backend)
    function update(delta:Float):Void {

        @:privateAccess AudioHandleImpl._update(delta);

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
     * Add an audio filter to a specific bus.
     * 
     * This creates or updates the filter chain for the specified bus.
     * Filters are processed in the order they were added. The implementation:
     * 1. Marks the bus as having filters
     * 2. Creates Unity bus filter if needed
     * 3. Initializes the filter worklet for DSP processing
     * 4. Synchronizes filter parameters
     * 
     * Thread-safe with spin locks for audio thread coordination.
     * 
     * @param bus The audio bus index
     * @param filter The audio filter to add
     * @param onReady Callback when filter is ready for processing
     */
    #end
    public function addFilter(bus:Int, filter:ceramic.AudioFilter, onReady:(bus:Int)->Void):Void {

        final firstFilterOfBus = (busHasFilter[bus] != true);
        busHasFilter[bus] = true;

        // Everything that allocates is built before a lock is taken
        final filterWorkletClass = filter.workletClass();
        final filterInfo:AudioFilterInfo = {
            id: filter.filterId,
            filter: filter,
            workletClass: filterWorkletClass
        };

        // A filter removed before it got ready is not told ready afterwards
        // (`removed` is only used by the main thread)
        final wait = new WaitCallbacks(() -> {
            if (!filterInfo.removed) onReady(bus);
        });
        final filterWorkletReady = wait.callback();
        final busFilterReady = wait.callback();

        var createUnityBusFilter = false;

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
            createUnityBusFilter = true;
        }

        // The list of a bus only changes while the lock of that bus is held,
        // as the audio thread walks it with that lock only. The callback is
        // queued in the same step: when the audio thread sees it, it has
        // seen the filter too.
        final byBusLock = filterLocksByBus[bus];
        final callbacks = postWorkletSyncCallbacksByBus[bus];
        byBusLock.acquire();
        audioFiltersLock.release();
        filters.push(filterInfo);
        callbacks.push(filterWorkletReady);
        byBusLock.release();

        if (createUnityBusFilter) {
            AudioSources.shared.createBusFilter(
                bus
            );
        }

        if (firstFilterOfBus) {
            // The sounds that are already playing on this bus get filtered too
            @:privateAccess AudioHandleImpl.busGotFilters(bus);
        }

        audioFiltersLock.acquire();

        // Trigger ready if the bus filter is already created
        final hasBusFilter = activeBusFilters.length > bus ? (activeBusFilters[bus] ?? false) : false;
        if (hasBusFilter) {
            audioFiltersLock.release();
            busFilterReady();
        }
        else {
            if (busFilterReadyCallbacks[bus] == null) {
                busFilterReadyCallbacks[bus] = [];
            }
            busFilterReadyCallbacks[bus].push(busFilterReady);
            audioFiltersLock.release();
        }

    }

    #if !no_backend_docs
    /**
     * Remove an audio filter from a bus.
     * Cleans up the filter worklet and updates the filter chain.
     * 
     * @param bus The audio bus index
     * @param filterId The unique ID of the filter to remove
     */
    #end
    public function removeFilter(bus:Int, filterId:Int):Void {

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

    }

    #if !no_backend_docs
    /**
     * Notify that filter parameters have changed and need syncing.
     * The actual parameter update happens in the next audio processing callback.
     * 
     * @param bus The audio bus index
     * @param filterId The filter whose parameters changed
     */
    #end
    public function filterParamsChanged(bus:Int, filterId:Int):Void {

        audioFiltersLock.acquire();

        var filters = filterIdsByBus[bus];
        if (filters != null) {
            final byBusLock = filterLocksByBus[bus];
            byBusLock.acquire();
            audioFiltersLock.release();

            for (i in 0...filters.length) {
                final filterInfo = filters[i];
                if (filterInfo.id == filterId) {
                    filterInfo.paramsDirty = true;
                    break;
                }
            }

            byBusLock.release();
        }
        else {
            audioFiltersLock.release();
        }

    }

    #if !no_backend_docs
    /**
     * Called from Unity audio thread when a bus filter is created.
     * Marks the bus as active and returns the waiting callbacks to notify.
     * 
     * @param bus The audio bus index
     * @param instanceId Unity instance ID (unused)
     * @return The callbacks to notify, or `null` if there is none
     */
    #end
    static function _unityFilterCreate(bus:Int, instanceId:Int):Array<()->Void> {
        // Already acquired
        //audioFiltersLock.acquire();

        // The callbacks to notify are returned: the caller notifies them
        // once it released the lock, as notifying allocates
        var toNotify:Array<()->Void> = null;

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

        //audioFiltersLock.release();

        return toNotify;
    }

    #if !no_backend_docs
    /**
     * Execute callbacks in the main thread.
     * Used to safely notify from audio thread context.
     * 
     * @param toNotify Array of callbacks to execute
     */
    #end
    static function _notifyCallbacksInMainThread(toNotify:Array<()->Void>):Void {
        ceramic.Runner.runInMain(() -> {
            for (i in 0...toNotify.length) {
                final cb = toNotify[i];
                cb();
            }
        });
    }

    #if !no_backend_docs
    /**
     * Called from Unity audio thread when a bus filter is destroyed.
     * Marks the bus as inactive.
     * 
     * @param bus The audio bus index
     * @param instanceId Unity instance ID (unused)
     */
    #end
    static function _unityFilterDestroy(bus:Int, instanceId:Int):Void {
        audioFiltersLock.acquire();
        activeBusFilters[bus] = false;
        audioFiltersLock.release();
    }

    #if !no_backend_docs
    /**
     * Audio processing callback from Unity's audio thread.
     * 
     * This is called for each audio buffer that needs processing. It:
     * 1. Ensures the bus filter is marked as created
     * 2. Creates worklets for any new filters
     * 3. Syncs filter parameters if they've changed
     * 4. Processes the audio through all active filter worklets
     * 
     * Thread-safe with careful lock management to avoid audio glitches.
     * 
     * @param bus The audio bus being processed
     * @param instanceId Unity instance ID
     * @param aBuffer Audio sample buffer to process
     * @param aSamples Number of samples in the buffer
     * @param aChannels Number of audio channels
     * @param aSamplerate Sample rate in Hz
     * @param time Current audio time
     */
    #end
    static function _unityFilterProcess(bus:Int, instanceId:Int, aBuffer:Float32Array, aSamples:Int, aChannels:Int, aSamplerate:Single, time:Float):Void {

        // Locks: `audioFiltersLock` protects the arrays indexed by bus (which
        // list, which lock and which callbacks belong to a bus). The lock of
        // a bus protects the content of its list of filters, the `worklet`
        // and `paramsDirty` of each of them, and its list of callbacks. The
        // lock of a bus is always taken while `audioFiltersLock` is held,
        // never the other way around.

        audioFiltersLock.acquire();

        var busFilterCbs:Array<()->Void> = null;
        if (activeBusFilters[bus] != true) {
            busFilterCbs = _unityFilterCreate(bus, instanceId);
        }

        var postSyncCbs:Array<()->Void> = null;

        var filters = filterIdsByBus[bus];
        if (filters != null) {

            final byBusLock = filterLocksByBus[bus];
            final callbacks = postWorkletSyncCallbacksByBus[bus];
            byBusLock.acquire();
            audioFiltersLock.release();

            var i = 0;
            while (i < filters.length) {
                final filterInfo = filters[i];

                // Create filter worklet if needed
                if (filterInfo.worklet == null) {
                    // Creating a worklet allocates and runs its constructor:
                    // done without the lock, which is taken again to store it
                    final filterId = filterInfo.id;
                    final workletClass = filterInfo.workletClass;
                    byBusLock.release();
                    final worklet = ceramic.AudioFilters.createWorklet(
                        bus,
                        filterId,
                        workletClass
                    );
                    byBusLock.acquire();
                    if (filters.indexOf(filterInfo) != -1) {
                        filterInfo.worklet = worklet;
                    }
                    else {
                        // The filter was removed while the worklet was being
                        // created. The main thread found no worklet to
                        // destroy: it is done here.
                        byBusLock.release();
                        ceramic.AudioFilters.destroyWorklet(
                            bus,
                            filterId
                        );
                        byBusLock.acquire();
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
        }
        else {
            audioFiltersLock.release();
        }

        // Notify the callbacks that waited for the bus filter
        if (busFilterCbs != null) {
            _notifyCallbacksInMainThread(busFilterCbs);
        }

        // Make sure worklets are in sync
        ceramic.AudioFilters.syncWorklets();

        // Notify worklet post-sync callbacks
        if (postSyncCbs != null) {
            _notifyCallbacksInMainThread(postSyncCbs);
        }

        // Do the actual processing
        ceramic.AudioFilters.processBusAudioWorklets(
            bus, aBuffer, aSamples, aChannels, aSamplerate, time
        );

    }

/// Internal

    // Thread synchronization for audio filter management

    static final audioFiltersLock = new ceramic.SpinLock();
    static final filterLocksByBus:Array<ceramic.SpinLock> = [];

    static final filterIdsByBus:Array<Array<AudioFilterInfo>> = [];

    static final activeBusFilters:Array<Bool> = [];

    // Only used in main thread so no lock needed for this one
    static final busHasFilter:Array<Bool> = [];

    static final busFilterReadyCallbacks:Array<Array<()->Void>> = [];

    // Per bus: callbacks to execute once the audio thread created the worklets of the bus
    static final postWorkletSyncCallbacksByBus:Array<Array<()->Void>> = [];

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