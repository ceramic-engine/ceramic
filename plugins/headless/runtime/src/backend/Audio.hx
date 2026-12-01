package backend;

import ceramic.Path;

using StringTools;

#if !no_backend_docs
/**
 * Audio system implementation for the headless backend.
 * 
 * This class provides a mock audio implementation that maintains
 * the same interface as other Ceramic backends but doesn't actually
 * play any audio. This is suitable for:
 * - Automated testing
 * - Server-side applications
 * - CI/CD environments
 * - Any scenario where audio output is not needed
 * 
 * All audio operations return valid handles and maintain state
 * but produce no actual sound output.
 */
#end
class Audio implements spec.Audio {

/// Lifecycle

    #if !no_backend_docs
    /**
     * Creates a new headless audio system instance.
     */
    #end
    public function new() {}

/// Public API

    #if !no_backend_docs
    /**
     * Loads an audio resource from the specified path.
     * 
     * In headless mode, this creates a mock audio resource without
     * actually loading any audio data.
     * 
     * @param path Path to the audio file (ignored in headless mode)
     * @param options Optional loading parameters (ignored in headless mode)
     * @param _done Callback function called with the loaded audio resource
     */
    #end
    public function load(path:String, ?options:LoadAudioOptions, _done:AudioResource->Void):Void {

        var done = function(resource:AudioResource) {
            ceramic.App.app.onceImmediate(function() {
                _done(resource);
                _done = null;
            });
        };

        final resource = new AudioResourceImpl();
        resource.duration = wavDuration(path);
        done(resource);

    }

    /**
     * The duration of a WAV file, read from its header, so that time passes
     * for a loaded sound as it does for one created from samples. `0` for
     * another format, or when the file can't be read.
     */
    function wavDuration(path:String):Float {

        #if (!ceramic_no_fs && (sys || node || nodejs || hxnodejs))

        if (path == null) return 0;
        final query = path.indexOf('?');
        if (query != -1) path = path.substring(0, query);
        if (!StringTools.endsWith(path.toLowerCase(), '.wav')) return 0;

        if (!Path.isAbsolute(path)) {
            path = Path.join([ceramic.App.app.settings.assetsPath, path]);
        }

        try {
            if (!sys.FileSystem.exists(path) || sys.FileSystem.isDirectory(path)) return 0;
            final bytes = sys.io.File.getBytes(path);
            if (bytes.length < 44 || bytes.getString(0, 4) != 'RIFF' || bytes.getString(8, 4) != 'WAVE') return 0;

            var byteRate = 0;
            var offset = 12;
            while (offset + 8 <= bytes.length) {
                final id = bytes.getString(offset, 4);
                final size = bytes.getInt32(offset + 4);
                if (id == 'fmt ' && offset + 20 <= bytes.length) {
                    byteRate = bytes.getInt32(offset + 16);
                }
                else if (id == 'data') {
                    return byteRate > 0 ? size / byteRate : 0;
                }
                if (size < 0) break;
                offset += 8 + size + (size % 2);
            }
        }
        catch (e:Dynamic) {}

        #end

        return 0;

    }

    #if !no_backend_docs
    /**
     * Creates an audio resource from a samples buffer.
     * 
     * In headless mode, this creates a mock audio resource without
     * processing the provided audio data.
     * 
     * @param buffer Audio sample data (ignored in headless mode)
     * @param samples Number of samples in the buffer
     * @param channels Number of audio channels
     * @param sampleRate Sample rate in Hz
     * @param interleaved Whether the samples are interleaved
     * @return A mock audio resource
     */
    #end
    public function createFromSamplesBuffer(buffer:Float32Array, samples:Int, channels:Int, sampleRate:Float, interleaved:Bool):AudioResource {

        var resource = new AudioResourceImpl();
        if (sampleRate > 0) {
            resource.duration = samples / sampleRate;
        }
        return resource;

    }

    #if !no_backend_docs
    /**
     * Gets the decoded samples of an audio resource.
     *
     * @param audio The audio resource to read
     * @param done Always called with a `null` buffer in headless mode since no actual audio is loaded
     */
    #end
    public function getSamplesBuffer(audio:AudioResource, done:(buffer:Float32Array, samples:Int, channels:Int, sampleRate:Float)->Void):Void {

        done(null, 0, 0, 0);

    }

    #if !no_backend_docs
    /**
     * Indicates whether this backend supports hot reloading of audio assets.
     * 
     * @return Always false for the headless backend
     */
    #end
    inline public function supportsHotReloadPath():Bool {

        return false;

    }

