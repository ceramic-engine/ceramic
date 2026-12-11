package game;

import ceramic.Color;
import ceramic.Entity;

/**
 * A type of the schema written by hand: the class is marked `@schema`,
 * its fields that data can set are marked `@field`.
 */
@schema({ name: 'Lamp' })
class LampState extends Entity {

    @field public var power:Float = 2.5;

    @field({ min: 0, max: 10 }) public var range:Int = 4;

    @field public var tint:Color = Color.WHITE;

    @field public var mood:Mood = Calm;

    @field public var neighbours:Array<LampState> = [];

    /** A type and an enum of a schema file: the classes generated for them. */
    @field public var source:schema.Generator;

    @field public var channel:schema.Channel = schema.Channel.Red;

    /** State of the game: not a field of the schema. */
    public var lit:Bool = false;

}

/** An enum of the schema written by hand. */
@schema
enum abstract Mood(String) to String {

    var Calm;

    var Angry;

}

/** A class of the same module that is not a type of the schema. */
class LampHelper {

    public function new() {}

}
