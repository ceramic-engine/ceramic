package game;

import ceramic.Entity;

/**
 * A class whose constructor takes the value of a field, and that does not
 * implement `Spawn`: it is created and filled all the same.
 */
@schema
class Keeper extends Entity {

    @field public var name:String;

    @field public var age:Int = 0;

    /** What the constructor was given, to tell it from a value assigned later. */
    public var nameGivenToConstructor:String = null;

    public function new(name:String) {
        super();
        this.name = name;
        nameGivenToConstructor = name;
    }

}