    #if !no_backend_docs
    /**
     * Gets the duration of an audio resource in seconds.
     * 
     * @param audio The audio resource to query
     * @return Always 0 in headless mode since no actual audio is loaded
     */
    #end
    inline public function getDuration(audio:AudioResource):Float {

        return audio != null ? (audio:AudioResourceImpl).duration : 0;

    }

    #if !no_backend_docs
    /**
     * Resumes the audio context (typically after user interaction).
     * 
     * In headless mode, this immediately reports success since
     * there's no actual audio context to resume.
     * 
     * @param done Callback function called with the result (always true)
     */
    #end
    inline public function resumeAudioContext(done:Bool->Void):Void {

        done(true);

    }

    #if !no_backend_docs
    /**
     * Destroys an audio resource and frees its memory.
     * 
     * In headless mode, this is a no-op since no actual
     * audio resources are allocated.
     * 
     * @param audio The audio resource to destroy
     */
    #end
    inline public function destroy(audio:AudioResource):Void {

        //

    }

    #if !no_backend_docs
    /**
     * Plays an audio resource with the specified parameters.
     * 
     * In headless mode, this creates a mock audio handle that
     * maintains the specified audio properties but produces no sound.
     * 
     * @param audio The audio resource to play
     * @param volume Playback volume (0.0 to 1.0)
     * @param pan Stereo pan (-1.0 left to 1.0 right)
     * @param pitch Playback pitch (1.0 = normal speed)
     * @param position Starting position in seconds
     * @param loop Whether to loop the audio
     * @param channel Audio channel to use
     * @return A mock audio handle with the specified properties
     */
    #end
    public function play(audio:AudioResource, volume:Float = 0.5, pan:Float = 0, pitch:Float = 1, position:Float = 0, loop:Bool = false, bus:Int = 0):AudioHandle {

        var handle = new AudioHandleImpl();
        handle.volume = volume;
        handle.pan = pan;
        handle.pitch = pitch;
        handle.position = position;
        handle.loop = loop;
        handle.bus = bus;
        handle.duration = audio != null ? (audio:AudioResourceImpl).duration : 0;
        playing.push(handle);
        return handle;

    }

    /**
     * The sounds that are playing or paused. Nothing is heard on this
     * backend, but time passes for them: their position follows the time of
     * the app and they reach their end.
     */
    public var playing(default, null):Array<AudioHandleImpl> = [];

    /**
     * The volume last set on each bus (1.0 when never set).
     */
    public var busVolumes(default, null):Array<Float> = [];

    /**
     * The filters of each bus, by id, in the order they were added.
     */
    public var busFilterIds(default, null):Array<Array<Int>> = [];

    var complete:(handle:AudioHandle)->Void = null;

    var ended:Array<AudioHandleImpl> = [];

    /**
     * The audio clock: nothing is heard on this backend, so it is the time
     * of the app since the backend started.
     */
    public var time(default, null):Float = 0;

    /**
     * How many batches are open (see `beginBatch()`).
     */
    public var batchDepth(default, null):Int = 0;

    var busFades:Array<{to:Float, left:Float}> = [];

    /**
     * Time passes here as the app tells it, so the calls that ask for
     * precise timing are followed as they are specified.
     */
    inline public function supportsPreciseTiming():Bool {

        return true;

    }

    public function getTime():Float {

        return time;

    }

    public function beginBatch():Void {

        batchDepth++;

    }

    public function endBatch():Void {

        if (batchDepth > 0) batchDepth--;

    }

    public function playAt(audio:AudioResource, volume:Float, pan:Float, pitch:Float, position:Float, loop:Bool, bus:Int, time:Float):AudioHandle {

        final handle:AudioHandleImpl = play(audio, volume, pan, pitch, position, loop, bus);
        if (time > this.time) handle.startTime = time;
        return handle;

    }

    /**
     * Nothing is mixed on this backend: the level of a bus is the highest
     * volume of the sounds that play on it, times the volume of the bus.
     * For the master bus, the highest of every bus, times its own volume.
     */
    public function getBusLevel(bus:Int):Float {

        var level = 0.0;
        for (i in 0...playing.length) {
            final handle = playing[i];
            if (handle.paused || handle.stopped) continue;
            if (handle.startTime >= 0 && handle.startTime > time) continue;
            if (bus != 0 && handle.bus != bus) continue;
            var value = handle.volume;
            if (bus == 0 && handle.bus != 0 && handle.bus < busVolumes.length) value *= busVolumes[handle.bus];
            if (value > level) level = value;
        }
        return level * (bus < busVolumes.length ? busVolumes[bus] : 1.0);

    }

