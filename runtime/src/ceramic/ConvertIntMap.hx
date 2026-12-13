package ceramic;

import haxe.DynamicAccess;

/**
 * Converter for `IntMap<T>` fields: a file writes the map as a table of
 * values by number (`{ "3": "sword", "7": "shield" }`).
 *
 * One is registered for each kind of values a table holds
 * (`ceramic.IntMap<String>`, `ceramic.IntMap<Int>`...).
 *
 * @see ConvertField
 * @see IntMap
 */
class ConvertIntMap<T> implements ConvertField<DynamicAccess<T>,IntMap<T>> {

    public function new() {}

    public function basicToField(instance:Any, field:String, assets:Assets, basic:DynamicAccess<T>, done:IntMap<T>->Void):Void {

        if (basic == null) {
            done(null);
            return;
        }

        // (made so that its keys can be listed: that is what writes it back)
        var value = new IntMap<T>(16, 0.5, true);
        for (key in basic.keys()) {
            var parsed:Null<Int> = Std.parseInt(key);
            if (parsed != null) value.set(parsed, basic.get(key));
        }
        done(value);

    }

    public function fieldToBasic(instance:Any, field:String, value:IntMap<T>):DynamicAccess<T> {

        if (value == null) return null;

        var basic:DynamicAccess<T> = {};
        if (value.iterableKeys != null) {
            for (key in value.iterableKeys) basic.set(Std.string(key), value.get(key));
        }
        return basic;

    }

}
