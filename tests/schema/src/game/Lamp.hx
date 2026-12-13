package game;

import ceramic.Color;
import ceramic.Entity;

/**
 * A type of the schema written by hand: the class is marked `@schema`,
 * its fields that data can set are marked `@field`.
 */
@schema
class LampState extends Entity {

    @field public var power:Float = 2.5;

    @field({ min: 0, max: 10 }) public var range:Int = 4;

    @field public var tint:Color = Color.WHITE;

    @field public var mood:Mood = Calm;

    @field public var neighbours:Array<LampState> = [];

    /** A type and an enum of a schema file: the classes generated for them. */
    @field public var source:schema.Generator;

    @field public var channel:schema.Channel = schema.Channel.Red;

    /** A field that names the converter that makes its value (registered by the test as `test-shout`). */
    @field({ convert: 'test-shout' }) public var motto:String = null;

    /** One whose converter nobody registered: it is filled the way its type is. */
    @field({ convert: 'test-nobody' }) public var lost:String = 'kept';

    /** State of the game: not a field of the schema. */
    public var lit:Bool = false;

}

/** An enum of the schema written by hand. */
@schema
enum abstract Mood(String) to String {

    var Calm;

    var Angry;

}

/**
 * A type whose fields are tables: maps of Haxe, which the schema makes
 * itself, and the maps of Ceramic, which their converter makes. It is no
 * entity: a converter is given any object.
 */
@schema
class Chart {

    @field public var prices:Map<String,Int> = null;

    @field public var labels:ceramic.ReadOnlyMap<String,String> = null;

    @field public var ratios:Map<Int,Float> = null;

    @field public var tints:haxe.ds.StringMap<Color> = null;

    @field public var flags:ceramic.IntBoolMap = null;

    @field public var counts:ceramic.IntIntMap = null;

    @field public var weights:ceramic.IntFloatMap = null;

    @field public var names:ceramic.IntMap<String> = null;

    /** Not a table the schema knows: its values are lists. */
    @field public var lists:Map<String,Array<Int>> = null;

    public function new() {}

}

/** A class of the same module that is not a type of the schema. */
class LampHelper {

    public function new() {}

}