    public function setLoopRegion(handle:AudioHandle, start:Float, end:Float):Void {

        if (handle == null) return;
        (handle:AudioHandleImpl).loopStart = start > 0 ? start : 0;
        (handle:AudioHandleImpl).loopEnd = end > 0 ? end : 0;

    }

    public function setEndPosition(handle:AudioHandle, position:Float):Void {

        if (handle == null) return;
        (handle:AudioHandleImpl).endPosition = position > 0 ? position : 0;

    }

    public function fadeVolume(handle:AudioHandle, volume:Float, duration:Float):Void {

        if (handle == null) return;
        if (duration <= 0) {
            (handle:AudioHandleImpl).volume = volume;
            (handle:AudioHandleImpl).fadeLeft = 0;
        }
        else {
            (handle:AudioHandleImpl).fadeTo = volume;
            (handle:AudioHandleImpl).fadeLeft = duration;
        }

    }

    public function fadeBusVolume(bus:Int, volume:Float, duration:Float):Void {

        while (busVolumes.length <= bus) busVolumes.push(1.0);
        while (busFades.length <= bus) busFades.push(null);
        if (duration <= 0) {
            busVolumes[bus] = volume;
            busFades[bus] = null;
        }
        else {
            busFades[bus] = { to: volume, left: duration };
        }

    }

    /**
     * Advances the sounds that are playing.
     * @param delta Time elapsed since the last update in seconds
     */
    @:allow(backend.Backend)
    function update(delta:Float):Void {

        final previousTime = time;
        time += delta;

        for (i in 0...busFades.length) {
            final fade = busFades[i];
            if (fade == null || fade.left <= 0) continue;
            final step = delta < fade.left ? delta : fade.left;
            busVolumes[i] += (fade.to - busVolumes[i]) * (step / fade.left);
            fade.left -= step;
        }

        for (i in 0...playing.length) {
            final handle = playing[i];
            if (handle.paused) continue;

            // A scheduled sound only moves from its start time on
            var elapsed = delta;
            if (handle.startTime >= 0) {
                if (handle.startTime >= time) continue;
                if (handle.startTime > previousTime) elapsed = time - handle.startTime;
                handle.startTime = -1;
            }

            if (handle.fadeLeft > 0) {
                final step = elapsed < handle.fadeLeft ? elapsed : handle.fadeLeft;
                handle.volume += (handle.fadeTo - handle.volume) * (step / handle.fadeLeft);
                handle.fadeLeft -= step;
            }

            final loopEnd = handle.loopEnd > 0 && handle.loopEnd < handle.duration ? handle.loopEnd : handle.duration;
            final looping = handle.loop && loopEnd > handle.loopStart;

            // As the engines do: a sound ends at its end position, unless its
            // loop takes it back before. A sound that is past the end of its
            // loop plays on before it goes back.
            final end = handle.endPosition > 0 && handle.endPosition < handle.duration && handle.position < handle.endPosition ? handle.endPosition : handle.duration;
            final wraps = looping && handle.position < loopEnd && loopEnd <= end;
            final limit = wraps ? loopEnd : end;
            handle.position += elapsed * handle.pitch;

            if (handle.position >= limit) {
                if (wraps || (looping && limit >= handle.duration)) {
                    final length = loopEnd - handle.loopStart;
                    handle.position = handle.loopStart + (handle.position - limit) % length;
                    handle.wraps++;
                }
                else {
                    handle.position = limit;
                    ended.push(handle);
                }
            }
        }

        while (ended.length > 0) {
            final handle = ended.shift();
            if (handle.stopped) continue;
            handle.stopped = true;
            playing.remove(handle);
            if (complete != null) complete(handle);
        }

    }

    #if !no_backend_docs
    /**
     * Pauses audio playback for the given handle.
     * 
     * @param handle The audio handle to pause
     */
    #end
    public function pause(handle:AudioHandle):Void {

        if (handle != null) (handle:AudioHandleImpl).paused = true;

    }

    #if !no_backend_docs
    /**
     * Resumes audio playback for the given handle.
     * 
     * @param handle The audio handle to resume
     */
    #end
    public function resume(handle:AudioHandle):Void {

        if (handle != null) (handle:AudioHandleImpl).paused = false;

    }

    #if !no_backend_docs
    /**
     * Stops audio playback for the given handle.
     * 
     * @param handle The audio handle to stop
     */
    #end
    public function stop(handle:AudioHandle):Void {

        if (handle == null) return;
        (handle:AudioHandleImpl).stopped = true;
        playing.remove(handle);

    }

