package game;

import ceramic.Entity;

/** How a beacon blinks. */
@schema
enum abstract Blink(String) from String to String {
    var Slow;
    var Fast;
}

/**
 * A type the levels file does not describe: its entities are placed with
 * what the class says of itself, under `editor` for its size and its
 * anchor, and with the types of its fields.
 */
@schema({ editor: { width: 8, height: 12, anchorX: 0.5, anchorY: 1, tags: ['light'] } })
class Beacon extends Entity {

    @field({ min: 0, max: 10 }) public var power:Float = 1.0;

    @field public var blink:Blink = Slow;

    @field public var label:String = 'none';

}
