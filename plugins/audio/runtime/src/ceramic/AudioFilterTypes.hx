package ceramic;

/**
 * The audio filters a mixer file can name.
 *
 * A mixer file says which filters a bus has by the name of their type
 * (`"LowPass"`). This is where a name gives a filter. The filters that come
 * with ceramic are registered already. A filter of a project is registered
 * by its code before the mixer is loaded:
 *
 * ```haxe
 * AudioFilterTypes.register('Radio', () -> new RadioFilter());
 * ```
 *
 * The filters that come with ceramic: `LowPass`, `HighPass`, `Equalizer`,
 * `Reverb`, `Echo`, `Compressor`, `Limiter`, `Distortion`, `Chorus` and
 * `Tremolo`.
 *
 * Naming the filters here is also what gets them compiled for the audio
 * thread of every target as soon as an app uses a mixer.
 */
class AudioFilterTypes {

    static var factories:Map<String, ()->AudioFilter> = null;

    static var names:Array<String> = null;

    static var infos:Map<String, Array<AudioFilterParamInfo>> = null;

    static function init():Void {

        if (factories != null) return;

        factories = new Map();
        names = [];
        infos = new Map();

        register('LowPass', () -> new LowPassFilter(), [
            new AudioFilterParamInfo('cutoffFrequency', 20, 20000, 1000, 'Hz', true),
            new AudioFilterParamInfo('gain', 0, 2, 1),
            new AudioFilterParamInfo('resonance', 0.1, 30, 0.707, '', true)
        ]);
        register('HighPass', () -> new HighPassFilter(), [
            new AudioFilterParamInfo('cutoffFrequency', 20, 20000, 1000, 'Hz', true),
            new AudioFilterParamInfo('gain', 0, 2, 1),
            new AudioFilterParamInfo('resonance', 0.1, 30, 0.707, '', true)
        ]);
        register('Equalizer', () -> new EqualizerFilter(), [
            new AudioFilterParamInfo('low', 0.05, 4, 1),
            new AudioFilterParamInfo('mid', 0.05, 4, 1),
            new AudioFilterParamInfo('high', 0.05, 4, 1),
            new AudioFilterParamInfo('lowFrequency', 40, 1000, 250, 'Hz', true),
            new AudioFilterParamInfo('highFrequency', 1000, 16000, 4000, 'Hz', true)
        ]);
        register('Reverb', () -> new ReverbFilter(), [
            new AudioFilterParamInfo('roomSize', 0, 1, 0.5),
            new AudioFilterParamInfo('damping', 0, 1, 0.5),
            new AudioFilterParamInfo('mix', 0, 1, 0.3)
        ]);
        register('Echo', () -> new EchoFilter(), [
            new AudioFilterParamInfo('time', 0.01, 1.5, 0.3, 's', true),
            new AudioFilterParamInfo('feedback', 0, 0.95, 0.4),
            new AudioFilterParamInfo('mix', 0, 1, 0.35)
        ]);
        register('Compressor', () -> new CompressorFilter(), [
            new AudioFilterParamInfo('threshold', 0.01, 1, 0.5),
            new AudioFilterParamInfo('ratio', 1, 20, 4),
            new AudioFilterParamInfo('attack', 0.0005, 0.5, 0.01, 's', true),
            new AudioFilterParamInfo('release', 0.005, 2, 0.15, 's', true),
            new AudioFilterParamInfo('makeup', 0, 4, 1)
        ]);
        register('Limiter', () -> new LimiterFilter(), [
            new AudioFilterParamInfo('ceiling', 0.05, 1, 0.95),
            new AudioFilterParamInfo('release', 0.005, 2, 0.15, 's', true),
            new AudioFilterParamInfo('lookahead', 0, 0.02, 0.005, 's')
        ]);
        register('Distortion', () -> new DistortionFilter(), [
            new AudioFilterParamInfo('drive', 1, 50, 4, '', true),
            new AudioFilterParamInfo('mix', 0, 1, 1),
            new AudioFilterParamInfo('level', 0, 2, 0.7)
        ]);
        register('Chorus', () -> new ChorusFilter(), [
            new AudioFilterParamInfo('rate', 0.05, 10, 0.8, 'Hz', true),
            new AudioFilterParamInfo('depth', 0, 0.02, 0.003, 's'),
            new AudioFilterParamInfo('delay', 0.002, 0.04, 0.015, 's'),
            new AudioFilterParamInfo('mix', 0, 1, 0.5)
        ]);
        register('Tremolo', () -> new TremoloFilter(), [
            new AudioFilterParamInfo('rate', 0.1, 20, 5, 'Hz', true),
            new AudioFilterParamInfo('depth', 0, 1, 0.5)
        ]);

    }

    /**
     * Registers a type of filter under a name. A name that is taken
     * already gets the new type.
     */
    public static function register(name:String, create:()->AudioFilter, ?params:Array<AudioFilterParamInfo>):Void {

        init();

        if (!factories.exists(name)) names.push(name);
        factories.set(name, create);
        if (params != null) infos.set(name, params);
        else infos.remove(name);

    }

    /**
     * What is known about the parameters of a type of filter: their range,
     * their unit, the value they start with. For a type that was
     * registered without it, the names and the starting values are read
     * from a filter of that type, with a range from 0 to 1.
     * @return The parameters, or `null` if no type has that name
     */
    public static function params(name:String):Null<ReadOnlyArray<AudioFilterParamInfo>> {

        init();

        final known = infos.get(name);
        if (known != null) return known;

        final filter = create(name);
        if (filter == null) return null;

        final result:Array<AudioFilterParamInfo> = [];
        final paramNames = filter.paramNames();
        for (i in 0...paramNames.length) {
            final value = filter.getParam(paramNames[i]);
            result.push(new AudioFilterParamInfo(paramNames[i], value < 0 ? value : 0, value > 1 ? value : 1, value));
        }
        filter.destroy();
        infos.set(name, result);
        return result;

    }

    /**
     * The names of the registered types, in the order they were registered.
     */
    public static function all():ReadOnlyArray<String> {

        init();
        return names;

    }

    /**
     * Creates a filter from the name of its type.
     * @return The filter, or `null` if no type has that name
     */
    public static function create(name:String):Null<AudioFilter> {

        init();

        final factory = factories.get(name);
        return factory != null ? factory() : null;

    }

}
