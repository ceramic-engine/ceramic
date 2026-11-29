// New code for the Haxe port of GPUI (no GPUI origin): a port addition,
// ADD-021 in docs/DEVIATIONS.md. See NOTICE.md.
package glaze;

/**
 * A dragged value that says by itself whether its drag may leave the window
 * it starts in (see `AnyDrag.mayLeaveWindow`), whatever element starts it.
 * The other way is `dragAcrossWindows()` on the dragged element.
 */
interface WindowLeavingDrag {

    function dragMayLeaveWindow():Bool;

}
