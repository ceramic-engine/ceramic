package ceramic;

/**
 * Converter for the fields of a `Spine` that hold slots by name
 * (`hiddenSlots`, `visibleSlots`, `disabledSlots`).
 *
 * A file writes the slots by their name, which is the only thing that
 * stays the same from one run to the next:
 *
 * ```json
 * { "hiddenSlots": { "sword": true, "shield": true } }
 * ```
 *
 * The object gets an `IntBoolMap` whose keys are the indices of those
 * slots (see `Spine.globalSlotIndexForName()`).
 *
 * Registered by the Spine plugin as `spine-slots`: a field asks for it
 * with `@field({ convert: 'spine-slots' })`.
 *
 * @see ConvertField
 * @see Spine
 */
class ConvertSpineSlots implements ConvertField<Dynamic,IntBoolMap> {

    /** The name the converter is registered under in `App.namedConverters`. */
    public static inline final NAME:String = 'spine-slots';

    public function new() {}

    public function basicToField(instance:Entity, field:String, assets:Assets, basic:Dynamic, done:IntBoolMap->Void):Void {

        if (basic == null) {
            done(null);
            return;
        }

        // (made so that its keys can be listed: that is what writes it back)
        var value = new IntBoolMap(16, 0.5, true);
        for (key in Reflect.fields(basic)) {
            var enabled:Bool = Reflect.field(basic, key);
            value.set(Spine.globalSlotIndexForName(key), enabled);
        }
        done(value);

    }

    public function fieldToBasic(instance:Entity, field:String, value:IntBoolMap):Dynamic {

        if (value == null) return null;

        // (a map made by code without `iterable` cannot list its keys: nothing is written for it)
        var basic:Dynamic = {};
        for (index => enabled in value) {
            var name = Spine.globalSlotNameForIndex(index);
            if (name != null) Reflect.setField(basic, name, enabled);
        }
        return basic;

    }

}
