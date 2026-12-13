package ceramic;

/**
 * Converter for `IntFloatMap` fields: a file writes the map as a table of
 * numbers by number (`{ "3": 0.5, "7": 1.25 }`).
 *
 * @see ConvertField
 * @see IntFloatMap
 */
class ConvertIntFloatMap implements ConvertField<Dynamic,IntFloatMap> {

    public function new() {}

    public function basicToField(instance:Any, field:String, assets:Assets, basic:Dynamic, done:IntFloatMap->Void):Void {

        if (basic == null) {
            done(null);
            return;
        }

        // (made so that its keys can be listed: that is what writes it back)
        var value = new IntFloatMap(16, 0.5, true);
        for (key in Reflect.fields(basic)) {
            var parsed:Null<Int> = Std.parseInt(key);
            if (parsed != null) value.set(parsed, (Reflect.field(basic, key) : Float));
        }
        done(value);

    }

    public function fieldToBasic(instance:Any, field:String, value:IntFloatMap):Dynamic {

        if (value == null) return null;

        var basic:Dynamic = {};
        if (value.iterableKeys != null) {
            for (key in value.iterableKeys) Reflect.setField(basic, Std.string(key), value.get(key));
        }
        return basic;

    }

}
