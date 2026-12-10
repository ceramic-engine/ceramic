package game;

import ceramic.Color;
import ceramic.Component;
import ceramic.Entity;
import ceramic.Visual;

/**
 * A component that is a type of the schema: a fragment attaches it by the
 * name of its type, and its fields get their values without the file
 * telling their types.
 */
@schema({ name: 'Glow' })
class GlowEffect extends Entity implements Component {

    @entity var visual:Visual;

    @field public var strength:Float = 1.0;

    @field public var tint:Color = Color.WHITE;

    @field public var mood:Lamp.Mood = Calm;

    function bindAsComponent() {}

}
