package;

import ceramic.Entity;
import ceramic.StateMachine;

enum abstract HunterState(Int) {

    var HUNT;

}

/** Destroys its prey when its state is updated. */
class Hunter extends Entity {

    @component var machine = new StateMachine<HunterState>();

    public var prey:Hunter = null;

    /** Updates received once destroyed. */
    public var late:Int = 0;

    public var updates:Int = 0;

    public function new() {

        super();
        machine.state = HUNT;

    }

    function HUNT_update(delta:Float):Void {

        updates++;
        if (destroyed) late++;
        if (prey != null) prey.destroy();
        prey = null;

    }

}
