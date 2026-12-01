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
 * Naming the filters here is also what gets them compiled for the audio
 * thread of every target as soon as an app uses a mixer.
 */
class AudioFilterTypes {

    static var factories:Map<String, ()->AudioFilter> = null;

    static var names:Array<String> = null;

    static function init():Void {

        if (factories != null) return;

        factories = new Map();
        names = [];

        register('LowPass', () -> new LowPassFilter());
        register('HighPass', () -> new HighPassFilter());

    }

    /**
     * Registers a type of filter under a name. A name that is taken
     * already gets the new type.
     */
    public static function register(name:String, create:()->AudioFilter):Void {

        init();

        if (!factories.exists(name)) names.push(name);
        factories.set(name, create);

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
