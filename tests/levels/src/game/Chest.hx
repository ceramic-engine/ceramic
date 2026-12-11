package game;

import tracker.Model;

/**
 * A model of the game created from the `Chest` entities of a level, and
 * saved: its fields marked `@serialize` come back from a save.
 */
@schema
class Chest extends Model {

    @field @serialize public var gold:Int = 0;

    /** What the game changes while it runs. */
    @serialize public var opened:Bool = false;

}