    #if !no_backend_docs
    /**
     * Gets the current volume of an audio handle.
     * 
     * @param handle The audio handle to query
     * @return The current volume (0.0 to 1.0)
     */
    #end
    public function getVolume(handle:AudioHandle):Float {

        return (handle:AudioHandleImpl).volume;

    }

    #if !no_backend_docs
    /**
     * Sets the volume of an audio handle.
     * 
     * @param handle The audio handle to modify
     * @param volume The new volume (0.0 to 1.0)
     */
    #end
    public function setVolume(handle:AudioHandle, volume:Float):Void {

        (handle:AudioHandleImpl).volume = volume;
        (handle:AudioHandleImpl).fadeLeft = 0;

    }

    #if !no_backend_docs
    /**
     * Gets the current stereo pan of an audio handle.
     * 
     * @param handle The audio handle to query
     * @return The current pan (-1.0 left to 1.0 right)
     */
    #end
    public function getPan(handle:AudioHandle):Float {

        return (handle:AudioHandleImpl).pan;

    }

    #if !no_backend_docs
    /**
     * Sets the stereo pan of an audio handle.
     * 
     * @param handle The audio handle to modify
     * @param pan The new pan (-1.0 left to 1.0 right)
     */
    #end
    public function setPan(handle:AudioHandle, pan:Float):Void {

        (handle:AudioHandleImpl).pan = pan;

    }

    #if !no_backend_docs
    /**
     * Gets the current pitch of an audio handle.
     * 
     * @param handle The audio handle to query
     * @return The current pitch (1.0 = normal speed)
     */
    #end
    public function getPitch(handle:AudioHandle):Float {

        return (handle:AudioHandleImpl).pitch;

    }

    #if !no_backend_docs
    /**
     * Sets the pitch of an audio handle.
     * 
     * @param handle The audio handle to modify
     * @param pitch The new pitch (1.0 = normal speed)
     */
    #end
    public function setPitch(handle:AudioHandle, pitch:Float):Void {

        (handle:AudioHandleImpl).pitch = pitch;

    }

    #if !no_backend_docs
    /**
     * Gets the current playback position of an audio handle.
     * 
     * @param handle The audio handle to query
     * @return The current position in seconds
     */
    #end
    public function getPosition(handle:AudioHandle):Float {

        return (handle:AudioHandleImpl).position;

    }

    #if !no_backend_docs
    /**
     * Sets the playback position of an audio handle.
     * 
     * @param handle The audio handle to modify
     * @param position The new position in seconds
     */
    #end
    public function setPosition(handle:AudioHandle, position:Float):Void {

        (handle:AudioHandleImpl).position = position;

    }

    /**
     * Changes whether a sound that is playing or paused loops.
     */
    public function setLoop(handle:AudioHandle, loop:Bool):Void {

        if (handle != null) (handle:AudioHandleImpl).loop = loop;

    }

    /**
     * Sets the function called when a sound that does not loop reaches its end.
     */
    public function bindComplete(complete:(handle:AudioHandle)->Void):Void {

        this.complete = complete;

    }

    /**
     * Keeps the volume of a bus (nothing is heard on this backend).
     */
    public function setBusVolume(bus:Int, volume:Float):Void {

        while (busVolumes.length <= bus) busVolumes.push(1.0);
        busVolumes[bus] = volume;
        if (bus < busFades.length) busFades[bus] = null;

    }

    /**
     * Releases a bus that is not used anymore.
     */
    public function destroyBus(bus:Int):Void {

        if (bus < busVolumes.length) busVolumes[bus] = 1.0;

    }

    /**
     * Keeps track of the filter on its bus, and tells it is ready: nothing
     * processes audio on this backend.
     */
    public function addFilter(bus:Int, filter:ceramic.AudioFilter, onReady:(bus:Int)->Void):Void {

        while (busFilterIds.length <= bus) busFilterIds.push([]);
        busFilterIds[bus].push(filter.filterId);

        final filterId = filter.filterId;
        ceramic.App.app.onceImmediate(function() {
            // Unless it was removed in between
            if (bus < busFilterIds.length && busFilterIds[bus].indexOf(filterId) != -1) {
                if (onReady != null) onReady(bus);
            }
        });

    }

    public function removeFilter(bus:Int, filterId:Int):Void {

        if (bus < busFilterIds.length) busFilterIds[bus].remove(filterId);

    }

    public function filterParamsChanged(bus:Int, filterId:Int):Void {}

}
