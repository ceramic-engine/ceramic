package ceramic;

/**
 * Converter for `IntIntMap` fields: a file writes the map as a table of
 * numbers by number (`{ "3": 12, "7": 40 }`).
 *
 * @see ConvertField
 * @see IntIntMap
 */
class ConvertIntIntMap implements ConvertField<Dynamic,IntIntMap> {

    public function new() {}

    public function basicToField(instance:Any, field:String, assets:Assets, basic:Dynamic, done:IntIntMap->Void):Void {

        if (basic == null) {
            done(null);
            return;
        }

        // (made so that its keys can be listed: that is what writes it back)
        var value = new IntIntMap(16, 0.5, true);
        for (key in Reflect.fields(basic)) {
            var parsed:Null<Int> = Std.parseInt(key);
            if (parsed != null) value.set(parsed, Std.int(Reflect.field(basic, key)));
        }
        done(value);

    }

    public function fieldToBasic(instance:Any, field:String, value:IntIntMap):Dynamic {

        if (value == null) return null;

        var basic:Dynamic = {};
        if (value.iterableKeys != null) {
            for (key in value.iterableKeys) Reflect.setField(basic, Std.string(key), value.get(key));
        }
        return basic;

    }

}
