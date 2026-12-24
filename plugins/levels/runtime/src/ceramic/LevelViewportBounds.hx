package ceramic;

/**
 * What the view of a `LevelViewport` stays inside, when it shows the levels of a world.
 */
enum abstract LevelViewportBounds(Int) from Int to Int {

    /**
     * The view stays inside the current level. When the current level becomes another
     * one, the view travels to it (see `LevelViewport.levelChangeTime`).
     */
    var LEVEL = 0;

    /**
     * The view goes over the edge shared with a neighbour that is shown, where the two
     * levels cover it: it stays on its target from a level to the next one.
     */
    var SHOWN = 1;

}
