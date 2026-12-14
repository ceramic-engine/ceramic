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

/** An enum abstract over a number: a file writes its values by name, the app holds the number. */
@schema
enum abstract Level(Int) from Int to Int {

    var LOW = 1;

    var MEDIUM = 5;

    var HIGH = 10;

}

/** An enum of Haxe. */
@schema
enum Shape {

    ROUND;

    SQUARE;

    /** A value with an argument is not one a file can write. */
    CUSTOM(sides:Int);

}

/** A type with fields of the three kinds of enum. */
@schema
class Dial {

    @field public var mood:Mood = Calm;

    @field public var level:Level = LOW;

    @field public var shape:Shape = ROUND;

    @field public var blending:ceramic.Blending = ceramic.Blending.AUTO;

    @field public var align:ceramic.TextAlign = ceramic.TextAlign.LEFT;

    public function new() {}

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

    /** Values of an enum, of each of its three kinds: over a text, over a number, an enum of Haxe. */
    @field public var moods:Map<String,Mood> = null;

    @field public var levels:Map<Int,Level> = null;

    @field public var shapes:Map<String,Shape> = null;

    @field public var aligns:Map<String,ceramic.TextAlign> = null;

    /** Not a table the schema knows: its values are lists. */
    @field public var lists:Map<String,Array<Int>> = null;

    public function new() {}

}

/** A class of the same module that is not a type of the schema. */
class LampHelper {

    public function new() {}

}
